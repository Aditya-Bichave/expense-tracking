-- Copies of a person's own data, so that losing a phone does not lose it.
-- The app decides when to save one. Each row is a complete copy.

CREATE TABLE public.user_backups (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),
  records INTEGER NOT NULL CHECK (records >= 0),
  payload TEXT NOT NULL CHECK (octet_length(payload) <= 8388608)
);
CREATE INDEX user_backups_newest ON public.user_backups (user_id, created_at DESC);

ALTER TABLE public.user_backups ENABLE ROW LEVEL SECURITY;
-- Supabase grants everything on new tables to these roles by default. Saving
-- goes through the function below, which limits how much one person can store.
REVOKE ALL ON public.user_backups FROM anon, authenticated;
GRANT SELECT, DELETE ON public.user_backups TO authenticated;
GRANT ALL ON public.user_backups TO service_role;

CREATE POLICY "Users can view own backups" ON public.user_backups
  FOR SELECT TO authenticated USING (user_id = auth.uid());
CREATE POLICY "Users can delete own backups" ON public.user_backups
  FOR DELETE TO authenticated USING (user_id = auth.uid());

-- p_base is the newest backup the device knows of. If another device has saved
-- one since, this refuses, and the person chooses which copy to keep.
CREATE FUNCTION public.save_backup(p_base UUID, p_records INTEGER, p_payload TEXT)
RETURNS TABLE (id UUID, created_at TIMESTAMPTZ, records INTEGER)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
#variable_conflict use_column
DECLARE
  v_user UUID := auth.uid();
  v_latest UUID;
  v_latest_at TIMESTAMPTZ;
  v_new UUID;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Not signed in' USING ERRCODE = '42501';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_user::TEXT, 20270103));

  SELECT b.id, b.created_at INTO v_latest, v_latest_at FROM public.user_backups b
  WHERE b.user_id = v_user ORDER BY b.created_at DESC LIMIT 1;
  IF v_latest IS DISTINCT FROM p_base THEN
    RAISE EXCEPTION 'backup_conflict' USING ERRCODE = 'PT409';
  END IF;

  -- Always later than the one before, whatever the clock says.
  INSERT INTO public.user_backups (user_id, created_at, records, payload)
  VALUES (
    v_user,
    GREATEST(clock_timestamp(), v_latest_at + INTERVAL '1 microsecond'),
    p_records, p_payload
  ) RETURNING user_backups.id INTO v_new;

  -- The newest three, and the last one of each of the last seven days with any.
  DELETE FROM public.user_backups WHERE id IN (
    SELECT ranked.id FROM (
      SELECT b.id,
        row_number() OVER (ORDER BY b.created_at DESC) AS n,
        row_number() OVER (
          PARTITION BY (b.created_at AT TIME ZONE 'UTC')::DATE
          ORDER BY b.created_at DESC
        ) AS n_of_day,
        dense_rank() OVER (
          ORDER BY (b.created_at AT TIME ZONE 'UTC')::DATE DESC
        ) AS day
      FROM public.user_backups b WHERE b.user_id = v_user
    ) ranked
    WHERE ranked.n > 3 AND (ranked.n_of_day > 1 OR ranked.day > 7)
  );

  RETURN QUERY SELECT b.id, b.created_at, b.records
    FROM public.user_backups b WHERE b.id = v_new;
END;
$$;
REVOKE ALL ON FUNCTION public.save_backup(UUID, INTEGER, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_backup(UUID, INTEGER, TEXT) TO authenticated;
