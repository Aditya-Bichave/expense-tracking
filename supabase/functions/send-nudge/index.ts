import { serve } from 'https://deno.land/std@0.177.0/http/server.ts'
import { adminClient, requireUser } from '../_shared/auth.ts'
import { getAccessToken, sendPush, type ServiceAccount } from '../_shared/fcm.ts'
import { HttpError, jsonHandler, readJson, requireUuid } from '../_shared/http.ts'

const cooldownMs = 24 * 60 * 60 * 1000

serve(
  jsonHandler(async (req) => {
    const { user } = await requireUser(req)
    const body = await readJson(req)
    const groupId = requireUuid(body.group_id, 'group_id')
    // Released app versions send target_user_id.
    const targetId = requireUuid(body.to_user_id ?? body.target_user_id, 'to_user_id')
    const amount = Number(body.amount_owed)
    if (!Number.isFinite(amount) || amount <= 0) {
      throw new HttpError(400, 'Invalid amount')
    }
    const currency = body.currency
    if (typeof currency !== 'string' || !/^[A-Z]{3}$/.test(currency)) {
      throw new HttpError(400, 'Invalid currency')
    }
    if (targetId === user.id) throw new HttpError(400, 'Cannot nudge yourself')

    const db = adminClient()
    const { data: members, error: membersError } = await db
      .from('group_members')
      .select('user_id')
      .eq('group_id', groupId)
      .in('user_id', [user.id, targetId])
    if (membersError) throw membersError
    if (members.length !== 2) throw new HttpError(403, 'Not in this group')

    const { data: recent, error: recentError } = await db
      .from('nudge_logs')
      .select('id')
      .eq('from_user_id', user.id)
      .eq('to_user_id', targetId)
      .eq('group_id', groupId)
      .gt('created_at', new Date(Date.now() - cooldownMs).toISOString())
      .limit(1)
    if (recentError) throw recentError
    if (recent.length > 0) {
      throw new HttpError(429, 'Rate limit exceeded. Try again tomorrow.')
    }

    const { data: devices, error: devicesError } = await db
      .from('user_fcm_tokens')
      .select('fcm_token')
      .eq('user_id', targetId)
    if (devicesError) throw devicesError
    if (devices.length === 0) {
      throw new HttpError(404, 'User has no registered devices.')
    }

    // Names come from the database, never from the request: otherwise a caller
    // could put any text in a notification on someone else's phone.
    const [{ data: group }, { data: sender }] = await Promise.all([
      db.from('groups').select('name').eq('id', groupId).maybeSingle(),
      db.from('profiles').select('full_name').eq('id', user.id).maybeSingle(),
    ])

    const secret = Deno.env.get('FIREBASE_SERVICE_ACCOUNT')
    if (!secret) throw new Error('FIREBASE_SERVICE_ACCOUNT secret missing')
    const account: ServiceAccount = JSON.parse(secret)
    const accessToken = await getAccessToken(account)

    const message = {
      notification: {
        title: `Catching up on ${group?.name ?? 'the group'}!`,
        body: `${sender?.full_name ?? 'A group member'} sent a gentle reminder to settle your balance of ${currency} ${amount.toFixed(2)}. Tap to clear it easily.`,
      },
      data: { group_id: groupId, type: 'NUDGE' },
    }

    const results = await Promise.all(
      devices.map(async ({ fcm_token }) => {
        const result = await sendPush(account, accessToken, fcm_token, message)
        if (result === 'dead_token') {
          await db.from('user_fcm_tokens').delete().eq('fcm_token', fcm_token)
        }
        return result
      }),
    )
    if (!results.includes('sent')) {
      throw new HttpError(502, 'Failed to dispatch notification to any device.')
    }

    const { error: logError } = await db.from('nudge_logs').insert({
      group_id: groupId,
      from_user_id: user.id,
      to_user_id: targetId,
      amount_owed: amount,
      currency,
    })
    if (logError) console.error('Failed to insert nudge log:', logError)

    return { success: true }
  }),
)
