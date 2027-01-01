-- Brings the schema from the four migrations before this one up to what the app
-- and the edge functions expect.
--
-- The production database was also changed by hand in the dashboard. Section 1
-- repeats those changes so that a new database gets them too; in production it
-- finds everything in place and does nothing.

-- ---------------------------------------------------------------------------
-- 1. Changes that were made by hand in production
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'profiles' AND column_name = 'user_id'
  ) THEN
    ALTER TABLE public.profiles RENAME COLUMN user_id TO id;
    ALTER TABLE public.profiles RENAME COLUMN display_name TO full_name;
    ALTER TABLE public.profiles DROP CONSTRAINT profiles_user_id_fkey;
    ALTER TABLE public.profiles
      ADD COLUMN email TEXT UNIQUE,
      ADD COLUMN avatar_url TEXT,
      ADD COLUMN currency TEXT DEFAULT 'INR',
      ADD COLUMN timezone TEXT DEFAULT 'Asia/Kolkata',
      ADD COLUMN updated_at TIMESTAMPTZ DEFAULT now(),
      ADD CONSTRAINT profiles_phone_key UNIQUE (phone),
      ADD CONSTRAINT profiles_id_fkey
        FOREIGN KEY (id) REFERENCES auth.users (id) ON DELETE CASCADE;
  END IF;

  IF to_regtype('public.budget_period') IS NULL THEN
    CREATE TYPE public.budget_period AS ENUM ('daily', 'weekly', 'monthly', 'yearly');
  END IF;
  IF to_regtype('public.goal_status') IS NULL THEN
    CREATE TYPE public.goal_status AS ENUM ('active', 'achieved', 'archived');
  END IF;
  IF to_regtype('public.recurring_frequency') IS NULL THEN
    CREATE TYPE public.recurring_frequency AS ENUM ('daily', 'weekly', 'monthly', 'yearly');
  END IF;
END;
$$;

-- No released code uses these four tables yet.
CREATE TABLE IF NOT EXISTS public.group_budgets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.groups (id) ON DELETE CASCADE,
  created_by UUID NOT NULL REFERENCES auth.users (id),
  category_id UUID NOT NULL,
  amount NUMERIC(15, 2) NOT NULL,
  period public.budget_period NOT NULL DEFAULT 'monthly',
  start_date DATE NOT NULL,
  end_date DATE,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.group_goals (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.groups (id) ON DELETE CASCADE,
  created_by UUID NOT NULL REFERENCES auth.users (id),
  name TEXT NOT NULL,
  target_amount NUMERIC(15, 2) NOT NULL,
  current_amount NUMERIC(15, 2) DEFAULT 0,
  deadline DATE,
  status public.goal_status DEFAULT 'active',
  icon TEXT,
  color TEXT,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.group_goal_contributions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  goal_id UUID NOT NULL REFERENCES public.group_goals (id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users (id),
  amount NUMERIC(15, 2) NOT NULL,
  note TEXT,
  contributed_at TIMESTAMPTZ DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.recurring_expenses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.groups (id) ON DELETE CASCADE,
  created_by UUID NOT NULL REFERENCES auth.users (id),
  title TEXT NOT NULL,
  amount NUMERIC(15, 2) NOT NULL,
  currency TEXT DEFAULT 'USD',
  frequency public.recurring_frequency NOT NULL,
  interval INTEGER DEFAULT 1,
  start_date DATE NOT NULL,
  next_run_at TIMESTAMPTZ NOT NULL,
  last_run_at TIMESTAMPTZ,
  notes TEXT,
  split_config JSONB NOT NULL DEFAULT '{}'::jsonb,
  is_active BOOLEAN DEFAULT true,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_recurring_expenses_next_run
  ON public.recurring_expenses (next_run_at) WHERE is_active = true;

CREATE OR REPLACE FUNCTION public.update_group_goal_amount()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
BEGIN
  IF TG_OP IN ('DELETE', 'UPDATE') THEN
    UPDATE public.group_goals
    SET current_amount = current_amount - OLD.amount, updated_at = now()
    WHERE id = OLD.goal_id;
  END IF;
  IF TG_OP IN ('INSERT', 'UPDATE') THEN
    UPDATE public.group_goals
    SET current_amount = current_amount + NEW.amount, updated_at = now()
    WHERE id = NEW.goal_id;
  END IF;
  RETURN NULL;
END;
$$;
CREATE OR REPLACE TRIGGER update_goal_amount_trigger
  AFTER INSERT OR DELETE OR UPDATE ON public.group_goal_contributions
  FOR EACH ROW EXECUTE FUNCTION public.update_group_goal_amount();
CREATE OR REPLACE TRIGGER update_group_budgets_updated_at
  BEFORE UPDATE ON public.group_budgets
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
CREATE OR REPLACE TRIGGER update_group_goals_updated_at
  BEFORE UPDATE ON public.group_goals
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
CREATE OR REPLACE TRIGGER update_recurring_expenses_updated_at
  BEFORE UPDATE ON public.recurring_expenses
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

INSERT INTO storage.buckets (id, name, public) VALUES ('avatars', 'avatars', true)
ON CONFLICT (id) DO NOTHING;
DROP POLICY IF EXISTS "Anyone can view avatars" ON storage.objects;
CREATE POLICY "Anyone can view avatars" ON storage.objects
  FOR SELECT USING (bucket_id = 'avatars');

-- ---------------------------------------------------------------------------
-- 2. Columns the app reads and writes
-- ---------------------------------------------------------------------------
ALTER TABLE public.groups
  ADD COLUMN IF NOT EXISTS type TEXT NOT NULL DEFAULT 'custom'
    CHECK (type IN ('trip', 'couple', 'home', 'custom')),
  ADD COLUMN IF NOT EXISTS currency TEXT NOT NULL DEFAULT 'USD',
  ADD COLUMN IF NOT EXISTS photo_url TEXT,
  ADD COLUMN IF NOT EXISTS is_archived BOOLEAN NOT NULL DEFAULT false;

UPDATE public.group_members SET role = 'member' WHERE role IS NULL;
ALTER TABLE public.group_members
  ALTER COLUMN role SET NOT NULL,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();

-- category_id is text: the app's built-in categories have names, not UUIDs.
-- deleted_at marks expenses that are in the trash.
ALTER TABLE public.expenses
  ADD COLUMN IF NOT EXISTS description TEXT,
  ADD COLUMN IF NOT EXISTS category_id TEXT,
  ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;
UPDATE public.expenses SET description = title WHERE description IS NULL;

ALTER TABLE public.expense_splits
  ADD COLUMN IF NOT EXISTS share_type TEXT
    CHECK (share_type IN ('EQUAL', 'EXACT', 'PERCENT', 'SHARE')),
  ADD COLUMN IF NOT EXISTS share_value NUMERIC(12, 2),
  ADD COLUMN IF NOT EXISTS computed_amount NUMERIC(12, 2);

ALTER TABLE public.settlements
  ADD COLUMN IF NOT EXISTS note TEXT,
  ADD COLUMN IF NOT EXISTS proof_url TEXT;

-- ---------------------------------------------------------------------------
-- 3. Invites, push notifications and reminders
-- ---------------------------------------------------------------------------
-- Replaces `invites`, which stored the invite token in readable form.
CREATE TABLE IF NOT EXISTS public.group_invites (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.groups (id) ON DELETE CASCADE,
  token_hash TEXT UNIQUE NOT NULL,
  role public.group_role DEFAULT 'member',
  created_by UUID NOT NULL REFERENCES auth.users (id),
  expires_at TIMESTAMPTZ NOT NULL,
  max_uses INT DEFAULT 0, -- 0 means unlimited
  uses_count INT DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.invites) THEN
    RAISE WARNING 'public.invites is not empty and was kept';
  ELSE
    DROP TABLE public.invites;
  END IF;
END;
$$;

CREATE TABLE IF NOT EXISTS public.user_fcm_tokens (
  user_id UUID NOT NULL REFERENCES public.profiles (id) ON DELETE CASCADE,
  device_id TEXT NOT NULL,
  fcm_token TEXT NOT NULL,
  platform TEXT NOT NULL CHECK (platform IN ('ios', 'android', 'web')),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, device_id)
);

-- Written only by the send-nudge function, to limit how often it can be used.
CREATE TABLE IF NOT EXISTS public.nudge_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.groups (id) ON DELETE CASCADE,
  from_user_id UUID NOT NULL REFERENCES public.profiles (id) ON DELETE CASCADE,
  to_user_id UUID NOT NULL REFERENCES public.profiles (id) ON DELETE CASCADE,
  amount_owed NUMERIC NOT NULL,
  currency TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- 4. New users and new groups
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
BEGIN
  INSERT INTO public.profiles (id, phone, email)
  VALUES (NEW.id, NULLIF(NEW.phone, ''), NULLIF(NEW.email, ''))
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;
-- auth.users belongs to Supabase, so leave an existing trigger alone.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'auth.users'::regclass AND tgname = 'on_auth_user_created'
  ) THEN
    CREATE TRIGGER on_auth_user_created
      AFTER INSERT ON auth.users
      FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
  END IF;
END;
$$;

-- Whoever creates a group becomes its admin.
CREATE OR REPLACE FUNCTION public.handle_new_group()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
BEGIN
  INSERT INTO public.group_members (group_id, user_id, role)
  VALUES (NEW.id, NEW.created_by, 'admin');
  RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER on_group_created
  AFTER INSERT ON public.groups
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_group();
CREATE OR REPLACE TRIGGER update_group_members_updated_at
  BEFORE UPDATE ON public.group_members
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ---------------------------------------------------------------------------
-- 5. Indexes for the joins and security rules
-- ---------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_expenses_category_id ON public.expenses (category_id);
CREATE INDEX IF NOT EXISTS idx_expenses_deleted_at
  ON public.expenses (deleted_at) WHERE deleted_at IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_expense_splits_expense_id ON public.expense_splits (expense_id);
CREATE INDEX IF NOT EXISTS idx_expense_splits_user_id ON public.expense_splits (user_id);
CREATE INDEX IF NOT EXISTS idx_expense_payers_expense_id ON public.expense_payers (expense_id);
CREATE INDEX IF NOT EXISTS idx_expense_payers_payer_user_id
  ON public.expense_payers (payer_user_id);
CREATE INDEX IF NOT EXISTS idx_recurring_rules_user_id ON public.recurring_rules (user_id);
CREATE INDEX IF NOT EXISTS idx_group_invites_group_id ON public.group_invites (group_id);
CREATE INDEX IF NOT EXISTS idx_nudge_lookup
  ON public.nudge_logs (from_user_id, to_user_id, group_id, created_at DESC);
