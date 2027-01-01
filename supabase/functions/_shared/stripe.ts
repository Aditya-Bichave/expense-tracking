// Free of Deno APIs and remote imports, so node can test it. See
// supabase/tests/stripe_test.ts.

const signatureToleranceSeconds = 300
// Pinned, so an account-wide upgrade at Stripe cannot change what we read.
const apiVersion = '2024-06-20'

export class StripeError extends Error {
  readonly status: number

  constructor(status: number, code: string | undefined) {
    super(`Stripe answered ${status} (${code ?? 'no code'})`)
    this.status = status
  }
}

function toHex(buffer: ArrayBuffer): string {
  return Array.from(new Uint8Array(buffer), (byte) =>
    byte.toString(16).padStart(2, '0')).join('')
}

/** Takes equally long wherever the two differ. */
function sameText(a: string, b: string): boolean {
  if (a.length !== b.length) return false
  let difference = 0
  for (let i = 0; i < a.length; i++) {
    difference |= a.charCodeAt(i) ^ b.charCodeAt(i)
  }
  return difference === 0
}

/** Whether Stripe sent `payload`, and did so in the last five minutes. */
export async function isSignedByStripe(
  payload: string,
  header: string | null,
  secret: string,
  nowSeconds = Date.now() / 1000,
): Promise<boolean> {
  const parts = (header ?? '').split(',').map((part) => part.trim().split('='))
  const timestamp = parts.find(([key]) => key === 't')?.[1]
  const signatures = parts.filter(([key]) => key === 'v1').map(([, value]) => value)
  if (!timestamp || !/^\d+$/.test(timestamp) || signatures.length === 0) return false
  if (Math.abs(nowSeconds - Number(timestamp)) > signatureToleranceSeconds) return false

  const encoder = new TextEncoder()
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  )
  const expected = toHex(
    await crypto.subtle.sign('HMAC', key, encoder.encode(`${timestamp}.${payload}`)),
  )
  return signatures.some((signature) => sameText(signature ?? '', expected))
}

export type FormValue = string | number | boolean | FormValue[] | { [key: string]: FormValue | undefined }

/** Encodes nested values the way Stripe reads them: `a[b][0]=c`. */
export function stripeForm(values: { [key: string]: FormValue | undefined }): URLSearchParams {
  const form = new URLSearchParams()
  const add = (name: string, value: FormValue | undefined) => {
    if (value === undefined) return
    if (typeof value === 'object') {
      for (const [key, inner] of Object.entries(value)) add(`${name}[${key}]`, inner)
    } else {
      form.append(name, String(value))
    }
  }
  for (const [key, value] of Object.entries(values)) add(key, value)
  return form
}

export async function stripe<T>(
  secretKey: string,
  method: 'GET' | 'POST' | 'DELETE',
  path: string,
  values: { [key: string]: FormValue | undefined } = {},
  idempotencyKey?: string,
): Promise<T> {
  const form = stripeForm(values)
  const query = method === 'GET' && form.size > 0 ? `?${form}` : ''
  const response = await fetch(`https://api.stripe.com/v1/${path}${query}`, {
    method,
    headers: {
      Authorization: `Bearer ${secretKey}`,
      'Stripe-Version': apiVersion,
      ...(idempotencyKey ? { 'Idempotency-Key': idempotencyKey } : {}),
    },
    body: method === 'POST' ? form : undefined,
  })
  const body = await response.json().catch(() => null)
  if (!response.ok) throw new StripeError(response.status, body?.error?.code)
  return body as T
}

export interface StripeSubscription {
  id: string
  status: string
  current_period_end: number
  cancel_at_period_end: boolean
  items: { data: { price: { id: string } }[] }
}

const entitled = new Set(['active', 'trialing', 'past_due'])

export function isEntitled(status: string): boolean {
  return entitled.has(status)
}

/** The one that decides what the customer may use: a running one, else the newest. */
export function pickSubscription(
  subscriptions: StripeSubscription[],
): StripeSubscription | undefined {
  return [...subscriptions].sort((a, b) =>
    Number(isEntitled(b.status)) - Number(isEntitled(a.status)) ||
    b.current_period_end - a.current_period_end)[0]
}
