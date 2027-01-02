import { serve } from 'https://deno.land/std@0.177.0/http/server.ts'
import { adminClient, requireUser } from '../_shared/auth.ts'
import { HttpError, jsonHandler, readJson } from '../_shared/http.ts'
import { stripe, StripeError } from '../_shared/stripe.ts'

// Every step can run again, so a deletion that failed halfway can be retried.
serve(
  jsonHandler(async (req) => {
    const { user } = await requireUser(req)
    const body = await readJson(req)
    if (body.confirm !== 'DELETE') throw new HttpError(400, 'Not confirmed')
    const db = adminClient()

    // First, because nobody could stop the payments once the account is gone.
    const { data: customer, error: customerError } = await db
      .from('billing_customers')
      .select('customer_id')
      .eq('user_id', user.id)
      .maybeSingle()
    if (customerError) throw customerError
    if (customer) {
      const secretKey = Deno.env.get('STRIPE_SECRET_KEY')
      if (!secretKey) throw new Error('STRIPE_SECRET_KEY missing')
      try {
        // Also cancels the customer's subscriptions, at once.
        await stripe(secretKey, 'DELETE', `customers/${customer.customer_id}`)
      } catch (error) {
        if (!(error instanceof StripeError && error.status === 404)) throw error
      }
      const { error } = await db
        .from('billing_customers')
        .delete()
        .eq('user_id', user.id)
      if (error) throw error
    }

    const avatars = db.storage.from('avatars')
    const { data: files, error: listError } = await avatars.list(user.id)
    if (listError) throw listError
    if (files.length > 0) {
      const { error } = await avatars.remove(
        files.map((file) => `${user.id}/${file.name}`),
      )
      if (error) throw error
    }

    const { error: eraseError } = await db.rpc('erase_account', {
      p_user_id: user.id,
    })
    if (eraseError) throw eraseError

    // Soft: shared expenses still refer to the id. Supabase clears the email,
    // phone and sign-in methods, so the person can register again.
    const { error: deleteError } = await db.auth.admin.deleteUser(user.id, true)
    if (deleteError) throw deleteError
    return { deleted: true }
  }),
)
