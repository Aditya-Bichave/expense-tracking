import { crypto } from 'https://deno.land/std@0.177.0/crypto/mod.ts'
import { encode as base64url } from 'https://deno.land/std@0.177.0/encoding/base64url.ts'
import { adminClient, requireUser } from './auth.ts'
import { HttpError, readJson } from './http.ts'

/** Only the hash is stored, so a database leak does not leak usable invites. */
export async function hashToken(token: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    'SHA-256',
    new TextEncoder().encode(token),
  )
  return base64url(new Uint8Array(digest))
}

const failures: Record<string, [number, string]> = {
  invalid: [404, 'Invalid or expired invite'],
  expired: [400, 'Invite expired'],
  limit_reached: [400, 'Invite limit reached'],
}

/** Shared by `join_group_via_invite` and its older alias `accept-invite`. */
export async function redeemInvite(req: Request): Promise<unknown> {
  const { user } = await requireUser(req)
  const { token } = await readJson(req)
  if (typeof token !== 'string' || token.length === 0 || token.length > 200) {
    throw new HttpError(400, 'Missing token')
  }

  // The checks, the insert and the use count run in one transaction.
  const { data, error } = await adminClient()
    .rpc('redeem_group_invite', {
      p_token_hash: await hashToken(token),
      p_user_id: user.id,
    })
    .single()
  if (error) throw error

  const invite = data as {
    status: string
    group_id: string
    group_name: string
    role: string
  }
  const failure = failures[invite.status]
  if (failure) throw new HttpError(...failure)

  return {
    message:
      invite.status === 'already_member'
        ? 'Already a member'
        : 'Joined group successfully',
    group_id: invite.group_id,
    group_name: invite.group_name,
    role: invite.role,
  }
}
