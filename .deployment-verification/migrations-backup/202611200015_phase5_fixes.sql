-- Phase 5: Blocker Fixes & Architectural Corrections
-- Adds: loan_manager_reviews table, payroll deduction RPC, RLS policies for managers
-- Date: 21 November 2026

BEGIN;

-- Table: Loan manager review records (audit trail for recommendations)
CREATE TABLE public.loan_manager_reviews (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id UUID NOT NULL,
  loan_id UUID NOT NULL,
  manager_id UUID NOT NULL,
  employee_id UUID NOT NULL,
  
  recommendation TEXT NOT NULL CHECK (LENGTH(BTRIM(recommendation)) BETWEEN 5 AND 500),
  status TEXT NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'APPROVED', 'REJECTED')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  
  UNIQUE (company_id, id),
  UNIQUE (loan_id, manager_id),
  FOREIGN KEY (company_id, loan_id) REFERENCES public.loan_applications(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, employee_id) REFERENCES public.employees(company_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (company_id, manager_id) REFERENCES public.company_memberships(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX loan_manager_reviews_scope ON public.loan_manager_reviews(company_id, loan_id, manager_id);

ALTER TABLE public.loan_manager_reviews ENABLE ROW LEVEL SECURITY;

CREATE POLICY loan_mgr_reviews_manager_select ON public.loan_manager_reviews
  FOR SELECT
  USING (
    manager_id IN (
      SELECT cm.id 
      FROM public.company_memberships cm
      WHERE cm.user_id = auth.uid()
        AND cm.status = 'active'
    )
  );

CREATE POLICY loan_mgr_reviews_manager_insert ON public.loan_manager_reviews
  FOR INSERT
  WITH CHECK (
    manager_id IN (
      SELECT cm.id 
      FROM public.company_memberships cm
      WHERE cm.user_id = auth.uid()
        AND cm.status = 'active'
        AND cm.role = 'manager'
    )
  );

CREATE POLICY loan_mgr_reviews_admin_select ON public.loan_manager_reviews
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.company_memberships cm
      WHERE cm.company_id = loan_manager_reviews.company_id
        AND cm.user_id = auth.uid()
        AND cm.role = 'admin'
        AND cm.status = 'active'
    )
  );

-- One atomic ledger/deduction pair per instrument and payroll period.
-- Company locking follows the existing payroll commands, including finalization.
CREATE OR REPLACE FUNCTION public.record_advance_repayment_in_payroll(
  p_company_id UUID, p_advance_id UUID, p_payroll_period_id UUID,
  p_amount NUMERIC(20, 4), p_source_key TEXT DEFAULT NULL
) RETURNS TABLE (repayment_id UUID, adjustment_id UUID, status TEXT, error_message TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_admin_id UUID;
  v_source public.advance_requests;
  v_period public.payroll_periods;
  v_existing public.advance_repayments;
  v_adjustment_id UUID;
  v_repayment_id UUID;
  v_outstanding NUMERIC;
  v_source_key TEXT;
  v_timezone TEXT;
BEGIN
  -- Serialize with all established payroll/admin mutations before reading state.
  SELECT timezone INTO v_timezone FROM public.companies
    WHERE id = p_company_id FOR UPDATE;
  SELECT cm.id INTO v_admin_id FROM public.company_memberships cm
    WHERE cm.company_id = p_company_id AND cm.user_id = auth.uid()
      AND cm.status = 'active' AND cm.role = 'admin';
  IF v_admin_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'ACTOR_NOT_AUTHORIZED_ADMIN'::TEXT;
    RETURN;
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_amount >= 1000000000
      OR p_amount::TEXT IN ('NaN', 'Infinity', '-Infinity')
      OR p_amount <> round(p_amount, 4) THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'INVALID_REPAYMENT_AMOUNT'::TEXT;
    RETURN;
  END IF;
  v_source_key := COALESCE(p_source_key, md5(p_advance_id::TEXT || p_payroll_period_id::TEXT));
  IF length(btrim(v_source_key)) NOT BETWEEN 1 AND 160 THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'INVALID_SOURCE_KEY'::TEXT;
    RETURN;
  END IF;
  SELECT * INTO v_source FROM public.advance_requests
    WHERE company_id = p_company_id AND id = p_advance_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'ADVANCE_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  IF v_source.status <> 'DISBURSED' OR v_source.disbursed_at IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'ADVANCE_NOT_DISBURSED'::TEXT;
    RETURN;
  END IF;
  SELECT * INTO v_period FROM public.payroll_periods
    WHERE company_id = p_company_id AND id = p_payroll_period_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  IF v_period.status = 'finalized' THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_FINALIZED'::TEXT;
    RETURN;
  END IF;
  IF v_period.end_date < (v_source.disbursed_at AT TIME ZONE v_timezone)::DATE THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'REPAYMENT_DATE_BEFORE_DISBURSEMENT'::TEXT;
    RETURN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.payroll_period_employees
      WHERE company_id = p_company_id AND period_id = p_payroll_period_id AND employee_id = v_source.employee_id) THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'EMPLOYEE_NOT_IN_PAYROLL_PERIOD'::TEXT;
    RETURN;
  END IF;
  -- Check retries before the balance: a fully repaid installment is still retryable.
  SELECT * INTO v_existing FROM public.advance_repayments
    WHERE company_id = p_company_id AND advance_id = p_advance_id
      AND (payroll_period_id = p_payroll_period_id OR source_key = v_source_key)
    ORDER BY created_at, id LIMIT 1;
  IF FOUND THEN
    IF v_existing.payroll_period_id IS DISTINCT FROM p_payroll_period_id
        OR v_existing.amount IS DISTINCT FROM p_amount
        OR v_existing.source_key IS DISTINCT FROM v_source_key THEN
      RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'IDEMPOTENCY_CONFLICT'::TEXT;
    ELSE
      RETURN QUERY SELECT v_existing.id, v_existing.payroll_adjustment_id, 'IDEMPOTENT'::TEXT, NULL::TEXT;
    END IF;
    RETURN;
  END IF;
  SELECT public.calculate_advance_outstanding_balance(p_company_id, p_advance_id) INTO v_outstanding;
  IF COALESCE(v_outstanding, 0) < p_amount THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT,
      format('INSUFFICIENT_OUTSTANDING_BALANCE:%s<%s', COALESCE(v_outstanding, 0), p_amount)::TEXT;
    RETURN;
  END IF;
  INSERT INTO public.payroll_adjustments (
    company_id, employee_id, period_id, kind, category, quantity, unit_rate,
    reason, source_advance_id, created_by
  ) VALUES (
    p_company_id, v_source.employee_id, p_payroll_period_id, 'deduction', 'advance_recovery', 1, p_amount,
    format('Advance repayment for %s', p_advance_id), p_advance_id, v_admin_id
  ) RETURNING id INTO v_adjustment_id;
  INSERT INTO public.advance_repayments (
    company_id, employee_id, advance_id, kind, amount, repayment_date,
    payroll_adjustment_id, payroll_period_id, source_key, reason, actor_id
  ) VALUES (
    p_company_id, v_source.employee_id, p_advance_id, 'installment', p_amount, v_period.end_date,
    v_adjustment_id, p_payroll_period_id, v_source_key, 'Payroll deduction', v_admin_id
  ) RETURNING id INTO v_repayment_id;
  -- Calculated/reviewed payroll must be recalculated after its inputs change.
  UPDATE public.payroll_periods SET status = 'draft', row_version = row_version + 1, reviewed_by = NULL
    WHERE id = p_payroll_period_id;
  RETURN QUERY SELECT v_repayment_id, v_adjustment_id, 'CREATED'::TEXT, NULL::TEXT;
END;
$$;

-- One atomic ledger/deduction pair per instrument and payroll period.
-- Company locking follows the existing payroll commands, including finalization.
CREATE OR REPLACE FUNCTION public.record_loan_repayment_in_payroll(
  p_company_id UUID, p_loan_id UUID, p_payroll_period_id UUID,
  p_amount NUMERIC(20, 4), p_source_key TEXT DEFAULT NULL
) RETURNS TABLE (repayment_id UUID, adjustment_id UUID, status TEXT, error_message TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_admin_id UUID;
  v_source public.loan_applications;
  v_period public.payroll_periods;
  v_existing public.loan_repayments;
  v_adjustment_id UUID;
  v_repayment_id UUID;
  v_outstanding NUMERIC;
  v_source_key TEXT;
  v_timezone TEXT;
BEGIN
  -- Serialize with all established payroll/admin mutations before reading state.
  SELECT timezone INTO v_timezone FROM public.companies
    WHERE id = p_company_id FOR UPDATE;
  SELECT cm.id INTO v_admin_id FROM public.company_memberships cm
    WHERE cm.company_id = p_company_id AND cm.user_id = auth.uid()
      AND cm.status = 'active' AND cm.role = 'admin';
  IF v_admin_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'ACTOR_NOT_AUTHORIZED_ADMIN'::TEXT;
    RETURN;
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_amount >= 1000000000
      OR p_amount::TEXT IN ('NaN', 'Infinity', '-Infinity')
      OR p_amount <> round(p_amount, 4) THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'INVALID_REPAYMENT_AMOUNT'::TEXT;
    RETURN;
  END IF;
  v_source_key := COALESCE(p_source_key, md5(p_loan_id::TEXT || p_payroll_period_id::TEXT));
  IF length(btrim(v_source_key)) NOT BETWEEN 1 AND 160 THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'INVALID_SOURCE_KEY'::TEXT;
    RETURN;
  END IF;
  SELECT * INTO v_source FROM public.loan_applications
    WHERE company_id = p_company_id AND id = p_loan_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'LOAN_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  IF v_source.status <> 'ACTIVE' OR v_source.disbursed_at IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'LOAN_NOT_ACTIVE'::TEXT;
    RETURN;
  END IF;
  SELECT * INTO v_period FROM public.payroll_periods
    WHERE company_id = p_company_id AND id = p_payroll_period_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  IF v_period.status = 'finalized' THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_FINALIZED'::TEXT;
    RETURN;
  END IF;
  IF v_period.end_date < (v_source.disbursed_at AT TIME ZONE v_timezone)::DATE THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'REPAYMENT_DATE_BEFORE_DISBURSEMENT'::TEXT;
    RETURN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.payroll_period_employees
      WHERE company_id = p_company_id AND period_id = p_payroll_period_id AND employee_id = v_source.employee_id) THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'EMPLOYEE_NOT_IN_PAYROLL_PERIOD'::TEXT;
    RETURN;
  END IF;
  -- Check retries before the balance: a fully repaid installment is still retryable.
  SELECT * INTO v_existing FROM public.loan_repayments
    WHERE company_id = p_company_id AND loan_id = p_loan_id
      AND (payroll_period_id = p_payroll_period_id OR source_key = v_source_key)
    ORDER BY created_at, id LIMIT 1;
  IF FOUND THEN
    IF v_existing.payroll_period_id IS DISTINCT FROM p_payroll_period_id
        OR v_existing.amount IS DISTINCT FROM p_amount
        OR v_existing.source_key IS DISTINCT FROM v_source_key THEN
      RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'IDEMPOTENCY_CONFLICT'::TEXT;
    ELSE
      RETURN QUERY SELECT v_existing.id, v_existing.payroll_adjustment_id, 'IDEMPOTENT'::TEXT, NULL::TEXT;
    END IF;
    RETURN;
  END IF;
  SELECT public.calculate_loan_outstanding_balance(p_company_id, p_loan_id) INTO v_outstanding;
  IF COALESCE(v_outstanding, 0) < p_amount THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT,
      format('INSUFFICIENT_OUTSTANDING_BALANCE:%s<%s', COALESCE(v_outstanding, 0), p_amount)::TEXT;
    RETURN;
  END IF;
  INSERT INTO public.payroll_adjustments (
    company_id, employee_id, period_id, kind, category, quantity, unit_rate,
    reason, source_loan_id, created_by
  ) VALUES (
    p_company_id, v_source.employee_id, p_payroll_period_id, 'deduction', 'loan_repayment', 1, p_amount,
    format('Loan repayment for %s', p_loan_id), p_loan_id, v_admin_id
  ) RETURNING id INTO v_adjustment_id;
  INSERT INTO public.loan_repayments (
    company_id, employee_id, loan_id, kind, amount, repayment_date,
    payroll_adjustment_id, payroll_period_id, source_key, reason, actor_id
  ) VALUES (
    p_company_id, v_source.employee_id, p_loan_id, 'installment', p_amount, v_period.end_date,
    v_adjustment_id, p_payroll_period_id, v_source_key, 'Payroll deduction', v_admin_id
  ) RETURNING id INTO v_repayment_id;
  -- Calculated/reviewed payroll must be recalculated after its inputs change.
  UPDATE public.payroll_periods SET status = 'draft', row_version = row_version + 1, reviewed_by = NULL
    WHERE id = p_payroll_period_id;
  RETURN QUERY SELECT v_repayment_id, v_adjustment_id, 'CREATED'::TEXT, NULL::TEXT;
END;
$$;
-- Phase 1 revokes default function execution. Explicitly expose these commands
-- to signed-in users; each function still checks the active company admin.
REVOKE ALL ON FUNCTION public.record_advance_repayment_in_payroll(UUID, UUID, UUID, NUMERIC, TEXT),
  public.record_loan_repayment_in_payroll(UUID, UUID, UUID, NUMERIC, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_advance_repayment_in_payroll(UUID, UUID, UUID, NUMERIC, TEXT),
  public.record_loan_repayment_in_payroll(UUID, UUID, UUID, NUMERIC, TEXT) TO authenticated;

-- Financial writes must go through the validated commands even on hosted
-- projects whose platform defaults grant table privileges to authenticated.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.advance_repayments, public.loan_repayments
  FROM PUBLIC, anon, authenticated;

COMMIT;
