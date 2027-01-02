// Run with: node --test supabase/tests/stripe_test.ts
import assert from 'node:assert/strict'
import { createHmac } from 'node:crypto'
import { test } from 'node:test'
import { isSignedByStripe, pickSubscription, stripeForm } from '../functions/_shared/stripe.ts'

const secret = 'whsec_test'
const payload = '{"id":"evt_1"}'
const sign = (time: number, key = secret) =>
  createHmac('sha256', key).update(`${time}.${payload}`).digest('hex')

test('accepts a fresh signature, also next to one of another secret', async () => {
  assert.equal(await isSignedByStripe(payload, `t=1000,v1=${sign(1000)}`, secret, 1010), true)
  const header = `t=1000,v1=${sign(1000, 'old')},v1=${sign(1000)}`
  assert.equal(await isSignedByStripe(payload, header, secret, 1010), true)
})

test('rejects forged, changed, old and missing signatures', async () => {
  const good = `t=1000,v1=${sign(1000)}`
  assert.equal(await isSignedByStripe(payload, `t=1000,v1=${sign(1000, 'x')}`, secret, 1010), false)
  assert.equal(await isSignedByStripe(`${payload} `, good, secret, 1010), false)
  assert.equal(await isSignedByStripe(payload, good, secret, 1301), false)
  assert.equal(await isSignedByStripe(payload, `t=1000,v0=${sign(1000)}`, secret, 1010), false)
  assert.equal(await isSignedByStripe(payload, 't=1000,v1', secret, 1010), false)
  assert.equal(await isSignedByStripe(payload, null, secret, 1010), false)
})

test('encodes nested values and leaves out undefined ones', () => {
  const form = stripeForm({ mode: 'subscription', a: undefined, line_items: [{ price: 'p', quantity: 1 }] })
  assert.deepEqual([...form], [
    ['mode', 'subscription'],
    ['line_items[0][price]', 'p'],
    ['line_items[0][quantity]', '1'],
  ])
})

test('a running plan wins over a newer one that ended', () => {
  const plan = (id: string, status: string, end: number) => ({
    id, status, current_period_end: end, cancel_at_period_end: false, items: { data: [] },
  })
  assert.equal(pickSubscription([plan('a', 'canceled', 9), plan('b', 'active', 5)])?.id, 'b')
  assert.equal(pickSubscription([plan('a', 'canceled', 1), plan('b', 'canceled', 5)])?.id, 'b')
  assert.equal(pickSubscription([]), undefined)
})
