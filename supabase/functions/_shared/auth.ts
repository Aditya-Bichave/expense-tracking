import { createClient, type SupabaseClient, type User } from 'https://esm.sh/@supabase/supabase-js@2'
import { HttpError } from './http.ts'

function env(name: string): string {
  const value = Deno.env.get(name)
  if (!value) throw new Error(`Missing environment variable ${name}`)
  return value
}

/** Bypasses RLS. Authorize the caller before using it on their behalf. */
export function adminClient(): SupabaseClient {
  return createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'))
}

/** Verifies the caller's JWT. `client` acts as that user, subject to RLS. */
export async function requireUser(
  req: Request,
): Promise<{ user: User; client: SupabaseClient }> {
  const authorization = req.headers.get('Authorization')
  if (!authorization?.startsWith('Bearer ')) {
    throw new HttpError(401, 'Unauthorized')
  }
  const client = createClient(env('SUPABASE_URL'), env('SUPABASE_ANON_KEY'), {
    global: { headers: { Authorization: authorization } },
  })
  const { data, error } = await client.auth.getUser(
    authorization.slice('Bearer '.length),
  )
  if (error || !data.user) throw new HttpError(401, 'Unauthorized')
  return { user: data.user, client }
}
