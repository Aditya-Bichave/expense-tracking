-- Security hardening: authorization inside SECURITY DEFINER functions,
-- least-privilege EXECUTE grants, non-recursive RLS policies and storage rules.
-- See docs/core/SECURITY_MODEL.md.

-- ---------------------------------------------------------------------------
-- 2. Membership helpers
--
-- A policy on group_members that itself selects from group_members fails with
-- "infinite recursion detected in policy". These helpers are SECURITY DEFINER
-- so they read the table without re-entering RLS. They live outside `public`
-- so the REST API does not expose them.
-- ---------------------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC;
GRANT USAGE ON SCHEMA private TO anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION private.is_group_member(p_group_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.group_members
    WHERE group_id = p_group_id AND user_id = auth.uid()
  );
$$;

-- Viewers are read-only; admins and members may write.
CREATE OR REPLACE FUNCTION private.can_write_group(p_group_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.group_members
    WHERE group_id = p_group_id AND user_id = auth.uid()
      AND role IN ('admin', 'member')
  );
$$;

CREATE OR REPLACE FUNCTION private.is_group_admin(p_group_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.group_members
    WHERE group_id = p_group_id AND user_id = auth.uid() AND role = 'admin'
  );
$$;

CREATE OR REPLACE FUNCTION private.group_has_members(p_group_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp AS $$
  SELECT EXISTS (SELECT 1 FROM public.group_members WHERE group_id = p_group_id);
$$;

CREATE OR REPLACE FUNCTION private.expense_group_id(p_expense_id uuid)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp AS $$
  SELECT group_id FROM public.expenses WHERE id = p_expense_id;
$$;

-- Name and UPI id of someone the caller shares the group with. Exposes only
-- these two fields, so profiles can stay private (email, phone).
CREATE OR REPLACE FUNCTION private.group_member_profile(p_group_id uuid, p_user_id uuid)
RETURNS TABLE (full_name text, upi_id text) LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp AS $$
  SELECT p.full_name, p.upi_id
  FROM public.profiles p
  JOIN public.group_members gm ON gm.user_id = p.id AND gm.group_id = p_group_id
  WHERE p.id = p_user_id AND private.is_group_member(p_group_id);
$$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA private FROM PUBLIC;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA private TO anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 3. RLS policies
-- Policies add up: one forgotten old policy keeps its hole open. Several were
-- created by hand under other names, so all of them go before the new ones come.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  tbl text;
  pol name;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'profiles', 'groups', 'group_members', 'group_invites', 'expenses',
    'expense_payers', 'expense_splits', 'settlements', 'recurring_rules',
    'user_fcm_tokens', 'nudge_logs', 'group_budgets', 'group_goals',
    'group_goal_contributions', 'recurring_expenses'
  ] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tbl);
    FOR pol IN
      SELECT policyname FROM pg_policies WHERE schemaname = 'public' AND tablename = tbl
    LOOP
      EXECUTE format('DROP POLICY %I ON public.%I', pol, tbl);
    END LOOP;
  END LOOP;
END;
$$;

-- profiles
CREATE POLICY "Users can view own profile" ON public.profiles
  FOR SELECT TO authenticated USING (id = auth.uid());
CREATE POLICY "Users can insert own profile" ON public.profiles
  FOR INSERT TO authenticated WITH CHECK (id = auth.uid());
CREATE POLICY "Users can update own profile" ON public.profiles
  FOR UPDATE TO authenticated USING (id = auth.uid()) WITH CHECK (id = auth.uid());

-- groups
-- INSERT ... RETURNING checks this before the trigger adds the creator as a
-- member, hence the second branch.
CREATE POLICY "Users can view joined groups" ON public.groups
  FOR SELECT TO authenticated USING (
    private.is_group_member(id)
    OR (created_by = auth.uid() AND NOT private.group_has_members(id))
  );
CREATE POLICY "Users can create groups" ON public.groups
  FOR INSERT TO authenticated WITH CHECK (created_by = auth.uid());
CREATE POLICY "Admins can update groups" ON public.groups
  FOR UPDATE TO authenticated
  USING (private.is_group_admin(id)) WITH CHECK (private.is_group_admin(id));
CREATE POLICY "Admins can delete groups" ON public.groups
  FOR DELETE TO authenticated USING (private.is_group_admin(id));

-- group_members. Joining happens only through the invite function or the
-- group-creation trigger, so there is no INSERT policy.
CREATE POLICY "Users can view members of their groups" ON public.group_members
  FOR SELECT TO authenticated USING (private.is_group_member(group_id));
CREATE POLICY "Admins can update member roles" ON public.group_members
  FOR UPDATE TO authenticated
  USING (private.is_group_admin(group_id)) WITH CHECK (private.is_group_admin(group_id));
CREATE POLICY "Admins can kick members" ON public.group_members
  FOR DELETE TO authenticated USING (private.is_group_admin(group_id));
CREATE POLICY "Users can leave group" ON public.group_members
  FOR DELETE TO authenticated USING (user_id = auth.uid());

-- group_invites
CREATE POLICY "Admins manage invites" ON public.group_invites
  FOR ALL TO authenticated
  USING (private.is_group_admin(group_id))
  WITH CHECK (private.is_group_admin(group_id) AND created_by = auth.uid());

-- expenses
CREATE POLICY "Members can view expenses" ON public.expenses
  FOR SELECT TO authenticated USING (private.is_group_member(group_id));
CREATE POLICY "Members can insert expenses" ON public.expenses
  FOR INSERT TO authenticated
  WITH CHECK (private.can_write_group(group_id) AND created_by = auth.uid());
CREATE POLICY "Members can update expenses" ON public.expenses
  FOR UPDATE TO authenticated
  USING (private.can_write_group(group_id)) WITH CHECK (private.can_write_group(group_id));
CREATE POLICY "Creators and admins can delete expenses" ON public.expenses
  FOR DELETE TO authenticated USING (
    (created_by = auth.uid() AND private.can_write_group(group_id))
    OR private.is_group_admin(group_id)
  );

-- expense_payers and expense_splits follow their parent expense
CREATE POLICY "Members can view payers" ON public.expense_payers
  FOR SELECT TO authenticated
  USING (private.is_group_member(private.expense_group_id(expense_id)));
CREATE POLICY "Members can insert payers" ON public.expense_payers
  FOR INSERT TO authenticated
  WITH CHECK (private.can_write_group(private.expense_group_id(expense_id)));
CREATE POLICY "Members can delete payers" ON public.expense_payers
  FOR DELETE TO authenticated
  USING (private.can_write_group(private.expense_group_id(expense_id)));

CREATE POLICY "Members can view splits" ON public.expense_splits
  FOR SELECT TO authenticated
  USING (private.is_group_member(private.expense_group_id(expense_id)));
CREATE POLICY "Members can insert splits" ON public.expense_splits
  FOR INSERT TO authenticated
  WITH CHECK (private.can_write_group(private.expense_group_id(expense_id)));
CREATE POLICY "Members can delete splits" ON public.expense_splits
  FOR DELETE TO authenticated
  USING (private.can_write_group(private.expense_group_id(expense_id)));

-- settlements: you can only record a payment you made, for a positive amount
CREATE POLICY "Members can view settlements" ON public.settlements
  FOR SELECT TO authenticated USING (private.is_group_member(group_id));
CREATE POLICY "Members can create settlements" ON public.settlements
  FOR INSERT TO authenticated WITH CHECK (
    private.can_write_group(group_id)
    AND from_user_id = auth.uid()
    AND to_user_id <> from_user_id
    AND amount > 0
    AND EXISTS (
      SELECT 1 FROM public.group_members gm
      WHERE gm.group_id = settlements.group_id AND gm.user_id = settlements.to_user_id
    )
  );

-- recurring_rules: the cron job creates expenses from these with elevated
-- rights, so both group references must be a group the owner can write to.
CREATE POLICY "Users can select own recurring rules" ON public.recurring_rules
  FOR SELECT TO authenticated USING (user_id = auth.uid());
CREATE POLICY "Users can delete own recurring rules" ON public.recurring_rules
  FOR DELETE TO authenticated USING (user_id = auth.uid());
CREATE POLICY "Users can insert own recurring rules" ON public.recurring_rules
  FOR INSERT TO authenticated WITH CHECK (
    user_id = auth.uid()
    AND private.can_write_group((expense_payload->>'group_id')::uuid)
    AND (group_id IS NULL OR group_id = (expense_payload->>'group_id')::uuid)
  );
CREATE POLICY "Users can update own recurring rules" ON public.recurring_rules
  FOR UPDATE TO authenticated USING (user_id = auth.uid()) WITH CHECK (
    user_id = auth.uid()
    AND private.can_write_group((expense_payload->>'group_id')::uuid)
    AND (group_id IS NULL OR group_id = (expense_payload->>'group_id')::uuid)
  );

-- user_fcm_tokens. nudge_logs has no policy: only edge functions may use it.
CREATE POLICY "Users manage their own tokens" ON public.user_fcm_tokens
  FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

-- Group budgets, goals and recurring expenses
CREATE POLICY "Members can view group budgets" ON public.group_budgets
  FOR SELECT TO authenticated USING (private.is_group_member(group_id));
CREATE POLICY "Admins can manage group budgets" ON public.group_budgets
  FOR ALL TO authenticated
  USING (private.is_group_admin(group_id)) WITH CHECK (private.is_group_admin(group_id));
CREATE POLICY "Members can view group goals" ON public.group_goals
  FOR SELECT TO authenticated USING (private.is_group_member(group_id));
CREATE POLICY "Members can manage group goals" ON public.group_goals
  FOR ALL TO authenticated
  USING (private.can_write_group(group_id)) WITH CHECK (private.can_write_group(group_id));
-- The subqueries read group_goals under its own policies.
CREATE POLICY "Members can view contributions" ON public.group_goal_contributions
  FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.group_goals g WHERE g.id = goal_id));
CREATE POLICY "Members can insert contributions" ON public.group_goal_contributions
  FOR INSERT TO authenticated WITH CHECK (
    user_id = auth.uid() AND EXISTS (
      SELECT 1 FROM public.group_goals g
      WHERE g.id = goal_id AND private.can_write_group(g.group_id)
    )
  );
CREATE POLICY "Members can delete contributions" ON public.group_goal_contributions
  FOR DELETE TO authenticated USING (user_id = auth.uid());
CREATE POLICY "Members can view recurring expenses" ON public.recurring_expenses
  FOR SELECT TO authenticated USING (private.is_group_member(group_id));
CREATE POLICY "Members can manage recurring expenses" ON public.recurring_expenses
  FOR ALL TO authenticated
  USING (private.can_write_group(group_id))
  WITH CHECK (private.can_write_group(group_id) AND created_by = auth.uid());

-- Replaced by private.is_group_member.
DROP FUNCTION IF EXISTS public.is_member_of(uuid);

-- ---------------------------------------------------------------------------
-- 4. Membership integrity triggers
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.check_last_admin_leave()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  admin_count INT;
  total_count INT;
BEGIN
  IF OLD.role = 'admin' THEN
    -- Serialize concurrent removals. If the group row is gone the whole group
    -- is being deleted and the membership rows must be allowed to cascade.
    PERFORM 1 FROM public.groups WHERE id = OLD.group_id FOR UPDATE;
    IF NOT FOUND THEN
      RETURN OLD;
    END IF;

    SELECT COUNT(*) FILTER (WHERE role = 'admin'), COUNT(*)
    INTO admin_count, total_count
    FROM public.group_members WHERE group_id = OLD.group_id;

    IF admin_count <= 1 AND total_count > 1 THEN
      RAISE EXCEPTION 'Cannot remove the last admin when other members exist. Transfer ownership first.';
    END IF;
  END IF;
  RETURN OLD;
END;
$$;
CREATE OR REPLACE TRIGGER ensure_admin_before_leave
  BEFORE DELETE ON public.group_members
  FOR EACH ROW EXECUTE FUNCTION public.check_last_admin_leave();

CREATE OR REPLACE FUNCTION public.check_net_balance_before_leave()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  user_balance NUMERIC(15,2);
BEGIN
  PERFORM 1 FROM public.groups WHERE id = OLD.group_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN OLD;
  END IF;

  SELECT net_balance INTO user_balance
  FROM public.group_net_balances
  WHERE group_id = OLD.group_id AND user_id = OLD.user_id;

  IF user_balance IS NOT NULL AND abs(user_balance) > 0.01 THEN
    RAISE EXCEPTION 'Cannot remove member with unsettled balances. Please settle all debts first.';
  END IF;
  RETURN OLD;
END;
$$;
CREATE OR REPLACE TRIGGER ensure_settled_before_leave
  BEFORE DELETE ON public.group_members
  FOR EACH ROW EXECUTE FUNCTION public.check_net_balance_before_leave();

-- Only the role of a membership may change, and never the last admin's.
CREATE OR REPLACE FUNCTION public.guard_group_member_update()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
BEGIN
  IF NEW.id <> OLD.id OR NEW.group_id <> OLD.group_id OR NEW.user_id <> OLD.user_id THEN
    RAISE EXCEPTION 'A membership cannot be moved to another group or user.';
  END IF;
  IF OLD.role = 'admin' AND NEW.role <> 'admin' THEN
    PERFORM 1 FROM public.groups WHERE id = OLD.group_id FOR UPDATE;
    IF NOT EXISTS (
      SELECT 1 FROM public.group_members
      WHERE group_id = OLD.group_id AND role = 'admin' AND id <> OLD.id
    ) THEN
      RAISE EXCEPTION 'Cannot demote the last admin. Promote someone else first.';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER guard_group_member_update
  BEFORE UPDATE ON public.group_members
  FOR EACH ROW EXECUTE FUNCTION public.guard_group_member_update();

-- ---------------------------------------------------------------------------
-- 5. Balances: show co-members without opening up profiles
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.group_net_balances WITH (security_invoker = true) AS
WITH paid AS (
  SELECT e.group_id, ep.payer_user_id AS user_id, SUM(ep.amount) AS total
  FROM public.expense_payers ep JOIN public.expenses e ON e.id = ep.expense_id
  WHERE e.deleted_at IS NULL
  GROUP BY e.group_id, ep.payer_user_id
), owed AS (
  SELECT e.group_id, es.user_id, SUM(es.amount) AS total
  FROM public.expense_splits es JOIN public.expenses e ON e.id = es.expense_id
  WHERE e.deleted_at IS NULL
  GROUP BY e.group_id, es.user_id
), sent AS (
  SELECT group_id, from_user_id AS user_id, SUM(amount) AS total
  FROM public.settlements GROUP BY group_id, from_user_id
), received AS (
  SELECT group_id, to_user_id AS user_id, SUM(amount) AS total
  FROM public.settlements GROUP BY group_id, to_user_id
)
SELECT
  gm.group_id,
  gm.user_id,
  p.full_name AS user_name,
  p.upi_id AS to_user_upi,
  CAST(
    COALESCE(paid.total, 0) - COALESCE(owed.total, 0)
    + COALESCE(sent.total, 0) - COALESCE(received.total, 0)
    AS NUMERIC(15, 2)
  ) AS net_balance
FROM public.group_members gm
LEFT JOIN LATERAL private.group_member_profile(gm.group_id, gm.user_id) p ON TRUE
LEFT JOIN paid ON paid.group_id = gm.group_id AND paid.user_id = gm.user_id
LEFT JOIN owed ON owed.group_id = gm.group_id AND owed.user_id = gm.user_id
LEFT JOIN sent ON sent.group_id = gm.group_id AND sent.user_id = gm.user_id
LEFT JOIN received ON received.group_id = gm.group_id AND received.user_id = gm.user_id;

-- ---------------------------------------------------------------------------
-- 6. Expense RPCs: check the caller, not a caller-supplied id
-- ---------------------------------------------------------------------------
-- Superseded overload with no idempotency key and weaker checks.
DROP FUNCTION IF EXISTS public.create_expense_transaction_from_json(jsonb, uuid);

CREATE OR REPLACE FUNCTION public.create_expense_transaction(
  p_group_id uuid,
  p_created_by uuid,
  p_amount_total numeric,
  p_currency text,
  p_description text,
  p_category_id text,
  p_expense_date timestamptz,
  p_notes text,
  p_payers jsonb,
  p_splits jsonb,
  p_receipt_url text DEFAULT NULL,
  p_client_generated_id text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_caller uuid := auth.uid();
  v_expense_id uuid;
  v_total_paid numeric;
  v_total_split numeric;
BEGIN
  IF v_caller IS NULL OR p_created_by IS DISTINCT FROM v_caller THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;
  IF NOT private.can_write_group(p_group_id) THEN
    RAISE EXCEPTION 'User cannot add expenses to this group' USING ERRCODE = '42501';
  END IF;

  IF p_client_generated_id IS NOT NULL THEN
    SELECT id INTO v_expense_id FROM public.expenses
    WHERE client_generated_id = p_client_generated_id
      AND created_by = v_caller AND group_id = p_group_id;
    IF FOUND THEN
      RETURN v_expense_id;
    END IF;
  END IF;

  IF p_amount_total IS NULL OR p_amount_total <= 0 THEN
    RAISE EXCEPTION 'Total amount must be greater than zero';
  END IF;

  SELECT COALESCE(SUM((p->>'amount_paid')::numeric), 0) INTO v_total_paid
  FROM jsonb_array_elements(p_payers) AS p;
  IF v_total_paid <> p_amount_total THEN
    RAISE EXCEPTION 'Payer sum (%) does not match total amount (%)', v_total_paid, p_amount_total;
  END IF;

  SELECT COALESCE(SUM((s->>'computed_amount')::numeric), 0) INTO v_total_split
  FROM jsonb_array_elements(p_splits) AS s;
  IF v_total_split <> p_amount_total THEN
    RAISE EXCEPTION 'Split sum (%) does not match total amount (%)', v_total_split, p_amount_total;
  END IF;

  IF EXISTS (
    SELECT 1 FROM jsonb_array_elements(p_payers || p_splits) AS x
    WHERE NOT EXISTS (
      SELECT 1 FROM public.group_members gm
      WHERE gm.group_id = p_group_id AND gm.user_id = (x->>'user_id')::uuid
    )
  ) THEN
    RAISE EXCEPTION 'Payers and participants must belong to the group';
  END IF;

  INSERT INTO public.expenses (
    group_id, created_by, amount, currency, title, description, category_id,
    occurred_at, notes, receipt_url, client_generated_id
  ) VALUES (
    p_group_id, v_caller, p_amount_total, p_currency, p_description, p_description,
    p_category_id, p_expense_date, p_notes, p_receipt_url, p_client_generated_id
  ) RETURNING id INTO v_expense_id;

  INSERT INTO public.expense_payers (expense_id, payer_user_id, amount)
  SELECT v_expense_id, (p->>'user_id')::uuid, (p->>'amount_paid')::numeric
  FROM jsonb_array_elements(p_payers) AS p;

  INSERT INTO public.expense_splits (
    expense_id, user_id, split_type, share_type, share_value, computed_amount, amount
  )
  SELECT
    v_expense_id,
    (s->>'user_id')::uuid,
    -- split_type predates share_type. It has no 'share' value,
    -- and a resolved share is an exact amount.
    (CASE UPPER(s->>'share_type')
       WHEN 'EQUAL' THEN 'equal'
       WHEN 'PERCENT' THEN 'percent'
       ELSE 'exact'
     END)::public.split_type,
    s->>'share_type',
    (s->>'share_value')::numeric,
    (s->>'computed_amount')::numeric,
    (s->>'computed_amount')::numeric
  FROM jsonb_array_elements(p_splits) AS s;

  RETURN v_expense_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_expense_with_relations(
  p_expense_id UUID,
  p_expense_data JSONB,
  p_payers JSONB,
  p_splits JSONB
) RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_group_id uuid;
BEGIN
  SELECT group_id INTO v_group_id FROM public.expenses WHERE id = p_expense_id FOR UPDATE;
  -- Same error for "missing" and "not yours" so ids cannot be probed.
  IF v_group_id IS NULL OR NOT private.can_write_group(v_group_id) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF EXISTS (
    SELECT 1 FROM (
      SELECT (x->>'payer_user_id')::uuid AS uid FROM jsonb_array_elements(p_payers) AS x
      UNION ALL
      SELECT (x->>'user_id')::uuid FROM jsonb_array_elements(p_splits) AS x
    ) people
    WHERE NOT EXISTS (
      SELECT 1 FROM public.group_members gm
      WHERE gm.group_id = v_group_id AND gm.user_id = people.uid
    )
    -- Someone who has since left may stay on an expense they were already on.
    AND NOT EXISTS (
      SELECT 1 FROM public.expense_payers ep
      WHERE ep.expense_id = p_expense_id AND ep.payer_user_id = people.uid
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.expense_splits es
      WHERE es.expense_id = p_expense_id AND es.user_id = people.uid
    )
  ) THEN
    RAISE EXCEPTION 'Payers and participants must belong to the group';
  END IF;

  UPDATE public.expenses SET
    title = p_expense_data->>'title',
    amount = (p_expense_data->>'amount')::NUMERIC(15, 2),
    currency = p_expense_data->>'currency',
    notes = p_expense_data->>'notes',
    occurred_at = (p_expense_data->>'occurred_at')::TIMESTAMPTZ,
    category_id = p_expense_data->>'category_id',
    updated_at = NOW()
  WHERE id = p_expense_id;

  DELETE FROM public.expense_payers WHERE expense_id = p_expense_id;
  DELETE FROM public.expense_splits WHERE expense_id = p_expense_id;

  INSERT INTO public.expense_payers (expense_id, payer_user_id, amount)
  SELECT p_expense_id, (x->>'payer_user_id')::uuid, (x->>'amount')::NUMERIC(15, 2)
  FROM jsonb_array_elements(p_payers) AS x;

  INSERT INTO public.expense_splits (expense_id, user_id, amount, split_type)
  SELECT p_expense_id, (x->>'user_id')::uuid, (x->>'amount')::NUMERIC(15, 2),
         (x->>'split_type')::public.split_type
  FROM jsonb_array_elements(p_splits) AS x;
END;
$$;

-- Called only by the cron job. Re-checks membership at run time because the
-- rule's owner may have left the group since creating it.
CREATE OR REPLACE FUNCTION public.create_expense_transaction_from_json(
  payload jsonb,
  creator_id uuid,
  p_client_generated_id text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_group_id uuid := (payload->>'group_id')::uuid;
  v_expense_id uuid;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.group_members
    WHERE group_id = v_group_id AND user_id = creator_id AND role IN ('admin', 'member')
  ) THEN
    RAISE EXCEPTION 'Rule owner can no longer add expenses to this group';
  END IF;

  IF p_client_generated_id IS NOT NULL THEN
    SELECT id INTO v_expense_id FROM public.expenses
    WHERE client_generated_id = p_client_generated_id;
    IF FOUND THEN
      RETURN v_expense_id;
    END IF;
  END IF;

  INSERT INTO public.expenses (
    group_id, created_by, title, description, amount, currency, notes,
    occurred_at, receipt_url, client_generated_id
  ) VALUES (
    v_group_id, creator_id, payload->>'title', payload->>'title',
    (payload->>'amount')::numeric, payload->>'currency', payload->>'notes',
    now(), payload->>'receipt_url', p_client_generated_id
  ) RETURNING id INTO v_expense_id;
  RETURN v_expense_id;
END;
$$;

-- These keep the body they have; without a fixed search_path a caller could make
-- them use a table of their own.
ALTER FUNCTION public.process_due_recurring_rules() SET search_path = public, pg_temp;
ALTER FUNCTION public.trigger_set_audit_fields() SET search_path = public, pg_temp;
ALTER FUNCTION public.update_updated_at_column() SET search_path = public, pg_temp;

-- ---------------------------------------------------------------------------
-- 7. Invites: redeem atomically so max_uses cannot be raced past
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.redeem_group_invite(p_token_hash text, p_user_id uuid)
RETURNS TABLE (status text, group_id uuid, group_name text, role public.group_role)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_invite public.group_invites;
  v_name text;
  v_role public.group_role;
BEGIN
  SELECT * INTO v_invite FROM public.group_invites gi
  WHERE gi.token_hash = p_token_hash FOR UPDATE;
  IF NOT FOUND THEN
    RETURN QUERY SELECT 'invalid', NULL::uuid, NULL::text, NULL::public.group_role;
    RETURN;
  END IF;

  SELECT g.name INTO v_name FROM public.groups g WHERE g.id = v_invite.group_id;
  SELECT gm.role INTO v_role FROM public.group_members gm
  WHERE gm.group_id = v_invite.group_id AND gm.user_id = p_user_id;
  IF FOUND THEN
    RETURN QUERY SELECT 'already_member', v_invite.group_id, v_name, v_role;
    RETURN;
  END IF;

  IF v_invite.expires_at < now() THEN
    RETURN QUERY SELECT 'expired', NULL::uuid, NULL::text, NULL::public.group_role;
    RETURN;
  END IF;
  IF v_invite.max_uses > 0 AND v_invite.uses_count >= v_invite.max_uses THEN
    RETURN QUERY SELECT 'limit_reached', NULL::uuid, NULL::text, NULL::public.group_role;
    RETURN;
  END IF;

  INSERT INTO public.group_members (group_id, user_id, role)
  VALUES (v_invite.group_id, p_user_id, COALESCE(v_invite.role, 'member'));
  UPDATE public.group_invites gi
  SET uses_count = COALESCE(gi.uses_count, 0) + 1, updated_at = now()
  WHERE gi.id = v_invite.id;

  RETURN QUERY SELECT 'joined', v_invite.group_id, v_name, COALESCE(v_invite.role, 'member'::public.group_role);
END;
$$;

-- ---------------------------------------------------------------------------
-- 8. EXECUTE grants. Functions are executable by PUBLIC unless revoked, and
-- Supabase also grants to anon and authenticated by default.
-- ---------------------------------------------------------------------------
REVOKE ALL ON FUNCTION
  public.create_expense_transaction(uuid, uuid, numeric, text, text, text, timestamptz, text, jsonb, jsonb, text, text),
  public.update_expense_with_relations(uuid, jsonb, jsonb, jsonb),
  public.create_expense_transaction_from_json(jsonb, uuid, text),
  public.process_due_recurring_rules(),
  public.redeem_group_invite(text, uuid),
  public.handle_new_user(),
  public.handle_new_group(),
  public.trigger_set_audit_fields(),
  public.check_last_admin_leave(),
  public.check_net_balance_before_leave(),
  public.guard_group_member_update(),
  public.update_group_goal_amount()
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION
  public.create_expense_transaction(uuid, uuid, numeric, text, text, text, timestamptz, text, jsonb, jsonb, text, text),
  public.update_expense_with_relations(uuid, jsonb, jsonb, jsonb)
TO authenticated;

GRANT EXECUTE ON FUNCTION
  public.redeem_group_invite(text, uuid)
TO service_role;

-- ---------------------------------------------------------------------------
-- 9. Storage. Receipts and payment proofs are financial documents: private
-- buckets, readable by the group. Avatars stay public.
-- ---------------------------------------------------------------------------
INSERT INTO storage.buckets (id, name, public) VALUES
  ('receipts', 'receipts', false),
  ('settlement_proofs', 'settlement_proofs', false),
  ('group-avatars', 'group-avatars', true)
ON CONFLICT (id) DO UPDATE SET public = EXCLUDED.public;

DROP POLICY IF EXISTS "Users can upload own avatar" ON storage.objects;
CREATE POLICY "Users can upload own avatar" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'avatars' AND split_part(name, '/', 1) = auth.uid()::text);

DROP POLICY IF EXISTS "Users can upload group photos" ON storage.objects;
CREATE POLICY "Users can upload group photos" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'group-avatars' AND owner = auth.uid());

-- Objects are stored as <group id>/<file>, or personal/<file> for the owner.
DROP POLICY IF EXISTS "Members can read group documents" ON storage.objects;
CREATE POLICY "Members can read group documents" ON storage.objects
  FOR SELECT TO authenticated USING (
    bucket_id IN ('receipts', 'settlement_proofs') AND (
      owner = auth.uid()
      OR split_part(name, '/', 1) IN (
        SELECT gm.group_id::text FROM public.group_members gm WHERE gm.user_id = auth.uid()
      )
    )
  );
DROP POLICY IF EXISTS "Members can upload group documents" ON storage.objects;
CREATE POLICY "Members can upload group documents" ON storage.objects
  FOR INSERT TO authenticated WITH CHECK (
    bucket_id IN ('receipts', 'settlement_proofs') AND owner = auth.uid() AND (
      split_part(name, '/', 1) = 'personal'
      OR split_part(name, '/', 1) IN (
        SELECT gm.group_id::text FROM public.group_members gm
        WHERE gm.user_id = auth.uid() AND gm.role IN ('admin', 'member')
      )
    )
  );
DROP POLICY IF EXISTS "Owners can replace group documents" ON storage.objects;
CREATE POLICY "Owners can replace group documents" ON storage.objects
  FOR UPDATE TO authenticated
  USING (bucket_id IN ('receipts', 'settlement_proofs') AND owner = auth.uid())
  WITH CHECK (bucket_id IN ('receipts', 'settlement_proofs') AND owner = auth.uid());
