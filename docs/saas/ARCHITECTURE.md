# SaaS Architecture and Plan

How the app charges for Pro, what has to be set up before it can, and what is
still missing for a full SaaS product.

## Parts

| Part | Where | Job |
| --- | --- | --- |
| App (front end) | `lib/`, Flutter for web, Android and iOS | Everything the user sees. Works offline on local data |
| Back end | `supabase/`: Postgres, auth, edge functions | Accounts, groups, plans |
| Web hosting | Vercel | Serves the built web app, runs no code |
| Payments | Stripe | Cards, invoices, renewals, cancellation pages |

The two ends are separate: the app talks to the back end only through Supabase's
API, and the database decides what a user may read or write.

## How a payment travels

1. `UpgradePage` reads the prices on sale from `billing_prices`.
2. The app calls the `billing` function, which checks the price, creates the Stripe
   customer once, and answers with a checkout address.
3. The user pays on Stripe's page. Card details never reach this project.
4. Stripe calls `stripe-webhook`. It checks the signature, reads the customer's
   plans from Stripe and stores the result with `record_subscription`.
5. The app reads `subscriptions` and unlocks Pro.

Webhooks can arrive late, twice or out of order. That is harmless, because each one
makes us read the current state, and an older reading never replaces a newer one.

## Rules that protect money and data

*   Users can read their own plan and the prices on sale. Only the edge functions
    can write either. `supabase/tests/billing_test.sql` checks this in CI.
*   Checkout returns only to an address in `ALLOWED_ORIGINS`.
*   One trial per account, decided on the server.
*   Deleting an account deletes the Stripe customer first, which ends the plan.
*   Pro lasts three days past its period, so a slow renewal locks nobody out.
*   The last known plan is stored on the device, so Pro works offline.

**Pro is checked on the device.** All Pro features today compute on local data, so a
skilled user could unlock them by changing the app. A feature that costs money to
run must be checked in its edge function, by reading `subscriptions` there.

## Setting it up

Nothing below exists until someone with access to the accounts does it.

### Sign-in (Supabase dashboard, Authentication)

1. URL configuration: set the site URL, and allow the redirects
   `https://<site>/login-callback` and `io.supabase.expensetracker://login-callback`.
2. Google: create an OAuth client in Google Cloud, enter its id and secret.
3. Apple: needs a paid Apple developer account, a Services ID and a key.
4. Phone: needs an SMS provider such as Twilio. India also requires DLT
   registration of the sender and the message text.
5. Email: set up your own SMTP server. The built-in one is limited to a few mails
   an hour and is not meant for production.

Until a method is set up, its button answers "This way to sign in isn’t available yet".

### Payments

1. In Stripe, create a product with a monthly and a yearly price, and turn on the
   customer portal.
2. Add a webhook to `https://<project>.supabase.co/functions/v1/stripe-webhook` for
   `customer.subscription.created`, `.updated` and `.deleted`.
3. In Supabase, Edge Functions, Secrets: set `STRIPE_SECRET_KEY` and
   `STRIPE_WEBHOOK_SECRET`.
4. Add the prices, with the same amounts as in Stripe (in cents or paise):

   ```sql
   INSERT INTO public.billing_prices (id, billing_interval, unit_amount, currency, trial_days)
   VALUES ('price_…', 'month', 499, 'USD', 7),
          ('price_…', 'year', 3999, 'USD', 7);
   ```

Do all of this with Stripe's test keys first and buy a plan with a test card.

**If the business is in India:** check that Stripe accepts new accounts there before
building on it. Razorpay is the usual alternative and supports UPI AutoPay. Only the
`billing` and webhook functions would change; `subscriptions` has a `provider` column
for this.

**Phone apps:** Apple and Google want their own billing for digital plans, so the
app offers the checkout on the web only. People who bought on the web have Pro in the
phone app too.

## What is still missing

In the order it should be done:

1. **Cloud backup of personal data.** Only groups and their expenses sync. Personal
   transactions, budgets and goals live on one device, so a paying user who loses a
   phone loses them unless they made a backup file. Solve this before charging.
2. Terms, privacy policy and refund policy, linked from the upgrade page.
3. In-app purchase for Android and iOS.
4. Server-side checks for the first feature that costs money to run.
5. Error and uptime monitoring, and daily database backups (a paid Supabase plan).
6. Family plan, bank import, receipt scanning.

## Cost to run

The fixed costs are the Supabase, Vercel and Apple developer plans; Stripe and the SMS
provider charge per use. Vercel's free plan does not allow commercial use. Check the
current prices before setting yours.
