-- One object that each early migration leaves behind, so that a database whose
-- history table is empty can be compared with supabase/migrations. Lists the
-- versions whose object exists.
--
-- Only migrations older than the automatic deploy need a line here. Everything
-- after that is recorded by the Supabase CLI when it runs.
WITH col AS (
  SELECT table_name || '.' || column_name AS name
  FROM information_schema.columns WHERE table_schema = 'public'
)
SELECT version FROM (VALUES
  ('20240320000001', to_regclass('public.expense_splits') IS NOT NULL),
  ('20240523000000', 'profiles.full_name' IN (SELECT name FROM col)),
  ('20240524000000', to_regclass('public.group_invites') IS NOT NULL),
  ('20240524000001', 'groups.is_archived' IN (SELECT name FROM col)),
  ('20240525000001', 'expense_splits.computed_amount' IN (SELECT name FROM col)),
  ('20260218140000', to_regclass('public.recurring_rules') IS NOT NULL),
  ('20260225100000', 'expenses.client_generated_id' IN (SELECT name FROM col)),
  ('20260226100000', to_regclass('public.user_fcm_tokens') IS NOT NULL),
  ('20260309000000', to_regclass('public.group_net_balances') IS NOT NULL),
  ('20260312133000', 'group_members.updated_at' IN (SELECT name FROM col)),
  ('20260401000000', EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'ensure_settled_before_leave')),
  ('20260402000000', EXISTS (SELECT 1 FROM pg_proc WHERE pronamespace = 'public'::regnamespace AND prosecdef)
    AND NOT EXISTS (SELECT 1 FROM pg_proc WHERE pronamespace = 'public'::regnamespace AND prosecdef AND proconfig IS NULL)),
  ('20260402000001', EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'Users can select own recurring rules')),
  ('20260403000000', 'expenses.deleted_at' IN (SELECT name FROM col)),
  ('20260418000000', to_regclass('public.idx_recurring_rules_user_id') IS NOT NULL),
  ('20270101000000', EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'private' AND p.proname = 'is_group_member'))
) AS marker (version, present)
WHERE present
ORDER BY version
