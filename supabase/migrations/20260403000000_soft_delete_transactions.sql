-- Soft-delete support: rows with a deleted_at are in the trash.

ALTER TABLE public.expenses ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;
CREATE INDEX IF NOT EXISTS idx_expenses_deleted_at
  ON public.expenses (deleted_at) WHERE deleted_at IS NOT NULL;

-- Incomes are device-local today and no migration creates public.incomes, so
-- only alter the table where it exists.
DO $$
BEGIN
  IF to_regclass('public.incomes') IS NOT NULL THEN
    ALTER TABLE public.incomes ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;
    CREATE INDEX IF NOT EXISTS idx_incomes_deleted_at
      ON public.incomes (deleted_at) WHERE deleted_at IS NOT NULL;
  END IF;
END;
$$;
