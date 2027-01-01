import { serve } from 'https://deno.land/std@0.177.0/http/server.ts'
import { adminClient, requireUser } from '../_shared/auth.ts'
import { appOrigin, HttpError, jsonHandler, readJson } from '../_shared/http.ts'
import { isEntitled, stripe } from '../_shared/stripe.ts'

serve(
  jsonHandler(async (req) => {
    const { user } = await requireUser(req)
    const body = await readJson(req)
    const secretKey = Deno.env.get('STRIPE_SECRET_KEY')
    if (!secretKey) throw new HttpError(404, 'Payments are not open yet.')
    if (user.is_anonymous) throw new HttpError(403, 'Create an account first.')

    const db = adminClient()
    const upgradeUrl = `${appOrigin(req)}/#/upgrade`
    const { data: customer, error: customerError } = await db
      .from('billing_customers')
      .select('customer_id')
      .eq('user_id', user.id)
      .maybeSingle()
    if (customerError) throw customerError

    if (body.action === 'portal') {
      if (!customer) throw new HttpError(404, 'You have no plan to manage.')
      const portal = await stripe<{ url: string }>(
        secretKey,
        'POST',
        'billing_portal/sessions',
        { customer: customer.customer_id, return_url: upgradeUrl },
      )
      return { url: portal.url }
    }
    if (body.action !== 'checkout') throw new HttpError(400, 'Unknown action')
    if (typeof body.price_id !== 'string') throw new HttpError(400, 'Invalid price_id')

    const [{ data: price, error: priceError }, { data: plan, error: planError }] =
      await Promise.all([
        db
          .from('billing_prices')
          .select('id, trial_days')
          .eq('id', body.price_id)
          .eq('active', true)
          .maybeSingle(),
        db.from('subscriptions').select('status').eq('user_id', user.id).maybeSingle(),
      ])
    if (priceError) throw priceError
    if (planError) throw planError
    if (!price) throw new HttpError(404, 'That price is no longer on sale.')
    if (plan && isEntitled(plan.status)) {
      throw new HttpError(409, 'You already have Pro.')
    }

    let customerId = customer?.customer_id
    if (!customerId) {
      // The same key twice gives the same customer, so two quick taps do not
      // leave one that the webhook cannot place.
      const created = await stripe<{ id: string }>(
        secretKey,
        'POST',
        'customers',
        { email: user.email, metadata: { user_id: user.id } },
        `customer-${user.id}`,
      )
      customerId = created.id
      const { error } = await db
        .from('billing_customers')
        .upsert({ user_id: user.id, customer_id: customerId })
      if (error) throw error
    }

    const session = await stripe<{ url: string }>(
      secretKey,
      'POST',
      'checkout/sessions',
      {
        mode: 'subscription',
        customer: customerId,
        line_items: [{ price: price.id, quantity: 1 }],
        allow_promotion_codes: true,
        // One trial per account.
        subscription_data:
          !plan && price.trial_days > 0
            ? { trial_period_days: price.trial_days }
            : undefined,
        success_url: `${upgradeUrl}?checkout=success`,
        cancel_url: upgradeUrl,
      },
    )
    return { url: session.url }
  }),
)
