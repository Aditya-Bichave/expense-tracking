-- Run against a database with all migrations applied; changes nothing.
-- Any failed check raises, which fails the run.
BEGIN;

CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
  $$ SELECT nullif(current_setting('test.uid', true), '')::uuid $$;
GRANT USAGE ON SCHEMA auth, public TO anon, authenticated, service_role;
-- As Supabase sets it up.
GRANT ALL ON ALL TABLES IN SCHEMA public TO service_role;
GRANT EXECUTE ON FUNCTION auth.uid() TO anon, authenticated, service_role;

CREATE FUNCTION pg_temp.check_that(ok boolean, what text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  IF ok IS NOT TRUE THEN RAISE EXCEPTION 'FAILED: %', what; END IF;
END;
$$;
CREATE FUNCTION pg_temp.check_denied(statement text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE statement;
  RAISE EXCEPTION 'FAILED: allowed: %', statement USING ERRCODE = 'P0999';
EXCEPTION WHEN insufficient_privilege THEN NULL;
END;
$$;

INSERT INTO auth.users (id, email) VALUES
  ('00000000-0000-4000-8000-00000000000a', 'a@example.test'),
  ('00000000-0000-4000-8000-00000000000b', 'b@example.test');
INSERT INTO public.profiles (id, email) VALUES
  ('00000000-0000-4000-8000-00000000000a', 'a@example.test'),
  ('00000000-0000-4000-8000-00000000000b', 'b@example.test')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.billing_prices VALUES
  ('price_on', 'month', 499, 'USD', 7, true),
  ('price_off', 'month', 999, 'USD', 0, false);
INSERT INTO public.billing_customers (user_id, customer_id)
  VALUES ('00000000-0000-4000-8000-00000000000a', 'cus_a');

-- A state that was read earlier does not replace a later one.
SELECT public.record_subscription('00000000-0000-4000-8000-00000000000a',
  'stripe', 'sub_a', 'active', 'price_on', '2030-02-01', false, '2030-01-02');
SELECT public.record_subscription('00000000-0000-4000-8000-00000000000a',
  'stripe', 'sub_a', 'incomplete', 'price_on', '2030-01-01', false, '2030-01-01');
SELECT pg_temp.check_that(
  (SELECT status FROM public.subscriptions) = 'active', 'late event ignored');
SELECT public.record_subscription('00000000-0000-4000-8000-00000000000a',
  'stripe', 'sub_a', 'canceled', 'price_on', '2030-02-01', true, '2030-01-03');
SELECT pg_temp.check_that(
  (SELECT status = 'canceled' AND cancel_at_period_end FROM public.subscriptions),
  'newer event applied');

SET LOCAL ROLE authenticated;
SET LOCAL test.uid = '00000000-0000-4000-8000-00000000000a';
SELECT pg_temp.check_that(
  (SELECT count(*) FROM public.subscriptions) = 1, 'own plan visible');
SELECT pg_temp.check_that(
  (SELECT array_agg(id) FROM public.billing_prices) = ARRAY['price_on'],
  'only prices on sale visible');
SELECT pg_temp.check_denied($$UPDATE public.subscriptions SET status = 'active'$$);
SELECT pg_temp.check_denied($$INSERT INTO public.billing_prices VALUES ('x', 'month', 1, 'USD', 0, true)$$);
SELECT pg_temp.check_denied('SELECT * FROM public.billing_customers');
SELECT pg_temp.check_denied($$SELECT public.record_subscription(auth.uid(), 'stripe', 's', 'active', 'p', '2099-01-01', false, now())$$);
SELECT pg_temp.check_denied('SELECT public.erase_account(auth.uid())');
SET LOCAL test.uid = '00000000-0000-4000-8000-00000000000b';
SELECT pg_temp.check_that(
  (SELECT count(*) FROM public.subscriptions) = 0, 'plans of others hidden');
RESET ROLE;

-- Deleting an account: shared groups stay, with an admin; lone ones go.
INSERT INTO public.groups (id, name, created_by) VALUES
  ('00000000-0000-4000-8000-0000000000c1', 'Shared', '00000000-0000-4000-8000-00000000000a'),
  ('00000000-0000-4000-8000-0000000000c2', 'Alone', '00000000-0000-4000-8000-00000000000a');
INSERT INTO public.group_members (group_id, user_id, role) VALUES
  ('00000000-0000-4000-8000-0000000000c1', '00000000-0000-4000-8000-00000000000a', 'admin'),
  ('00000000-0000-4000-8000-0000000000c2', '00000000-0000-4000-8000-00000000000a', 'admin')
ON CONFLICT (group_id, user_id) DO NOTHING;
INSERT INTO public.group_members (group_id, user_id, role) VALUES
  ('00000000-0000-4000-8000-0000000000c1', '00000000-0000-4000-8000-00000000000b', 'viewer');

SET LOCAL ROLE service_role;
SELECT public.erase_account('00000000-0000-4000-8000-00000000000a');
SELECT public.erase_account('00000000-0000-4000-8000-00000000000a'); -- a retry
RESET ROLE;
SELECT pg_temp.check_that(
  (SELECT array_agg(name) FROM public.groups) = ARRAY['Shared'], 'lone group gone');
SELECT pg_temp.check_that(
  (SELECT role FROM public.group_members
   WHERE user_id = '00000000-0000-4000-8000-00000000000b') = 'admin',
  'someone else runs the group');
SELECT pg_temp.check_that(
  (SELECT full_name = 'Deleted user' AND email IS NULL FROM public.profiles
   WHERE id = '00000000-0000-4000-8000-00000000000a'), 'profile erased');

ROLLBACK;
