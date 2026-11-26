-- Phase 6: Payroll Integration for Allowances, Bonuses, and Deductions
-- Date: 26 November 2026
-- Adds: Functions to calculate and record payroll adjustments for new components

BEGIN;

-- ============================================================================
-- PAYROLL ADJUSTMENT RECORDING RPCs
-- ============================================================================

CREATE OR REPLACE FUNCTION public.record_allowance_in_payroll_v1(
  p_company_id UUID,
  p_employee_id UUID,
  p_period_id UUID,
  p_allowance_id UUID
)
RETURNS TABLE(
  adjustment_id UUID,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_adjustment_id UUID;
  v_monthly_amount NUMERIC(20,2);
  v_period_status TEXT;
  v_adjustment_exists BOOLEAN;
  v_source_key TEXT;
BEGIN
  -- Get authenticated actor
  SELECT id, role INTO v_actor_id, v_actor_role FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Authorization: Admin only
  IF v_actor_role != 'ADMIN' THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'FORBIDDEN'::TEXT;
    RETURN;
  END IF;

  -- Validate allowance
  SELECT monthly_amount INTO v_monthly_amount
  FROM public.employee_allowances
  WHERE id = p_allowance_id AND company_id = p_company_id;

  IF v_monthly_amount IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'ALLOWANCE_NOT_FOUND'::TEXT;
    RETURN;
  END IF;

  -- Validate period not finalized
  SELECT status INTO v_period_status
  FROM public.payroll_periods
  WHERE id = p_period_id AND company_id = p_company_id;

  IF v_period_status = 'FINALIZED' THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_FINALIZED'::TEXT;
    RETURN;
  END IF;

  -- Generate idempotent source key
  v_source_key := 'ALLOWANCE_' || p_allowance_id::TEXT || '_PERIOD_' || p_period_id::TEXT;

  -- Check for existing adjustment (idempotency)
  SELECT id INTO v_adjustment_id
  FROM public.payroll_adjustments
  WHERE
    company_id = p_company_id
    AND period_id = p_period_id
    AND employee_id = p_employee_id
    AND source_reference = v_source_key
    AND kind = 'ALLOWANCE'
  LIMIT 1;

  IF v_adjustment_id IS NOT NULL THEN
    RETURN QUERY SELECT v_adjustment_id, 'IDEMPOTENT'::TEXT, NULL::TEXT;
    RETURN;
  END IF;

  -- Create adjustment
  INSERT INTO public.payroll_adjustments (
    company_id,
    period_id,
    employee_id,
    kind,
    category,
    quantity,
    unit_rate,
    reason,
    source_reference,
    created_by
  ) VALUES (
    p_company_id,
    p_period_id,
    p_employee_id,
    'ALLOWANCE',
    'ALLOWANCE_MONTHLY',
    1,
    v_monthly_amount,
    'Allowance: Monthly',
    v_source_key,
    v_actor_id
  ) RETURNING id INTO v_adjustment_id;

  RETURN QUERY SELECT v_adjustment_id, 'CREATED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.record_bonus_in_payroll_v1(
  p_company_id UUID,
  p_bonus_id UUID,
  p_period_id UUID
)
RETURNS TABLE(
  adjustment_id UUID,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_adjustment_id UUID;
  v_employee_id UUID;
  v_amount NUMERIC(20,2);
  v_period_status TEXT;
  v_source_key TEXT;
BEGIN
  -- Get authenticated actor
  SELECT id, role INTO v_actor_id, v_actor_role FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Authorization: Admin only
  IF v_actor_role != 'ADMIN' THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'FORBIDDEN'::TEXT;
    RETURN;
  END IF;

  -- Validate bonus and get details
  SELECT employee_id, amount INTO v_employee_id, v_amount
  FROM public.bonuses
  WHERE id = p_bonus_id AND company_id = p_company_id;

  IF v_employee_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'BONUS_NOT_FOUND'::TEXT;
    RETURN;
  END IF;

  -- Validate period not finalized
  SELECT status INTO v_period_status
  FROM public.payroll_periods
  WHERE id = p_period_id AND company_id = p_company_id;

  IF v_period_status = 'FINALIZED' THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_FINALIZED'::TEXT;
    RETURN;
  END IF;

  -- Generate idempotent source key
  v_source_key := 'BONUS_' || p_bonus_id::TEXT;

  -- Check for existing adjustment (idempotency)
  SELECT id INTO v_adjustment_id
  FROM public.payroll_adjustments
  WHERE
    company_id = p_company_id
    AND period_id = p_period_id
    AND employee_id = v_employee_id
    AND source_reference = v_source_key
    AND kind = 'BONUS'
  LIMIT 1;

  IF v_adjustment_id IS NOT NULL THEN
    RETURN QUERY SELECT v_adjustment_id, 'IDEMPOTENT'::TEXT, NULL::TEXT;
    RETURN;
  END IF;

  -- Create adjustment
  INSERT INTO public.payroll_adjustments (
    company_id,
    period_id,
    employee_id,
    kind,
    category,
    quantity,
    unit_rate,
    reason,
    source_reference,
    created_by
  ) VALUES (
    p_company_id,
    p_period_id,
    v_employee_id,
    'BONUS',
    'BONUS_' || p_bonus_id::TEXT,
    1,
    v_amount,
    'Bonus payment',
    v_source_key,
    v_actor_id
  ) RETURNING id INTO v_adjustment_id;

  RETURN QUERY SELECT v_adjustment_id, 'CREATED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.record_deduction_in_payroll_v1(
  p_company_id UUID,
  p_employee_id UUID,
  p_period_id UUID,
  p_deduction_id UUID
)
RETURNS TABLE(
  adjustment_id UUID,
  status TEXT,
  error TEXT
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_adjustment_id UUID;
  v_amount NUMERIC(20,2);
  v_period_status TEXT;
  v_source_key TEXT;
BEGIN
  -- Get authenticated actor
  SELECT id, role INTO v_actor_id, v_actor_role FROM public.auth_cache_v1() LIMIT 1;
  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'NOT_AUTHENTICATED'::TEXT;
    RETURN;
  END IF;

  -- Authorization: Admin only
  IF v_actor_role != 'ADMIN' THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'FORBIDDEN'::TEXT;
    RETURN;
  END IF;

  -- Validate deduction
  SELECT amount INTO v_amount
  FROM public.authorized_deductions
  WHERE id = p_deduction_id AND company_id = p_company_id AND employee_id = p_employee_id;

  IF v_amount IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'DEDUCTION_NOT_FOUND'::TEXT;
    RETURN;
  END IF;

  -- Validate period not finalized
  SELECT status INTO v_period_status
  FROM public.payroll_periods
  WHERE id = p_period_id AND company_id = p_company_id;

  IF v_period_status = 'FINALIZED' THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_FINALIZED'::TEXT;
    RETURN;
  END IF;

  -- Generate idempotent source key
  v_source_key := 'DEDUCTION_' || p_deduction_id::TEXT || '_PERIOD_' || p_period_id::TEXT;

  -- Check for existing adjustment (idempotency)
  SELECT id INTO v_adjustment_id
  FROM public.payroll_adjustments
  WHERE
    company_id = p_company_id
    AND period_id = p_period_id
    AND employee_id = p_employee_id
    AND source_reference = v_source_key
    AND kind = 'DEDUCTION'
  LIMIT 1;

  IF v_adjustment_id IS NOT NULL THEN
    RETURN QUERY SELECT v_adjustment_id, 'IDEMPOTENT'::TEXT, NULL::TEXT;
    RETURN;
  END IF;

  -- Create adjustment (note: negative amount for deduction)
  INSERT INTO public.payroll_adjustments (
    company_id,
    period_id,
    employee_id,
    kind,
    category,
    quantity,
    unit_rate,
    reason,
    source_reference,
    created_by
  ) VALUES (
    p_company_id,
    p_period_id,
    p_employee_id,
    'DEDUCTION',
    'AUTHORIZED_DEDUCTION',
    1,
    -v_amount,  -- Negative for deduction
    'Authorized deduction',
    v_source_key,
    v_actor_id
  ) RETURNING id INTO v_adjustment_id;

  RETURN QUERY SELECT v_adjustment_id, 'CREATED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

COMMIT;
