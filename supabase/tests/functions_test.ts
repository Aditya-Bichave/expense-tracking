// Runs the edge functions in node, with stand-ins for Deno, the database and
// Stripe. Run with: node --test supabase/tests/functions_test.ts
import assert from 'node:assert/strict'
import { createHmac } from 'node:crypto'
import { registerHooks } from 'node:module'
import { beforeEach, test } from 'node:test'

type Row = Record<string, unknown>
type Handler = (req: Request) => Promise<Response>

const state = {
  handler: undefined as Handler | undefined,
  user: null as Row | null,
  tables: {} as Record<string, Row[]>,
  calls: [] as unknown[][],
  stripe: {} as Record<string, unknown>,
}
const world = globalThis as unknown as Record<string, unknown>
world.testState = state
world.Deno = { env: { get: (name: string) => process.env[name] } }
Object.assign(process.env, {
  SUPABASE_URL: 'http://db.test',
  SUPABASE_ANON_KEY: 'anon',
  SUPABASE_SERVICE_ROLE_KEY: 'service',
  ALLOWED_ORIGINS: 'https://app.test,https://other.test',
  STRIPE_SECRET_KEY: 'sk_test',
  STRIPE_WEBHOOK_SECRET: 'whsec_test',
})

const modules: Record<string, string> = {
  'https://deno.land/std@0.177.0/http/server.ts':
    'export const serve = (handler) => { globalThis.testState.handler = handler }',
  'https://esm.sh/@supabase/supabase-js@2': `
    const state = globalThis.testState
    const query = (table) => {
      let rows = state.tables[table] ?? []
      const result = {
        select: () => result,
        eq: (key, value) => { rows = rows.filter((row) => row[key] === value); return result },
        maybeSingle: async () => ({ data: rows[0] ?? null, error: null }),
        upsert: async (row) => { state.calls.push(['upsert', table, row]); return { error: null } },
        delete: () => ({ eq: async () => { state.calls.push(['delete', table]); return { error: null } } }),
      }
      return result
    }
    export const createClient = () => ({
      from: query,
      rpc: async (name, args) => { state.calls.push(['rpc', name, args]); return { error: null } },
      auth: {
        getUser: async () => ({ data: { user: state.user }, error: null }),
        admin: { deleteUser: async (id, soft) => { state.calls.push(['deleteUser', id, soft]); return { error: null } } },
      },
      storage: { from: () => ({
        list: async () => ({ data: [{ name: 'me.png' }], error: null }),
        remove: async (paths) => { state.calls.push(['remove', paths]); return { error: null } },
      }) },
    })`,
}
registerHooks({
  resolve: (specifier, context, next) =>
    specifier in modules
      ? { url: specifier, shortCircuit: true }
      : next(specifier, context),
  load: (url, context, next) =>
    url in modules
      ? { format: 'module', source: modules[url], shortCircuit: true }
      : next(url, context),
})
globalThis.fetch = (async (input: string, init: RequestInit) => {
  const path = input.replace('https://api.stripe.com/v1/', '')
  state.calls.push(['stripe', init.method, path, String(init.body ?? '')])
  const answer = state.stripe[path.split('?')[0]]
  return answer
    ? Response.json(answer)
    : Response.json({ error: { code: 'resource_missing' } }, { status: 404 })
}) as typeof fetch

const load = async (name: string): Promise<Handler> => {
  await import(`../functions/${name}/index.ts`)
  return state.handler!
}
const billing = await load('billing')
const webhook = await load('stripe-webhook')
const deleteAccount = await load('delete-account')

const post = (body: unknown, headers: Record<string, string> = {}) =>
  new Request('https://fn.test', {
    method: 'POST',
    headers: { Authorization: 'Bearer token', ...headers },
    body: typeof body === 'string' ? body : JSON.stringify(body),
  })
const stripeCalls = () => state.calls.filter(([kind]) => kind === 'stripe')

beforeEach(() => {
  state.user = { id: 'u1', email: 'a@example.test', is_anonymous: false }
  state.tables = { billing_prices: [{ id: 'price_1', active: true, trial_days: 7 }] }
  state.calls = []
  state.stripe = {
    customers: { id: 'cus_1' },
    'checkout/sessions': { url: 'https://checkout.test/1' },
    'billing_portal/sessions': { url: 'https://portal.test/1' },
  }
})

test('checkout creates the customer, gives a trial and returns to the app', async () => {
  const response = await billing(
    post({ action: 'checkout', price_id: 'price_1' }, { Origin: 'https://other.test' }),
  )
  assert.deepEqual(await response.json(), { url: 'https://checkout.test/1' })
  assert.deepEqual(state.calls.find(([kind]) => kind === 'upsert'), [
    'upsert', 'billing_customers', { user_id: 'u1', customer_id: 'cus_1' },
  ])
  const form = new URLSearchParams(stripeCalls()[1][3] as string)
  assert.equal(form.get('customer'), 'cus_1')
  assert.equal(form.get('line_items[0][price]'), 'price_1')
  assert.equal(form.get('subscription_data[trial_period_days]'), '7')
  assert.equal(form.get('success_url'), 'https://other.test/#/upgrade?checkout=success')
})

test('checkout never returns to a foreign address', async () => {
  await billing(post({ action: 'checkout', price_id: 'price_1' }, { Origin: 'https://evil.test' }))
  const form = new URLSearchParams(stripeCalls()[1][3] as string)
  assert.equal(form.get('cancel_url'), 'https://app.test/#/upgrade')
})

test('a second plan gets no second trial', async () => {
  state.tables.billing_customers = [{ user_id: 'u1', customer_id: 'cus_1' }]
  state.tables.subscriptions = [{ user_id: 'u1', status: 'canceled' }]
  await billing(post({ action: 'checkout', price_id: 'price_1' }))
  const form = new URLSearchParams(stripeCalls()[0][3] as string)
  assert.equal(form.get('subscription_data[trial_period_days]'), null)
})

test('checkout refuses what it should, without asking Stripe', async () => {
  const status = async (body: unknown) => (await billing(post(body))).status
  assert.equal(await status({ action: 'checkout', price_id: 'price_x' }), 404)
  assert.equal(await status({ action: 'checkout', price_id: 1 }), 400)
  assert.equal(await status({ action: 'other' }), 400)
  assert.equal(await status({ action: 'portal' }), 404)
  state.tables.subscriptions = [{ user_id: 'u1', status: 'past_due' }]
  assert.equal(await status({ action: 'checkout', price_id: 'price_1' }), 409)
  state.user = { id: 'u1', is_anonymous: true }
  assert.equal(await status({ action: 'checkout', price_id: 'price_1' }), 403)
  state.user = null
  assert.equal(await status({ action: 'checkout', price_id: 'price_1' }), 401)
  assert.equal(stripeCalls().length, 0)
})

const signed = (body: string) => {
  const time = Math.floor(Date.now() / 1000)
  const hash = createHmac('sha256', 'whsec_test').update(`${time}.${body}`).digest('hex')
  return post(body, { 'Stripe-Signature': `t=${time},v1=${hash}` })
}
const event = JSON.stringify({ data: { object: { customer: 'cus_1', status: 'canceled' } } })

test('the webhook stores what Stripe says now, not what the event says', async () => {
  state.tables.billing_customers = [{ user_id: 'u1', customer_id: 'cus_1' }]
  state.stripe.subscriptions = { data: [{
    id: 'sub_1', status: 'active', current_period_end: 1900000000,
    cancel_at_period_end: true, items: { data: [{ price: { id: 'price_1' } }] },
  }] }
  assert.equal((await webhook(signed(event))).status, 200)
  const [, name, args] = state.calls.find(([kind]) => kind === 'rpc') as [string, string, Row]
  assert.equal(name, 'record_subscription')
  assert.equal(args.p_user_id, 'u1')
  assert.equal(args.p_status, 'active')
  assert.equal(args.p_current_period_end, '2030-03-17T17:46:40.000Z')
  assert.equal(args.p_cancel_at_period_end, true)
})

test('the webhook ignores forged calls and customers of other products', async () => {
  const forged = post(event, { 'Stripe-Signature': 't=1,v1=00' })
  assert.equal((await webhook(forged)).status, 400)
  assert.equal((await webhook(signed(event))).status, 200)
  assert.deepEqual(state.calls, [])
})

test('deleting an account ends the plan before anything else', async () => {
  state.tables.billing_customers = [{ user_id: 'u1', customer_id: 'cus_1' }]
  state.stripe['customers/cus_1'] = { deleted: true }
  assert.equal((await deleteAccount(post({ confirm: 'DELETE' }))).status, 200)
  assert.deepEqual(state.calls.map((call) => call.slice(0, 3)), [
    ['stripe', 'DELETE', 'customers/cus_1'],
    ['delete', 'billing_customers'],
    ['remove', ['u1/me.png']],
    ['rpc', 'erase_account', { p_user_id: 'u1' }],
    ['deleteUser', 'u1', true],
  ])
})

test('an account is kept while its plan cannot be ended', async () => {
  state.tables.billing_customers = [{ user_id: 'u1', customer_id: 'cus_1' }]
  delete process.env.STRIPE_SECRET_KEY
  const log = console.error
  console.error = () => {}
  try {
    assert.equal((await deleteAccount(post({ confirm: 'DELETE' }))).status, 500)
  } finally {
    console.error = log
    process.env.STRIPE_SECRET_KEY = 'sk_test'
  }
  assert.deepEqual(state.calls, [])
  assert.equal((await deleteAccount(post({}))).status, 400)
})
