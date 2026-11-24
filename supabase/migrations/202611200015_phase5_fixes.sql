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

-- RPC: Record advance repayment deduction (atomic payroll linkage)
-- Creates advance_repayments + payroll_adjustments pair atomically
-- Idempotent via UNIQUE(advance_id, payroll_period_id)
CREATE OR REPLACE FUNCTION public.record_advance_repayment_in_payroll(
  p_company_id UUID,
  p_advance_id UUID,
  p_payroll_period_id UUID,
  p_amount NUMERIC(20, 4),
  p_source_key TEXT DEFAULT NULL
) RETURNS TABLE (
  repayment_id UUID,
  adjustment_id UUID,
  status TEXT,
  error_message TEXT
) AS $$
DECLARE
  v_admin_id UUID;
  v_advance RECORD;
  v_period RECORD;
  v_outstanding NUMERIC(20, 4);
  v_repayment_id UUID;
  v_adjustment_id UUID;
  v_source_key TEXT;
  v_idempotency_key TEXT;
BEGIN
  -- Verify actor is admin AND is the authenticated user (security definer requires auth binding)
  SELECT cm.id INTO v_admin_id
  FROM public.company_memberships cm
  WHERE cm.company_id = p_company_id
    AND cm.user_id = auth.uid()
    AND cm.status = 'active'
    AND cm.role = 'admin'
  LIMIT 1;
  
  IF v_admin_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'ACTOR_NOT_AUTHORIZED_ADMIN'::TEXT;
    RETURN;
  END IF;
  
  -- Get advance
  SELECT * INTO v_advance
  FROM public.advance_requests
  WHERE company_id = p_company_id AND id = p_advance_id;
  
  IF v_advance IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'ADVANCE_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  
  IF v_advance.status NOT IN ('DISBURSED') THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'ADVANCE_NOT_DISBURSED'::TEXT;
    RETURN;
  END IF;
  
  -- Get payroll period
  SELECT * INTO v_period
  FROM public.payroll_periods
  WHERE company_id = p_company_id AND id = p_payroll_period_id;
  
  IF v_period IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  
  -- Verify period is not finalized (critical safety check)
  IF v_period.status = 'finalized' THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_FINALIZED'::TEXT;
    RETURN;
  END IF;
  
  -- Validate repayment date: cannot predate disbursement and must be within payroll period
  IF v_period.end_date < v_advance.disbursed_at::DATE THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'REPAYMENT_DATE_BEFORE_DISBURSEMENT'::TEXT;
    RETURN;
  END IF;
  
  -- Calculate outstanding balance (sum of unpaid repayments)
  SELECT public.calculate_advance_outstanding_balance(p_company_id, p_advance_id) INTO v_outstanding;
  v_outstanding := COALESCE(v_outstanding, 0);
  
  IF v_outstanding < p_amount THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, FORMAT('INSUFFICIENT_OUTSTANDING_BALANCE:%s<%s', v_outstanding, p_amount)::TEXT;
    RETURN;
  END IF;
  
  -- Use provided source key or generate idempotent key (without admin_id to prevent duplicates)
  v_source_key := COALESCE(p_source_key, MD5(p_advance_id::TEXT || p_payroll_period_id::TEXT)::TEXT);
  v_idempotency_key := v_source_key;
  
  -- Lock the period row for atomic check-and-insert
  -- This prevents race condition where period could finalize between check and insert
  SELECT * INTO v_period
  FROM public.payroll_periods
  WHERE company_id = p_company_id AND id = p_payroll_period_id
  FOR UPDATE;
  
  -- Recheck finalization status after lock (may have changed)
  IF v_period.status = 'finalized' THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_FINALIZED'::TEXT;
    RETURN;
  END IF;
  
  -- Check for duplicate deduction (idempotency) using the UNIQUE constraint on source_advance_id
  SELECT id INTO v_adjustment_id
  FROM public.payroll_adjustments
  WHERE company_id = p_company_id
    AND period_id = p_payroll_period_id
    AND employee_id = v_advance.employee_id
    AND source_advance_id = p_advance_id
  FOR UPDATE;
  
  IF v_adjustment_id IS NOT NULL THEN
    -- Deduction already recorded; return idempotent response
    SELECT id INTO v_repayment_id
    FROM public.advance_repayments
    WHERE company_id = p_company_id
      AND advance_id = p_advance_id
      AND payroll_adjustment_id = v_adjustment_id;
    
    RETURN QUERY SELECT v_repayment_id, v_adjustment_id, 'IDEMPOTENT'::TEXT, NULL::TEXT;
    RETURN;
  END IF;
  
  -- Create payroll_adjustments entry (deduction-type)
  -- Use quantity=1, unit_rate=p_amount to represent the deduction amount
  -- The UNIQUE constraint on (company_id, period_id, employee_id, source_advance_id) 
  -- prevents duplicate deductions across concurrent requests
  INSERT INTO public.payroll_adjustments (
    company_id, employee_id, period_id, kind, category, quantity, unit_rate,
    reason, source_advance_id, created_by, created_at
  ) VALUES (
    p_company_id, v_advance.employee_id, p_payroll_period_id, 'deduction', 'advance_recovery', 1, p_amount,
    FORMAT('Advance repayment for %s', p_advance_id), p_advance_id, v_admin_id, NOW()
  ) RETURNING id INTO v_adjustment_id;
  
  -- Create advance_repayments ledger entry (links to payroll)
  INSERT INTO public.advance_repayments (
    company_id, employee_id, advance_id, kind, amount, repayment_date,
    payroll_adjustment_id, payroll_period_id, source_key, reason, actor_id
  ) VALUES (
    p_company_id, v_advance.employee_id, p_advance_id, 'installment', p_amount, v_period.end_date,
    v_adjustment_id, p_payroll_period_id, v_idempotency_key, 'Payroll deduction', v_admin_id
  ) RETURNING id INTO v_repayment_id;
  
  RETURN QUERY SELECT v_repayment_id, v_adjustment_id, 'CREATED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

-- RPC: Record loan repayment deduction (atomic payroll linkage)
-- Creates loan_repayments + payroll_adjustments pair atomically
-- Idempotent via UNIQUE(loan_id, payroll_period_id)
CREATE OR REPLACE FUNCTION public.record_loan_repayment_in_payroll(
  p_company_id UUID,
  p_loan_id UUID,
  p_payroll_period_id UUID,
  p_amount NUMERIC(20, 4),
  p_source_key TEXT DEFAULT NULL
) RETURNS TABLE (
  repayment_id UUID,
  adjustment_id UUID,
  status TEXT,
  error_message TEXT
) AS $$
DECLARE
  v_admin_id UUID;
  v_loan RECORD;
  v_period RECORD;
  v_outstanding NUMERIC(20, 4);
  v_adjustment_id UUID;
  v_repayment_id UUID;
  v_source_key TEXT;
BEGIN
  -- Verify actor is admin AND is the authenticated user (security definer requires auth binding)
  SELECT cm.id INTO v_admin_id
  FROM public.company_memberships cm
  WHERE cm.company_id = p_company_id
    AND cm.user_id = auth.uid()
    AND cm.status = 'active'
    AND cm.role = 'admin'
  LIMIT 1;
  
  IF v_admin_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'ACTOR_NOT_AUTHORIZED_ADMIN'::TEXT;
    RETURN;
  END IF;
  
  -- Get loan
  SELECT * INTO v_loan
  FROM public.loan_applications
  WHERE company_id = p_company_id AND id = p_loan_id;
  
  IF v_loan IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'LOAN_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  
  IF v_loan.status NOT IN ('ACTIVE') THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'LOAN_NOT_ACTIVE'::TEXT;
    RETURN;
  END IF;
  
  -- Get payroll period
  SELECT * INTO v_period
  FROM public.payroll_periods
  WHERE company_id = p_company_id AND id = p_payroll_period_id;
  
  IF v_period IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  
  -- Verify period is not finalized (critical safety check)
  IF v_period.status = 'finalized' THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_FINALIZED'::TEXT;
    RETURN;
  END IF;
  
  -- Validate repayment date: cannot predate disbursement and must be within payroll period
  IF v_period.end_date < v_loan.disbursed_at::DATE THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'REPAYMENT_DATE_BEFORE_DISBURSEMENT'::TEXT;
    RETURN;
  END IF;
  
  -- Calculate outstanding balance
  SELECT public.calculate_loan_outstanding_balance(p_company_id, p_loan_id) INTO v_outstanding;
  v_outstanding := COALESCE(v_outstanding, 0);
  
  IF v_outstanding < p_amount THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, FORMAT('INSUFFICIENT_OUTSTANDING_BALANCE:%s<%s', v_outstanding, p_amount)::TEXT;
    RETURN;
  END IF;
  
  -- Use provided source key or generate idempotent key (without admin_id to prevent duplicates)
  v_source_key := COALESCE(p_source_key, MD5(p_loan_id::TEXT || p_payroll_period_id::TEXT)::TEXT);
  
  -- Lock the period row for atomic check-and-insert
  -- This prevents race condition where period could finalize between check and insert
  SELECT * INTO v_period
  FROM public.payroll_periods
  WHERE company_id = p_company_id AND id = p_payroll_period_id
  FOR UPDATE;
  
  -- Recheck finalization status after lock (may have changed)
  IF v_period.status = 'finalized' THEN
    RETURN QUERY SELECT NULL::UUID, NULL::UUID, 'ERROR'::TEXT, 'PAYROLL_PERIOD_FINALIZED'::TEXT;
    RETURN;
  END IF;
  
  -- Check for duplicate deduction (idempotency) using the UNIQUE constraint on source_loan_id
  SELECT id INTO v_adjustment_id
  FROM public.payroll_adjustments
  WHERE company_id = p_company_id
    AND period_id = p_payroll_period_id
    AND employee_id = v_loan.employee_id
    AND source_loan_id = p_loan_id
  FOR UPDATE;
  
  IF v_adjustment_id IS NOT NULL THEN
    -- Deduction already recorded; return idempotent response
    SELECT id INTO v_repayment_id
    FROM public.loan_repayments
    WHERE company_id = p_company_id
      AND loan_id = p_loan_id
      AND payroll_adjustment_id = v_adjustment_id;
    
    RETURN QUERY SELECT v_repayment_id, v_adjustment_id, 'IDEMPOTENT'::TEXT, NULL::TEXT;
    RETURN;
  END IF;
  
  -- Create payroll_adjustments entry (deduction-type)
  -- Use quantity=1, unit_rate=p_amount to represent the deduction amount
  -- The UNIQUE constraint on (company_id, period_id, employee_id, source_loan_id) 
  -- prevents duplicate deductions across concurrent requests
  INSERT INTO public.payroll_adjustments (
    company_id, employee_id, period_id, kind, category, quantity, unit_rate,
    reason, source_loan_id, created_by, created_at
  ) VALUES (
    p_company_id, v_loan.employee_id, p_payroll_period_id, 'deduction', 'loan_repayment', 1, p_amount,
    FORMAT('Loan repayment for %s', p_loan_id), p_loan_id, v_admin_id, NOW()
  ) RETURNING id INTO v_adjustment_id;
  
  -- Create loan_repayments ledger entry (links to payroll)
  INSERT INTO public.loan_repayments (
    company_id, employee_id, loan_id, kind, amount, repayment_date,
    payroll_adjustment_id, payroll_period_id, source_key, reason, actor_id
  ) VALUES (
    p_company_id, v_loan.employee_id, p_loan_id, 'installment', p_amount, v_period.end_date,
    v_adjustment_id, p_payroll_period_id, v_source_key, 'Payroll deduction', v_admin_id
  ) RETURNING id INTO v_repayment_id;
  
  RETURN QUERY SELECT v_repayment_id, v_adjustment_id, 'CREATED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

COMMIT;
