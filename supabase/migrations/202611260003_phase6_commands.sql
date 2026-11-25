-- Phase 6: Expense, Allowance, and Bonus RPC Functions
-- Date: 26 November 2026

BEGIN;

-- ============================================================================
-- EXPENSE MANAGEMENT RPCs
-- ============================================================================

CREATE OR REPLACE FUNCTION public.create_expense_claim_v1(
  p_company_id UUID,
  p_employee_id UUID,
  p_description TEXT DEFAULT NULL
)
RETURNS TABLE(
  claim_id UUID,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_claim_id UUID;
  v_error TEXT;
BEGIN
  -- Get authenticated actor
  SELECT id, role INTO v_actor_id, v_actor_role FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Authorization: Employee can create own, Admin/Manager can create for assigned
  IF v_actor_role = 'EMPLOYEE' THEN
    IF p_employee_id != v_actor_id THEN
      RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'FORBIDDEN'::TEXT;
      RETURN;
    END IF;
  ELSIF v_actor_role = 'MANAGER' THEN
    IF NOT EXISTS (SELECT 1 FROM public.employees WHERE company_id = p_company_id AND id = p_employee_id AND manager_id = v_actor_id) THEN
      RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'FORBIDDEN'::TEXT;
      RETURN;
    END IF;
  ELSIF v_actor_role != 'ADMIN' THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'FORBIDDEN'::TEXT;
    RETURN;
  END IF;

  -- Create expense claim
  INSERT INTO public.expense_claims (
    company_id, employee_id, status, submitted_by
  ) VALUES (
    p_company_id, p_employee_id, 'DRAFT', v_actor_id
  ) RETURNING id INTO v_claim_id;

  -- Log action
  INSERT INTO public.expense_audit (company_id, claim_id, action, actor_id, actor_role, new_status)
  VALUES (p_company_id, v_claim_id, 'CREATED', v_actor_id, v_actor_role, 'DRAFT');

  RETURN QUERY SELECT v_claim_id, 'DRAFT'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.submit_expense_claim_v1(
  p_company_id UUID,
  p_claim_id UUID
)
RETURNS TABLE(
  claim_id UUID,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_employee_id UUID;
  v_current_status TEXT;
  v_total_amount NUMERIC(20,2);
  v_item_count INTEGER;
BEGIN
  -- Get authenticated actor
  SELECT id, role INTO v_actor_id, v_actor_role FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Get claim and validate
  SELECT employee_id, status INTO v_employee_id, v_current_status
  FROM public.expense_claims
  WHERE company_id = p_company_id AND id = p_claim_id;

  IF v_employee_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'NOT_FOUND'::TEXT;
    RETURN;
  END IF;

  -- Authorization
  IF v_actor_role = 'EMPLOYEE' AND v_employee_id != v_actor_id THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'FORBIDDEN'::TEXT;
    RETURN;
  END IF;

  -- Validate status is DRAFT
  IF v_current_status != 'DRAFT' THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'INVALID_STATUS'::TEXT;
    RETURN;
  END IF;

  -- Validate has items
  SELECT COUNT(*), COALESCE(SUM(amount), 0) INTO v_item_count, v_total_amount
  FROM public.expense_claim_items
  WHERE claim_id = p_claim_id;

  IF v_item_count = 0 THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'NO_ITEMS'::TEXT;
    RETURN;
  END IF;

  -- Update claim
  UPDATE public.expense_claims
  SET
    status = 'SUBMITTED',
    submission_date = now(),
    submitted_by = v_actor_id,
    submitted_at = now(),
    total_amount = v_total_amount
  WHERE company_id = p_company_id AND id = p_claim_id;

  -- Log action
  INSERT INTO public.expense_audit (company_id, claim_id, action, actor_id, actor_role, old_status, new_status)
  VALUES (p_company_id, p_claim_id, 'SUBMITTED', v_actor_id, v_actor_role, 'DRAFT', 'SUBMITTED');

  RETURN QUERY SELECT p_claim_id, 'SUBMITTED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.approve_expense_claim_v1(
  p_company_id UUID,
  p_claim_id UUID,
  p_notes TEXT DEFAULT NULL
)
RETURNS TABLE(
  claim_id UUID,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_employee_id UUID;
  v_current_status TEXT;
BEGIN
  -- Get authenticated actor
  SELECT id, role INTO v_actor_id, v_actor_role FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Authorization: Admin or Manager only
  IF v_actor_role NOT IN ('ADMIN', 'MANAGER') THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'FORBIDDEN'::TEXT;
    RETURN;
  END IF;

  -- Get claim
  SELECT employee_id, status INTO v_employee_id, v_current_status
  FROM public.expense_claims
  WHERE company_id = p_company_id AND id = p_claim_id;

  IF v_employee_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'NOT_FOUND'::TEXT;
    RETURN;
  END IF;

  -- Manager can only approve own employees
  IF v_actor_role = 'MANAGER' THEN
    IF NOT EXISTS (SELECT 1 FROM public.employees WHERE company_id = p_company_id AND id = v_employee_id AND manager_id = v_actor_id) THEN
      RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'FORBIDDEN'::TEXT;
      RETURN;
    END IF;
  END IF;

  -- Validate status
  IF v_current_status NOT IN ('SUBMITTED', 'PENDING_REVIEW') THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'INVALID_STATUS'::TEXT;
    RETURN;
  END IF;

  -- Update claim
  UPDATE public.expense_claims
  SET
    status = 'APPROVED',
    reviewed_by = v_actor_id,
    reviewed_at = now(),
    review_notes = p_notes
  WHERE company_id = p_company_id AND id = p_claim_id;

  -- Log action
  INSERT INTO public.expense_audit (company_id, claim_id, action, actor_id, actor_role, old_status, new_status, change_details)
  VALUES (p_company_id, p_claim_id, 'APPROVED', v_actor_id, v_actor_role, v_current_status, 'APPROVED', 
    JSONB_BUILD_OBJECT('notes', p_notes));

  RETURN QUERY SELECT p_claim_id, 'APPROVED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.reject_expense_claim_v1(
  p_company_id UUID,
  p_claim_id UUID,
  p_reason TEXT
)
RETURNS TABLE(
  claim_id UUID,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_current_status TEXT;
BEGIN
  -- Get authenticated actor
  SELECT id, role INTO v_actor_id, v_actor_role FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Authorization: Admin only
  IF v_actor_role != 'ADMIN' THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'FORBIDDEN'::TEXT;
    RETURN;
  END IF;

  -- Get current status
  SELECT status INTO v_current_status FROM public.expense_claims
  WHERE company_id = p_company_id AND id = p_claim_id;

  IF v_current_status IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'NOT_FOUND'::TEXT;
    RETURN;
  END IF;

  -- Update claim
  UPDATE public.expense_claims
  SET
    status = 'REJECTED',
    reviewed_by = v_actor_id,
    reviewed_at = now(),
    review_notes = p_reason
  WHERE company_id = p_company_id AND id = p_claim_id;

  -- Log action
  INSERT INTO public.expense_audit (company_id, claim_id, action, actor_id, actor_role, old_status, new_status)
  VALUES (p_company_id, p_claim_id, 'REJECTED', v_actor_id, v_actor_role, v_current_status, 'REJECTED');

  RETURN QUERY SELECT p_claim_id, 'REJECTED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- ALLOWANCE MANAGEMENT RPCs
-- ============================================================================

CREATE OR REPLACE FUNCTION public.assign_employee_allowance_v1(
  p_company_id UUID,
  p_employee_id UUID,
  p_policy_id UUID,
  p_monthly_amount NUMERIC(20,2),
  p_effective_from DATE
)
RETURNS TABLE(
  allowance_id UUID,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_allowance_id UUID;
BEGIN
  -- Get authenticated actor
  SELECT id, role INTO v_actor_id, v_actor_role FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Authorization: Admin only
  IF v_actor_role != 'ADMIN' THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'FORBIDDEN'::TEXT;
    RETURN;
  END IF;

  -- Validate employee exists
  IF NOT EXISTS (SELECT 1 FROM public.employees WHERE company_id = p_company_id AND id = p_employee_id) THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'EMPLOYEE_NOT_FOUND'::TEXT;
    RETURN;
  END IF;

  -- Validate policy exists
  IF NOT EXISTS (SELECT 1 FROM public.allowance_policies WHERE company_id = p_company_id AND id = p_policy_id AND is_active) THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'POLICY_NOT_FOUND'::TEXT;
    RETURN;
  END IF;

  -- Create allowance
  INSERT INTO public.employee_allowances (
    company_id, employee_id, policy_id, monthly_amount, effective_from, approved_by
  ) VALUES (
    p_company_id, p_employee_id, p_policy_id, p_monthly_amount, p_effective_from, v_actor_id
  ) RETURNING id INTO v_allowance_id;

  RETURN QUERY SELECT v_allowance_id, 'ACTIVE'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- BONUS MANAGEMENT RPCs
-- ============================================================================

CREATE OR REPLACE FUNCTION public.create_bonus_v1(
  p_company_id UUID,
  p_employee_id UUID,
  p_bonus_type TEXT,
  p_amount NUMERIC(20,2),
  p_description TEXT DEFAULT NULL
)
RETURNS TABLE(
  bonus_id UUID,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_bonus_id UUID;
BEGIN
  -- Get authenticated actor
  SELECT id, role INTO v_actor_id, v_actor_role FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Authorization: Admin or Manager
  IF v_actor_role NOT IN ('ADMIN', 'MANAGER') THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'FORBIDDEN'::TEXT;
    RETURN;
  END IF;

  -- Manager can only create for assigned employees
  IF v_actor_role = 'MANAGER' THEN
    IF NOT EXISTS (SELECT 1 FROM public.employees WHERE company_id = p_company_id AND id = p_employee_id AND manager_id = v_actor_id) THEN
      RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'FORBIDDEN'::TEXT;
      RETURN;
    END IF;
  END IF;

  -- Validate employee exists
  IF NOT EXISTS (SELECT 1 FROM public.employees WHERE company_id = p_company_id AND id = p_employee_id) THEN
    RETURN QUERY SELECT NULL::UUID, NULL::TEXT, 'EMPLOYEE_NOT_FOUND'::TEXT;
    RETURN;
  END IF;

  -- Create bonus
  INSERT INTO public.bonuses (
    company_id, employee_id, bonus_type, amount, description, created_by
  ) VALUES (
    p_company_id, p_employee_id, p_bonus_type, p_amount, p_description, v_actor_id
  ) RETURNING id INTO v_bonus_id;

  RETURN QUERY SELECT v_bonus_id, 'PENDING'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

COMMIT;
