// Browsers may call the functions only from the origins in ALLOWED_ORIGINS
// (comma separated). Native apps send no Origin header and are unaffected.
const allowedOrigins = (Deno.env.get('ALLOWED_ORIGINS') ?? '')
  .split(',')
  .map((origin) => origin.trim())
  .filter(Boolean)

/** Where to send a browser back to. Never an address the caller made up. */
export function appOrigin(req: Request): string {
  const origin = req.headers.get('Origin')
  if (origin && allowedOrigins.includes(origin)) return origin
  if (allowedOrigins.length === 0) throw new Error('ALLOWED_ORIGINS missing')
  return allowedOrigins[0]
}

export function corsHeaders(req: Request): Record<string, string> {
  const headers: Record<string, string> = {
    'Access-Control-Allow-Headers':
      'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    Vary: 'Origin',
  }
  const origin = req.headers.get('Origin')
  if (origin && allowedOrigins.includes(origin)) {
    headers['Access-Control-Allow-Origin'] = origin
  }
  return headers
}

/** An error whose message is safe to show to the caller. */
export class HttpError extends Error {
  readonly status: number

  constructor(status: number, message: string) {
    super(message)
    this.status = status
  }
}

/**
 * Wraps a handler with CORS, JSON encoding and error handling. Only HttpError
 * messages reach the caller; anything else is logged and reported as a 500.
 */
export function jsonHandler(
  handler: (req: Request) => Promise<unknown>,
): (req: Request) => Promise<Response> {
  return async (req) => {
    if (req.method === 'OPTIONS') {
      return new Response('ok', { headers: corsHeaders(req) })
    }
    const respond = (status: number, body: unknown) =>
      new Response(JSON.stringify(body), {
        status,
        headers: { ...corsHeaders(req), 'Content-Type': 'application/json' },
      })
    try {
      return respond(200, await handler(req))
    } catch (error) {
      if (error instanceof HttpError) {
        return respond(error.status, { error: error.message })
      }
      console.error('Unhandled error:', error)
      return respond(500, { error: 'Internal server error' })
    }
  }
}

export async function readJson(req: Request): Promise<Record<string, unknown>> {
  let body: unknown
  try {
    body = await req.json()
  } catch {
    throw new HttpError(400, 'Invalid JSON body')
  }
  if (typeof body !== 'object' || body === null || Array.isArray(body)) {
    throw new HttpError(400, 'Invalid JSON body')
  }
  return body as Record<string, unknown>
}

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export function requireUuid(value: unknown, name: string): string {
  if (typeof value !== 'string' || !uuidPattern.test(value)) {
    throw new HttpError(400, `Invalid ${name}`)
  }
  return value
}
