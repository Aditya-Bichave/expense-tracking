-- A person's backups: who may see them, conflicts, and how many are kept.
BEGIN;
CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
  $$ SELECT NULLIF(current_setting('test.uid', true), '')::uuid $$;
INSERT INTO auth.users (id) VALUES
  ('b0000000-0000-4000-8000-000000000001'),
  ('b0000000-0000-4000-8000-000000000002');

SET LOCAL ROLE authenticated;
SET LOCAL test.uid = 'b0000000-0000-4000-8000-000000000001';

DO $$
DECLARE first_id UUID; second_id UUID;
BEGIN
  SELECT id INTO first_id FROM public.save_backup(NULL, 3, '{}');
  ASSERT first_id IS NOT NULL, 'the first backup is saved';

  BEGIN
    PERFORM public.save_backup(NULL, 1, '{}');
    RAISE EXCEPTION 'a device that does not know the newest backup was let through';
  EXCEPTION WHEN SQLSTATE 'PT409' THEN NULL;
  END;

  SELECT id INTO second_id FROM public.save_backup(first_id, 4, '{}');
  ASSERT (SELECT count(*) FROM public.user_backups) = 2, 'both are kept';

  BEGIN
    INSERT INTO public.user_backups (user_id, records, payload)
    VALUES (auth.uid(), 1, '{}');
    RAISE EXCEPTION 'a backup was added past the limits';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  FOR i IN 1..6 LOOP
    SELECT id INTO second_id FROM public.save_backup(second_id, i, '{}');
  END LOOP;
  ASSERT (SELECT count(*) FROM public.user_backups) = 3, 'three of one day are kept';
  ASSERT (SELECT records FROM public.user_backups ORDER BY created_at DESC LIMIT 1) = 6,
    'the newest is among them';
END $$;

-- Older days: one copy each, for the last seven days that have any.
RESET ROLE;
INSERT INTO public.user_backups (user_id, created_at, records, payload)
SELECT 'b0000000-0000-4000-8000-000000000001', now() - (d || ' days')::INTERVAL - (n || ' minutes')::INTERVAL, 100 + d, '{}'
FROM generate_series(1, 10) d, generate_series(1, 2) n;
SET LOCAL ROLE authenticated;
DO $$
DECLARE latest UUID;
BEGIN
  SELECT id INTO latest FROM public.user_backups ORDER BY created_at DESC LIMIT 1;
  PERFORM public.save_backup(latest, 7, '{}');
  ASSERT (SELECT count(*) FROM public.user_backups) = 9,
    format('three of today and six older days, not %s', (SELECT count(*) FROM public.user_backups));
END $$;

-- Someone else sees and deletes nothing.
SET LOCAL test.uid = 'b0000000-0000-4000-8000-000000000002';
DO $$
BEGIN
  ASSERT (SELECT count(*) FROM public.user_backups) = 0, 'backups are private';
  DELETE FROM public.user_backups;
END $$;
RESET ROLE;
DO $$
BEGIN
  ASSERT (SELECT count(*) FROM public.user_backups) = 9, 'nobody else can delete them';
  PERFORM public.erase_account('b0000000-0000-4000-8000-000000000001');
  ASSERT (SELECT count(*) FROM public.user_backups) = 0, 'they go with the account';
END $$;
ROLLBACK;
