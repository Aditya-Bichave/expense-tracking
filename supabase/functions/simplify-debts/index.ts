import { serve } from 'https://deno.land/std@0.177.0/http/server.ts'
import { requireUser } from '../_shared/auth.ts'
import { jsonHandler, requireUuid } from '../_shared/http.ts'
import { simplifyDebts, type UserBalance } from './simplify.ts'

serve(
  jsonHandler(async (req) => {
    const { user, client } = await requireUser(req)
    const groupId = requireUuid(
      new URL(req.url).searchParams.get('group_id'),
      'group_id',
    )

    // The view is security_invoker, so RLS limits it to the caller's groups.
    const { data, error } = await client
      .from('group_net_balances')
      .select('user_id, user_name, to_user_upi, net_balance')
      .eq('group_id', groupId)
    if (error) throw error

    const balances: UserBalance[] = data.map((row) => ({
      user_id: row.user_id,
      user_name: row.user_name ?? 'Member',
      to_user_upi: row.to_user_upi,
      net_balance: Number(row.net_balance),
    }))

    return {
      my_net_balance:
        balances.find((balance) => balance.user_id === user.id)?.net_balance ?? 0,
      simplified_debts: simplifyDebts(balances),
      members: balances.map(({ user_id, user_name }) => ({ user_id, user_name })),
    }
  }),
)
