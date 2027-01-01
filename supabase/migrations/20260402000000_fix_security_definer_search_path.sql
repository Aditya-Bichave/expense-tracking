-- Pin search_path on every SECURITY DEFINER function in the public schema
-- (Supabase lint 0011, function_search_path_mutable).
--
-- This alters the functions in place instead of redefining them. Redefining
-- would silently replace whatever body the database currently runs, and a stale
-- copy would drop checks such as the group-membership test in
-- create_expense_transaction.

DO $$
DECLARE
  fn regprocedure;
BEGIN
  FOR fn IN
    SELECT p.oid::regprocedure
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef
      AND p.prokind = 'f'
      -- Functions installed by extensions are not ours to alter.
      AND NOT EXISTS (
        SELECT 1 FROM pg_depend d
        WHERE d.classid = 'pg_proc'::regclass AND d.objid = p.oid AND d.deptype = 'e'
      )
  LOOP
    EXECUTE format('ALTER FUNCTION %s SET search_path = public, pg_temp', fn);
  END LOOP;
END;
$$;
