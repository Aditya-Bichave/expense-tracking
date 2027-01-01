-- Paid plans and account deletion. See docs/saas/ARCHITECTURE.md.
--
-- Nobody but the edge functions writes here: a user may read their own plan and
-- the prices on sale, and nothing else.

CREATE TABLE public.billing_prices (
  id TEXT PRIMARY KEY, -- the price's id at the payment provider
  billing_interval TEXT NOT NULL CHECK (billing_interval IN ('month', 'year')),
  unit_amount INTEGER NOT NULL CHECK (unit_amount > 0), -- in the smallest unit
  currency TEXT NOT NULL CHECK (currency ~ '^[A-Z]{3}$'),
  trial_days INTEGER NOT NULL DEFAULT 0 CHECK (trial_days BETWEEN 0 AND 90),
  active BOOLEAN NOT NULL DEFAULT true
);

CREATE TABLE public.billing_customers (
  user_id UUID PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  customer_id TEXT NOT NULL UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.subscriptions (
  user_id UUID PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  provider TEXT NOT NULL,
  provider_subscription_id TEXT NOT NULL UNIQUE,
  status TEXT NOT NULL,
  price_id TEXT,
  current_period_end TIMESTAMPTZ,
  cancel_at_period_end BOOLEAN NOT NULL DEFAULT false,
  observed_at TIMESTAMPTZ NOT NULL
);

ALTER TABLE public.billing_prices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.billing_customers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.subscriptions ENABLE ROW LEVEL SECURITY;

-- Supabase grants everything on new tables to these roles by default.
REVOKE ALL ON public.billing_prices, public.billing_customers, public.subscriptions
  FROM anon, authenticated;
GRANT SELECT ON public.billing_prices TO anon, authenticated;
GRANT SELECT ON public.subscriptions TO authenticated;
GRANT ALL ON public.billing_prices, public.billing_customers, public.subscriptions
  TO service_role;

CREATE POLICY "Anyone can view prices on sale" ON public.billing_prices
  FOR SELECT TO anon, authenticated USING (active);
CREATE POLICY "Users can view own subscription" ON public.subscriptions
  FOR SELECT TO authenticated USING (user_id = auth.uid());

-- Webhooks arrive late, twice and out of order. Each one makes us read the
-- current state from the provider, and a state read earlier never replaces one
-- read later.
CREATE FUNCTION public.record_subscription(
  p_user_id UUID,
  p_provider TEXT,
  p_subscription_id TEXT,
  p_status TEXT,
  p_price_id TEXT,
  p_current_period_end TIMESTAMPTZ,
  p_cancel_at_period_end BOOLEAN,
  p_observed_at TIMESTAMPTZ
) RETURNS VOID LANGUAGE sql SECURITY INVOKER
SET search_path = public, pg_temp AS $$
  INSERT INTO public.subscriptions AS s (
    user_id, provider, provider_subscription_id, status, price_id,
    current_period_end, cancel_at_period_end, observed_at
  ) VALUES (
    p_user_id, p_provider, p_subscription_id, p_status, p_price_id,
    p_current_period_end, p_cancel_at_period_end, p_observed_at
  )
  ON CONFLICT (user_id) DO UPDATE SET
    provider = excluded.provider,
    provider_subscription_id = excluded.provider_subscription_id,
    status = excluded.status,
    price_id = excluded.price_id,
    current_period_end = excluded.current_period_end,
    cancel_at_period_end = excluded.cancel_at_period_end,
    observed_at = excluded.observed_at
  WHERE s.observed_at <= excluded.observed_at;
$$;

-- Removes what identifies a person. Shared expenses stay, under "Deleted user":
-- they are also the other members' records, and their balances depend on them.
CREATE FUNCTION public.erase_account(p_user_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY INVOKER
SET search_path = public, pg_temp AS $$
BEGIN
  -- Groups nobody else is in.
  DELETE FROM public.groups g
  WHERE EXISTS (
    SELECT 1 FROM public.group_members
    WHERE group_id = g.id AND user_id = p_user_id
  ) AND NOT EXISTS (
    SELECT 1 FROM public.group_members
    WHERE group_id = g.id AND user_id <> p_user_id
  );

  -- A group must keep an admin who can still sign in.
  UPDATE public.group_members SET role = 'admin'
  WHERE id IN (
    SELECT DISTINCT ON (other.group_id) other.id
    FROM public.group_members mine
    JOIN public.group_members other
      ON other.group_id = mine.group_id AND other.user_id <> p_user_id
    WHERE mine.user_id = p_user_id AND mine.role = 'admin'
      AND NOT EXISTS (
        SELECT 1 FROM public.group_members a
        WHERE a.group_id = mine.group_id AND a.role = 'admin'
          AND a.user_id <> p_user_id
      )
    ORDER BY other.group_id, (other.role = 'member') DESC, other.joined_at, other.id
  );
  UPDATE public.group_members SET role = 'viewer'
  WHERE user_id = p_user_id AND role <> 'viewer';

  DELETE FROM public.user_backups WHERE user_id = p_user_id;
  DELETE FROM public.user_fcm_tokens WHERE user_id = p_user_id;
  DELETE FROM public.nudge_logs WHERE from_user_id = p_user_id OR to_user_id = p_user_id;
  DELETE FROM public.group_invites WHERE created_by = p_user_id;
  UPDATE public.profiles
  SET full_name = 'Deleted user', email = NULL, phone = NULL, avatar_url = NULL,
      upi_id = NULL, updated_at = now()
  WHERE id = p_user_id;
END;
$$;

REVOKE ALL ON FUNCTION
  public.record_subscription(UUID, TEXT, TEXT, TEXT, TEXT, TIMESTAMPTZ, BOOLEAN, TIMESTAMPTZ),
  public.erase_account(UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION
  public.record_subscription(UUID, TEXT, TEXT, TEXT, TEXT, TIMESTAMPTZ, BOOLEAN, TIMESTAMPTZ),
  public.erase_account(UUID)
  TO service_role;
