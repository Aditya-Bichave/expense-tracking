import { serve } from 'https://deno.land/std@0.177.0/http/server.ts'
import { adminClient } from '../_shared/auth.ts'
import { HttpError, jsonHandler } from '../_shared/http.ts'
import {
  isSignedByStripe,
  pickSubscription,
  stripe,
  type StripeSubscription,
} from '../_shared/stripe.ts'

// Stripe calls this without a Supabase token (verify_jwt is off in config.toml);
// the signature is what proves who is calling. Stripe retries on any error.
serve(
  jsonHandler(async (req) => {
    const webhookSecret = Deno.env.get('STRIPE_WEBHOOK_SECRET')
    const secretKey = Deno.env.get('STRIPE_SECRET_KEY')
    if (!webhookSecret || !secretKey) throw new Error('Stripe secrets missing')

    const payload = await req.text()
    const signature = req.headers.get('Stripe-Signature')
    if (!(await isSignedByStripe(payload, signature, webhookSecret))) {
      throw new HttpError(400, 'Invalid signature')
    }

    // The event only says whose plan changed. What it is now comes from Stripe,
    // so the order in which events arrive does not matter.
    const customerId = JSON.parse(payload)?.data?.object?.customer
    if (typeof customerId !== 'string') return { received: true }

    const db = adminClient()
    const { data: customer, error } = await db
      .from('billing_customers')
      .select('user_id')
      .eq('customer_id', customerId)
      .maybeSingle()
    if (error) throw error
    if (!customer) return { received: true } // not a customer of this app

    const observedAt = new Date().toISOString()
    const { data: all } = await stripe<{ data: StripeSubscription[] }>(
      secretKey,
      'GET',
      'subscriptions',
      { customer: customerId, status: 'all', limit: 100 },
    )
    const current = pickSubscription(all)
    if (!current) return { received: true }

    const { error: recordError } = await db.rpc('record_subscription', {
      p_user_id: customer.user_id,
      p_provider: 'stripe',
      p_subscription_id: current.id,
      p_status: current.status,
      p_price_id: current.items.data[0]?.price.id ?? null,
      p_current_period_end: new Date(current.current_period_end * 1000).toISOString(),
      p_cancel_at_period_end: current.cancel_at_period_end,
      p_observed_at: observedAt,
    })
    if (recordError) throw recordError
    return { received: true }
  }),
)
