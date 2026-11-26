-- Phase 5: Employee Loans RPC Functions
-- Commands: create, approve, reject, disburse with schedule generation
-- Date: 21 November 2026

BEGIN;

-- Helper function to calculate loan interest and installments
-- Formula: Simple interest baked into schedule
-- interest = principal × (rate/100) × (months/12)
-- monthly = (principal + interest) / months, rounded HALF_UP to 2 decimals
CREATE OR REPLACE FUNCTION public.calculate_loan_schedule(
  p_principal NUMERIC(20, 4),
  p_months INTEGER,
  p_interest_rate NUMERIC(6, 4)
) RETURNS TABLE (
  monthly_installment NUMERIC(20, 4),
  total_interest NUMERIC(20, 4),
  total_amount_due NUMERIC(20, 4)
) AS $$
DECLARE
  v_interest NUMERIC(20, 4);
  v_total NUMERIC(20, 4);
  v_monthly NUMERIC(20, 4);
BEGIN
  -- Calculate simple interest with NUMERIC precision (no floating point)
  -- interest = principal × (rate/100) × (months/12)
  v_interest := ROUND(
    (p_principal * p_interest_rate / 100.0::NUMERIC) * (p_months / 12.0::NUMERIC),
    2,
    'HALF_UP'::TEXT
  );
  
  v_total := p_principal + v_interest;
  
  -- Calculate monthly installment (equal amounts, rounded HALF_UP)
  v_monthly := ROUND(v_total / p_months::NUMERIC, 2, 'HALF_UP'::TEXT);
  
  RETURN QUERY SELECT v_monthly, v_interest, v_total;
END;
$$ LANGUAGE plpgsql STABLE;

-- RPC: Create loan application
CREATE OR REPLACE FUNCTION public.create_loan_application(
  p_company_id UUID,
  p_employee_id UUID,
  p_principal_amount NUMERIC(20, 4),
  p_requested_months INTEGER,
  p_reason TEXT,
  p_requested_interest_rate NUMERIC(6, 4) DEFAULT NULL,
  p_attachment_id UUID DEFAULT NULL
) RETURNS TABLE (
  loan_id UUID,
  status TEXT,
  error_message TEXT
) AS $$
DECLARE
  v_policy RECORD;
  v_employee RECORD;
  v_outstanding NUMERIC(20, 4);
  v_tenure_days INTEGER;
  v_status TEXT;
  v_loan_id UUID;
  v_membership_id UUID;
BEGIN
  -- Get current user membership
  SELECT cm.id INTO v_membership_id
  FROM public.company_memberships cm
  WHERE cm.user_id = auth.uid()
    AND cm.company_id = p_company_id
    AND cm.status = 'active'
    AND cm.role = 'employee';
  
  IF v_membership_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'Unauthorized or not an employee'::TEXT;
    RETURN;
  END IF;
  
  -- Verify employee
  SELECT e.* INTO v_employee
  FROM public.employees e
  WHERE e.company_id = p_company_id
    AND e.id = p_employee_id
    AND e.membership_id = v_membership_id;
  
  IF v_employee IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'Employee not found'::TEXT;
    RETURN;
  END IF;
  
  -- Get policy
  SELECT * INTO v_policy
  FROM public.loan_policies
  WHERE company_id = p_company_id
    AND effective_from <= CURRENT_DATE
    AND effective_to >= CURRENT_DATE
  ORDER BY version DESC LIMIT 1;
  
  IF v_policy IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'No loan policy configured'::TEXT;
    RETURN;
  END IF;
  
  -- Validate tenure
  v_tenure_days := (CURRENT_DATE - v_employee.hire_date)::INTEGER;
  IF v_tenure_days < v_policy.min_service_days THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, FORMAT('INSUFFICIENT_SERVICE_DAYS:%s<%s', v_tenure_days, v_policy.min_service_days)::TEXT;
    RETURN;
  END IF;
  
  -- Validate principal amount
  IF p_principal_amount > v_policy.max_single_loan_amount THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, FORMAT('LOAN_AMOUNT_EXCEEDS_LIMIT:%s>%s', p_principal_amount, v_policy.max_single_loan_amount)::TEXT;
    RETURN;
  END IF;
  
  -- Validate months
  IF p_requested_months < 12 OR p_requested_months > v_policy.max_single_loan_months THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, FORMAT('REQUESTED_MONTHS_OUT_OF_RANGE:%s-%s', 12, v_policy.max_single_loan_months)::TEXT;
    RETURN;
  END IF;
  
  -- Calculate outstanding loan balance (sum of ACTIVE/DISBURSED loans)
  SELECT COALESCE(SUM(
    CASE 
      WHEN la.status = 'ACTIVE' THEN public.calculate_loan_outstanding_balance(p_company_id, la.id)
      WHEN la.status = 'DISBURSED' THEN la.approved_principal_amount
      ELSE 0
    END
  ), 0) INTO v_outstanding
  FROM public.loan_applications la
  WHERE la.company_id = p_company_id
    AND la.employee_id = p_employee_id
    AND la.status IN ('ACTIVE', 'DISBURSED');
  
  IF (v_outstanding + p_principal_amount) > v_policy.max_outstanding_balance THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, FORMAT('OUTSTANDING_LOAN_LIMIT_EXCEEDED:%s+%s>%s', v_outstanding, p_principal_amount, v_policy.max_outstanding_balance)::TEXT;
    RETURN;
  END IF;
  
  -- Determine status
  v_status := CASE 
    WHEN v_policy.require_manager_approval THEN 'PENDING_MANAGER_REVIEW'
    ELSE 'PENDING_ADMIN_APPROVAL'
  END;
  
  -- Create application
  INSERT INTO public.loan_applications (
    company_id, employee_id, principal_amount, requested_months,
    requested_interest_rate, reason, attachment_id, status, submitted_by, submitted_at
  ) VALUES (
    p_company_id, p_employee_id, p_principal_amount, p_requested_months,
    p_requested_interest_rate, p_reason, p_attachment_id, v_status, v_membership_id, NOW()
  ) RETURNING id INTO v_loan_id;
  
  RETURN QUERY SELECT v_loan_id, v_status::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

-- RPC: Request manager review for loan (atomic, idempotent)
CREATE OR REPLACE FUNCTION public.request_manager_review_loan(
  p_company_id UUID,
  p_loan_id UUID,
  p_recommendation TEXT,
  p_idempotency_key TEXT DEFAULT NULL
) RETURNS TABLE (
  review_id UUID,
  status TEXT,
  error_message TEXT
) AS $$
DECLARE
  v_manager_id UUID;
  v_loan RECORD;
  v_review_id UUID;
BEGIN
  -- Verify manager
  SELECT cm.id INTO v_manager_id
  FROM public.company_memberships cm
  WHERE cm.user_id = auth.uid()
    AND cm.company_id = p_company_id
    AND cm.status = 'active'
    AND cm.role = 'manager';
  
  IF v_manager_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'MANAGER_UNAUTHORIZED'::TEXT;
    RETURN;
  END IF;
  
  SELECT * INTO v_loan
  FROM public.loan_applications
  WHERE company_id = p_company_id AND id = p_loan_id;
  
  IF v_loan IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'LOAN_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  
  IF v_loan.status != 'PENDING_MANAGER_REVIEW' THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'LOAN_NOT_IN_MANAGER_REVIEW_STATUS'::TEXT;
    RETURN;
  END IF;
  
  -- Verify manager is assigned
  IF NOT EXISTS (
    SELECT 1 FROM public.manager_assignments ma
    WHERE ma.company_id = p_company_id
      AND ma.manager_membership_id = v_manager_id
      AND ma.employee_id = v_loan.employee_id
      AND ma.ended_at IS NULL
  ) THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'MANAGER_NOT_ASSIGNED'::TEXT;
    RETURN;
  END IF;
  
  -- Check for existing review (idempotency)
  SELECT id INTO v_review_id
  FROM public.loan_manager_reviews
  WHERE loan_id = p_loan_id AND manager_id = v_manager_id;
  
  IF v_review_id IS NOT NULL THEN
    RETURN QUERY SELECT v_review_id, 'PENDING'::TEXT, NULL::TEXT;
    RETURN;
  END IF;
  
  -- Create manager review record
  INSERT INTO public.loan_manager_reviews (
    company_id, loan_id, manager_id, employee_id, recommendation, status
  ) VALUES (
    p_company_id, p_loan_id, v_manager_id, v_loan.employee_id, p_recommendation, 'PENDING'
  ) RETURNING id INTO v_review_id;
  
  -- Update loan atomically
  UPDATE public.loan_applications
  SET manager_reviewed_at = NOW(),
      manager_reviewed_by = v_manager_id,
      manager_recommendation = p_recommendation,
      status = 'PENDING_ADMIN_APPROVAL',
      row_version = row_version + 1
  WHERE company_id = p_company_id 
    AND id = p_loan_id
    AND status = 'PENDING_MANAGER_REVIEW';
  
  IF NOT FOUND THEN
    RETURN QUERY SELECT v_review_id, 'ERROR'::TEXT, 'STATE_TRANSITION_FAILED'::TEXT;
    RETURN;
  END IF;
  
  RETURN QUERY SELECT v_review_id, 'PENDING_ADMIN_APPROVAL'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

-- RPC: Admin approve loan (calculates interest, stores schedule parameters)
CREATE OR REPLACE FUNCTION public.approve_loan_by_admin(
  p_company_id UUID,
  p_loan_id UUID,
  p_approved_principal NUMERIC(20, 4),
  p_approved_months INTEGER,
  p_approved_interest_rate NUMERIC(6, 4),
  p_approval_reason TEXT
) RETURNS TABLE (
  status TEXT,
  total_amount_due NUMERIC(20, 4),
  monthly_installment NUMERIC(20, 4),
  error_message TEXT
) AS $$
DECLARE
  v_admin_id UUID;
  v_loan RECORD;
  v_sched RECORD;
  v_policy RECORD;
BEGIN
  -- Verify admin
  SELECT cm.id INTO v_admin_id
  FROM public.company_memberships cm
  WHERE cm.user_id = auth.uid()
    AND cm.company_id = p_company_id
    AND cm.status = 'active'
    AND cm.role = 'admin';
  
  IF v_admin_id IS NULL THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::NUMERIC(20, 4), NULL::NUMERIC(20, 4), 'ADMIN_UNAUTHORIZED'::TEXT;
    RETURN;
  END IF;
  
  SELECT * INTO v_loan
  FROM public.loan_applications
  WHERE company_id = p_company_id AND id = p_loan_id;
  
  IF v_loan IS NULL THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::NUMERIC(20, 4), NULL::NUMERIC(20, 4), 'LOAN_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  
  IF v_loan.status NOT IN ('PENDING_ADMIN_APPROVAL') THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::NUMERIC(20, 4), NULL::NUMERIC(20, 4), 'LOAN_NOT_IN_APPROVABLE_STATUS'::TEXT;
    RETURN;
  END IF;
  
  -- Get policy
  SELECT * INTO v_policy
  FROM public.loan_policies
  WHERE company_id = p_company_id
    AND effective_from <= CURRENT_DATE
    AND effective_to >= CURRENT_DATE
  ORDER BY version DESC LIMIT 1;
  
  IF v_policy IS NULL THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::NUMERIC(20, 4), NULL::NUMERIC(20, 4), 'LOAN_POLICY_NOT_CONFIGURED'::TEXT;
    RETURN;
  END IF;
  
  -- Validate approved amount does not exceed requested
  IF p_approved_principal > v_loan.principal_amount THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::NUMERIC(20, 4), NULL::NUMERIC(20, 4), 'APPROVED_PRINCIPAL_EXCEEDS_REQUESTED'::TEXT;
    RETURN;
  END IF;
  
  -- Validate against policy max
  IF p_approved_principal > v_policy.max_single_loan_amount THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::NUMERIC(20, 4), NULL::NUMERIC(20, 4), 'APPROVED_PRINCIPAL_EXCEEDS_POLICY_LIMIT'::TEXT;
    RETURN;
  END IF;
  
  -- Validate months
  IF p_approved_months < 12 OR p_approved_months > v_policy.max_single_loan_months THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::NUMERIC(20, 4), NULL::NUMERIC(20, 4), FORMAT('APPROVED_MONTHS_OUT_OF_RANGE:%s-%s', 12, v_policy.max_single_loan_months)::TEXT;
    RETURN;
  END IF;
  
  -- Calculate schedule using approved parameters (interest calculation with NUMERIC precision)
  SELECT * INTO v_sched
  FROM public.calculate_loan_schedule(p_approved_principal, p_approved_months, p_approved_interest_rate);
  
  -- Update loan to APPROVED with all calculated fields
  UPDATE public.loan_applications
  SET admin_approved_at = NOW(),
      admin_approved_by = v_admin_id,
      approved_principal_amount = p_approved_principal,
      approved_months = p_approved_months,
      approved_interest_rate = p_approved_interest_rate,
      total_interest_amount = v_sched.total_interest,
      total_amount_due = v_sched.total_amount_due,
      monthly_installment_amount = v_sched.monthly_installment,
      approval_reason = p_approval_reason,
      status = 'APPROVED',
      row_version = row_version + 1
  WHERE company_id = p_company_id AND id = p_loan_id;
  
  RETURN QUERY SELECT 'APPROVED'::TEXT, v_sched.total_amount_due, v_sched.monthly_installment, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

-- RPC: Admin reject loan
CREATE OR REPLACE FUNCTION public.reject_loan_by_admin(
  p_company_id UUID,
  p_loan_id UUID,
  p_rejection_reason TEXT
) RETURNS TABLE (
  status TEXT,
  error_message TEXT
) AS $$
DECLARE
  v_admin_id UUID;
BEGIN
  SELECT cm.id INTO v_admin_id
  FROM public.company_memberships cm
  WHERE cm.user_id = auth.uid()
    AND cm.company_id = p_company_id
    AND cm.status = 'active'
    AND cm.role = 'admin';
  
  IF v_admin_id IS NULL THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, 'Unauthorized'::TEXT;
    RETURN;
  END IF;
  
  UPDATE public.loan_applications
  SET rejected_at = NOW(),
      rejected_by = v_admin_id,
      rejection_reason = p_rejection_reason,
      status = 'REJECTED'
  WHERE company_id = p_company_id AND id = p_loan_id;
  
  RETURN QUERY SELECT 'REJECTED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

-- RPC: Disburse loan (creates repayment schedule entries, calculates installments)
CREATE OR REPLACE FUNCTION public.disburse_loan(
  p_company_id UUID,
  p_loan_id UUID,
  p_disbursement_date DATE,
  p_source_key TEXT
) RETURNS TABLE (
  status TEXT,
  first_due_date DATE,
  monthly_amount NUMERIC(20, 4),
  total_amount_due NUMERIC(20, 4),
  error_message TEXT
) AS $$
DECLARE
  v_admin_id UUID;
  v_loan RECORD;
  v_next_period RECORD;
  v_current_due_date DATE;
  v_principal_per_month NUMERIC(20, 4);
  v_interest_per_month NUMERIC(20, 4);
  v_total_per_month NUMERIC(20, 4);
  i INTEGER;
BEGIN
  -- Verify admin
  SELECT cm.id INTO v_admin_id
  FROM public.company_memberships cm
  WHERE cm.user_id = auth.uid()
    AND cm.company_id = p_company_id
    AND cm.status = 'active'
    AND cm.role = 'admin';
  
  IF v_admin_id IS NULL THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::DATE, NULL::NUMERIC(20, 4), NULL::NUMERIC(20, 4), 'ADMIN_UNAUTHORIZED'::TEXT;
    RETURN;
  END IF;
  
  SELECT * INTO v_loan
  FROM public.loan_applications
  WHERE company_id = p_company_id AND id = p_loan_id;
  
  IF v_loan IS NULL THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::DATE, NULL::NUMERIC(20, 4), NULL::NUMERIC(20, 4), 'LOAN_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  
  IF v_loan.status != 'APPROVED' THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::DATE, NULL::NUMERIC(20, 4), NULL::NUMERIC(20, 4), 'LOAN_NOT_IN_APPROVED_STATUS'::TEXT;
    RETURN;
  END IF;
  
  -- Find next payroll period
  SELECT * INTO v_next_period
  FROM public.payroll_periods
  WHERE company_id = p_company_id
    AND end_date > p_disbursement_date::DATE
  ORDER BY end_date ASC LIMIT 1;
  
  IF v_next_period IS NULL THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::DATE, NULL::NUMERIC(20, 4), NULL::NUMERIC(20, 4), 'NO_FUTURE_PAYROLL_PERIOD'::TEXT;
    RETURN;
  END IF;
  
  -- Calculate per-month breakdown (NUMERIC precision)
  v_principal_per_month := ROUND(v_loan.approved_principal_amount / v_loan.approved_months::NUMERIC, 2, 'HALF_UP'::TEXT);
  v_interest_per_month := ROUND(v_loan.total_interest_amount / v_loan.approved_months::NUMERIC, 2, 'HALF_UP'::TEXT);
  v_total_per_month := ROUND(v_principal_per_month + v_interest_per_month, 2, 'HALF_UP'::TEXT);
  v_current_due_date := v_next_period.end_date;
  
  -- Create schedule entries for each installment
  FOR i IN 1..v_loan.approved_months LOOP
    INSERT INTO public.loan_repayment_schedules (
      company_id, loan_id, installment_number, due_date,
      principal_amount, interest_amount, total_due, status
    ) VALUES (
      p_company_id, p_loan_id, i, v_current_due_date,
      v_principal_per_month, v_interest_per_month,
      v_total_per_month,
      'PENDING'
    );
    
    -- Move to next month
    v_current_due_date := (v_current_due_date + INTERVAL '1 month')::DATE;
  END LOOP;
  
  -- Update loan to ACTIVE
  UPDATE public.loan_applications
  SET disbursed_at = NOW(),
      disbursed_by = v_admin_id,
      disbursement_amount = v_loan.approved_principal_amount,
      first_installment_due_date = v_next_period.end_date,
      status = 'ACTIVE',
      row_version = row_version + 1
  WHERE company_id = p_company_id AND id = p_loan_id;
  
  RETURN QUERY SELECT 'ACTIVE'::TEXT, v_next_period.end_date::DATE, v_loan.monthly_installment_amount, v_loan.total_amount_due, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

COMMIT;
