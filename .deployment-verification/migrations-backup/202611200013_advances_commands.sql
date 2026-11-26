-- Phase 5: Salary Advances RPC Functions
-- Commands: create, approve, reject, disburse, reverse
-- Date: 21 November 2026

BEGIN;

-- RPC: Create advance request (Employee)
-- Validates policy, tenure, salary fraction
CREATE OR REPLACE FUNCTION public.create_advance_request(
  p_company_id UUID,
  p_employee_id UUID,
  p_requested_amount NUMERIC(20, 4),
  p_reason TEXT,
  p_attachment_id UUID DEFAULT NULL,
  p_source_key TEXT DEFAULT NULL
) RETURNS TABLE (
  advance_id UUID,
  status TEXT,
  error_message TEXT
) AS $$
DECLARE
  v_policy RECORD;
  v_employee RECORD;
  v_salary NUMERIC(20, 4);
  v_outstanding NUMERIC(20, 4);
  v_tenure_days INTEGER;
  v_max_advance NUMERIC(20, 4);
  v_status TEXT;
  v_advance_id UUID;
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
  
  -- Verify employee exists and matches user
  SELECT e.*, sa.base_rate INTO v_employee
  FROM public.employees e
  LEFT JOIN public.salary_agreements sa ON sa.company_id = e.company_id 
    AND sa.employee_id = e.id
    AND sa.effective_from <= CURRENT_DATE
    AND sa.effective_to >= CURRENT_DATE
  WHERE e.company_id = p_company_id
    AND e.id = p_employee_id
    AND e.membership_id = v_membership_id;
  
  IF v_employee IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'Employee not found or does not match authenticated user'::TEXT;
    RETURN;
  END IF;
  
  -- Get effective policy
  SELECT * INTO v_policy
  FROM public.advance_policies
  WHERE company_id = p_company_id
    AND effective_from <= CURRENT_DATE
    AND effective_to >= CURRENT_DATE
  ORDER BY version DESC
  LIMIT 1;
  
  IF v_policy IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'No advance policy configured'::TEXT;
    RETURN;
  END IF;
  
  -- Validate tenure
  v_tenure_days := (CURRENT_DATE - v_employee.hire_date)::INTEGER;
  IF v_tenure_days < v_policy.min_service_days THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 
      FORMAT('INSUFFICIENT_SERVICE_DAYS:%s<%s', v_tenure_days, v_policy.min_service_days)::TEXT;
    RETURN;
  END IF;
  
  -- Validate amount against policy max
  IF p_requested_amount > v_policy.max_single_advance THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 
      FORMAT('ADVANCE_AMOUNT_EXCEEDS_LIMIT:%s>%s', p_requested_amount, v_policy.max_single_advance)::TEXT;
    RETURN;
  END IF;
  
  -- Validate against salary fraction
  v_salary := COALESCE(v_employee.base_rate, 0);
  IF v_salary <= 0 THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'NO_ACTIVE_SALARY_AGREEMENT'::TEXT;
    RETURN;
  END IF;
  
  v_max_advance := ROUND(v_salary * v_policy.max_monthly_salary_fraction, 2);
  IF p_requested_amount > v_max_advance THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 
      FORMAT('ADVANCE_EXCEEDS_SALARY_FRACTION:%s>%s%% of %s', p_requested_amount, (v_policy.max_monthly_salary_fraction * 100)::INTEGER, v_salary)::TEXT;
    RETURN;
  END IF;
  
  -- Calculate outstanding balance (sum of existing advances)
  SELECT COALESCE(SUM(public.calculate_advance_outstanding_balance(p_company_id, ar.id)), 0) INTO v_outstanding
  FROM public.advance_requests ar
  WHERE ar.company_id = p_company_id
    AND ar.employee_id = p_employee_id
    AND ar.status IN ('APPROVED', 'DISBURSED');
  
  IF (v_outstanding + p_requested_amount) > v_policy.max_outstanding_balance THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 
      FORMAT('OUTSTANDING_ADVANCE_LIMIT_EXCEEDED:%s+%s>%s', v_outstanding, p_requested_amount, v_policy.max_outstanding_balance)::TEXT;
    RETURN;
  END IF;
  
  -- Determine initial status based on policy
  v_status := CASE 
    WHEN v_policy.require_manager_approval THEN 'PENDING_MANAGER_REVIEW'
    ELSE 'PENDING_ADMIN_APPROVAL'
  END;
  
  -- Create advance request
  INSERT INTO public.advance_requests (
    company_id, employee_id, requested_amount, reason, attachment_id, status,
    submitted_by, submitted_at
  ) VALUES (
    p_company_id, p_employee_id, p_requested_amount, p_reason, p_attachment_id, v_status,
    v_membership_id, NOW()
  ) RETURNING id INTO v_advance_id;
  
  RETURN QUERY SELECT v_advance_id, v_status::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

-- RPC: Request manager review (atomic state transition with audit trail)
CREATE OR REPLACE FUNCTION public.request_manager_review_advance(
  p_company_id UUID,
  p_advance_id UUID,
  p_recommendation TEXT,
  p_idempotency_key TEXT DEFAULT NULL
) RETURNS TABLE (
  review_id UUID,
  status TEXT,
  error_message TEXT
) AS $$
DECLARE
  v_advance RECORD;
  v_manager_id UUID;
  v_employee_id UUID;
  v_review_id UUID;
  v_idempotency_key TEXT;
BEGIN
  -- Get current user membership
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
  
  -- Get advance request
  SELECT * INTO v_advance
  FROM public.advance_requests
  WHERE company_id = p_company_id AND id = p_advance_id;
  
  IF v_advance IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'ADVANCE_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  
  -- Check status is PENDING_MANAGER_REVIEW (atomic check)
  IF v_advance.status != 'PENDING_MANAGER_REVIEW' THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'ADVANCE_NOT_IN_MANAGER_REVIEW_STATUS'::TEXT;
    RETURN;
  END IF;
  
  -- Verify manager is assigned to this employee
  IF NOT EXISTS (
    SELECT 1 FROM public.manager_assignments ma
    WHERE ma.company_id = p_company_id
      AND ma.manager_membership_id = v_manager_id
      AND ma.employee_id = v_advance.employee_id
      AND ma.ended_at IS NULL
  ) THEN
    RETURN QUERY SELECT NULL::UUID, 'ERROR'::TEXT, 'MANAGER_NOT_ASSIGNED'::TEXT;
    RETURN;
  END IF;
  
  -- Use idempotency key or generate from deterministic source
  v_idempotency_key := COALESCE(p_idempotency_key, MD5(p_company_id::TEXT || p_advance_id::TEXT || v_manager_id::TEXT)::TEXT);
  
  -- Check for existing review (idempotency)
  SELECT id INTO v_review_id
  FROM public.advance_manager_reviews
  WHERE advance_id = p_advance_id AND manager_id = v_manager_id;
  
  IF v_review_id IS NOT NULL THEN
    RETURN QUERY SELECT v_review_id, 'PENDING'::TEXT, NULL::TEXT;
    RETURN;
  END IF;
  
  -- Create manager review record (audit trail)
  INSERT INTO public.advance_manager_reviews (
    company_id, advance_id, manager_id, employee_id, recommendation, status
  ) VALUES (
    p_company_id, p_advance_id, v_manager_id, v_advance.employee_id, p_recommendation, 'PENDING'
  ) RETURNING id INTO v_review_id;
  
  -- Update advance with manager review (atomic single update)
  UPDATE public.advance_requests
  SET manager_reviewed_at = NOW(),
      manager_reviewed_by = v_manager_id,
      manager_recommendation = p_recommendation,
      status = 'PENDING_ADMIN_APPROVAL',
      row_version = row_version + 1
  WHERE company_id = p_company_id 
    AND id = p_advance_id
    AND status = 'PENDING_MANAGER_REVIEW';
  
  IF NOT FOUND THEN
    RETURN QUERY SELECT v_review_id, 'ERROR'::TEXT, 'STATE_TRANSITION_FAILED'::TEXT;
    RETURN;
  END IF;
  
  RETURN QUERY SELECT v_review_id, 'PENDING_ADMIN_APPROVAL'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

-- RPC: Admin approve advance (with amount validation)
CREATE OR REPLACE FUNCTION public.approve_advance_by_admin(
  p_company_id UUID,
  p_advance_id UUID,
  p_approved_amount NUMERIC(20, 4),
  p_repayment_months INTEGER,
  p_approval_reason TEXT
) RETURNS TABLE (
  status TEXT,
  error_message TEXT
) AS $$
DECLARE
  v_advance RECORD;
  v_admin_id UUID;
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
    RETURN QUERY SELECT 'ERROR'::TEXT, 'ADMIN_UNAUTHORIZED'::TEXT;
    RETURN;
  END IF;
  
  -- Get advance
  SELECT * INTO v_advance
  FROM public.advance_requests
  WHERE company_id = p_company_id AND id = p_advance_id;
  
  IF v_advance IS NULL THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, 'ADVANCE_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  
  IF v_advance.status NOT IN ('PENDING_ADMIN_APPROVAL') THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, 'ADVANCE_NOT_IN_APPROVABLE_STATUS'::TEXT;
    RETURN;
  END IF;
  
  -- Get policy for validation
  SELECT * INTO v_policy
  FROM public.advance_policies
  WHERE company_id = p_company_id
    AND effective_from <= CURRENT_DATE
    AND effective_to >= CURRENT_DATE
  ORDER BY version DESC LIMIT 1;
  
  IF v_policy IS NULL THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, 'ADVANCE_POLICY_NOT_CONFIGURED'::TEXT;
    RETURN;
  END IF;
  
  -- Validate approved amount does not exceed requested
  IF p_approved_amount > v_advance.requested_amount THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, 'APPROVED_AMOUNT_EXCEEDS_REQUESTED'::TEXT;
    RETURN;
  END IF;
  
  -- Validate approved amount does not exceed policy max
  IF p_approved_amount > v_policy.max_single_advance THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, 'APPROVED_AMOUNT_EXCEEDS_POLICY_LIMIT'::TEXT;
    RETURN;
  END IF;
  
  -- Validate repayment months
  IF p_repayment_months < 1 OR p_repayment_months > v_policy.max_repayment_months THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, FORMAT('REPAYMENT_MONTHS_OUT_OF_RANGE:%s-%s', 1, v_policy.max_repayment_months)::TEXT;
    RETURN;
  END IF;
  
  -- Update advance to APPROVED
  UPDATE public.advance_requests
  SET admin_approved_at = NOW(),
      admin_approved_by = v_admin_id,
      approved_amount = p_approved_amount,
      repayment_months = p_repayment_months,
      admin_approval_reason = p_approval_reason,
      status = 'APPROVED',
      row_version = row_version + 1
  WHERE company_id = p_company_id AND id = p_advance_id;
  
  RETURN QUERY SELECT 'APPROVED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

-- RPC: Admin reject advance
CREATE OR REPLACE FUNCTION public.reject_advance_by_admin(
  p_company_id UUID,
  p_advance_id UUID,
  p_rejection_reason TEXT
) RETURNS TABLE (
  status TEXT,
  error_message TEXT
) AS $$
DECLARE
  v_admin_id UUID;
BEGIN
  -- Verify admin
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
  
  UPDATE public.advance_requests
  SET rejected_at = NOW(),
      rejected_by = v_admin_id,
      rejection_reason = p_rejection_reason,
      status = 'REJECTED'
  WHERE company_id = p_company_id AND id = p_advance_id;
  
  RETURN QUERY SELECT 'REJECTED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

-- RPC: Disburse advance (only records disbursement; ledger created by payroll integration)
CREATE OR REPLACE FUNCTION public.disburse_advance(
  p_company_id UUID,
  p_advance_id UUID,
  p_disbursement_date DATE,
  p_source_key TEXT
) RETURNS TABLE (
  status TEXT,
  first_due_date DATE,
  monthly_amount NUMERIC(20, 4),
  error_message TEXT
) AS $$
DECLARE
  v_advance RECORD;
  v_admin_id UUID;
  v_next_period RECORD;
  v_monthly_amount NUMERIC(20, 4);
BEGIN
  -- Verify admin
  SELECT cm.id INTO v_admin_id
  FROM public.company_memberships cm
  WHERE cm.user_id = auth.uid()
    AND cm.company_id = p_company_id
    AND cm.status = 'active'
    AND cm.role = 'admin';
  
  IF v_admin_id IS NULL THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::DATE, NULL::NUMERIC(20, 4), 'ADMIN_UNAUTHORIZED'::TEXT;
    RETURN;
  END IF;
  
  -- Get advance
  SELECT * INTO v_advance
  FROM public.advance_requests
  WHERE company_id = p_company_id AND id = p_advance_id;
  
  IF v_advance IS NULL THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::DATE, NULL::NUMERIC(20, 4), 'ADVANCE_NOT_FOUND'::TEXT;
    RETURN;
  END IF;
  
  IF v_advance.status != 'APPROVED' THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::DATE, NULL::NUMERIC(20, 4), 'ADVANCE_NOT_IN_APPROVED_STATUS'::TEXT;
    RETURN;
  END IF;
  
  -- Find next payroll period
  SELECT * INTO v_next_period
  FROM public.payroll_periods
  WHERE company_id = p_company_id
    AND end_date > p_disbursement_date::DATE
  ORDER BY end_date ASC
  LIMIT 1;
  
  IF v_next_period IS NULL THEN
    RETURN QUERY SELECT 'ERROR'::TEXT, NULL::DATE, NULL::NUMERIC(20, 4), 'NO_FUTURE_PAYROLL_PERIOD'::TEXT;
    RETURN;
  END IF;
  
  -- Calculate monthly installment amount (NUMERIC precision)
  v_monthly_amount := ROUND(v_advance.approved_amount / v_advance.repayment_months, 2);
  
  -- Record disbursement (DO NOT create ledger entries here)
  UPDATE public.advance_requests
  SET disbursed_at = NOW(),
      disbursed_by = v_admin_id,
      disbursement_amount = v_advance.approved_amount,
      first_installment_due_date = v_next_period.end_date,
      status = 'DISBURSED',
      row_version = row_version + 1
  WHERE company_id = p_company_id AND id = p_advance_id;
  
  -- NOTE: Payroll integration RPC (record_advance_repayment_in_payroll) 
  -- will create ledger entries linked to payroll_adjustments atomically
  
  RETURN QUERY SELECT 'DISBURSED'::TEXT, v_next_period.end_date::DATE, v_monthly_amount, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

COMMIT;
