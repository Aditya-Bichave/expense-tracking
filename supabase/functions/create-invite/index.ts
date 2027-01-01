import { serve } from 'https://deno.land/std@0.177.0/http/server.ts'
import { requireUser } from '../_shared/auth.ts'
import { HttpError, jsonHandler, readJson, requireUuid } from '../_shared/http.ts'
import { hashToken } from '../_shared/invites.ts'

const roles = ['viewer', 'member', 'admin']
const dayMs = 24 * 60 * 60 * 1000
const neverExpires = '9999-12-31T23:59:59.999Z'

serve(
  jsonHandler(async (req) => {
    const { user, client } = await requireUser(req)
    const body = await readJson(req)
    const groupId = requireUuid(body.group_id, 'group_id')

    const role = body.role ?? 'member'
    if (typeof role !== 'string' || !roles.includes(role)) {
      throw new HttpError(400, 'Invalid role')
    }
    const expiryDays = Number(body.expiry_days ?? 7)
    const maxUses = Number(body.max_uses ?? 0)
    if (!Number.isFinite(expiryDays) || expiryDays > 3650) {
      throw new HttpError(400, 'Invalid expiry_days')
    }
    if (!Number.isInteger(maxUses) || maxUses < 0) {
      throw new HttpError(400, 'Invalid max_uses')
    }

    const { data: member } = await client
      .from('group_members')
      .select('role')
      .eq('group_id', groupId)
      .eq('user_id', user.id)
      .maybeSingle()
    if (member?.role !== 'admin') {
      throw new HttpError(403, 'Forbidden: Not an admin')
    }

    const token = crypto.randomUUID()
    const { data: invite, error } = await client
      .from('group_invites')
      .insert({
        group_id: groupId,
        created_by: user.id,
        token_hash: await hashToken(token),
        role,
        // Zero or less means the invite never expires.
        expires_at:
          expiryDays > 0
            ? new Date(Date.now() + expiryDays * dayMs).toISOString()
            : neverExpires,
        max_uses: maxUses,
      })
      .select('id, group_id, role, expires_at, max_uses')
      .single()
    if (error) throw error

    const publicAppUrl = Deno.env.get('PUBLIC_APP_URL')
    const url = new URL(
      Deno.env.get('APP_JOIN_BASE_URL') ??
        (publicAppUrl
          ? `${publicAppUrl.replace(/\/$/, '')}/join`
          : 'https://spendos.app/join'),
    )
    url.searchParams.set('token', token)
    return { invite_url: url.toString(), invite }
  }),
)
