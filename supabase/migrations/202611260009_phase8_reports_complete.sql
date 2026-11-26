-- Phase 8: Reports, Dashboards, and Exports - Complete RPC Functions
-- Date: 26 November 2026
-- Adds: Comprehensive report generation functions with authorization and filtering

BEGIN;

-- ============================================================================
-- AUTHORIZATION HELPER FUNCTION
-- ============================================================================

CREATE OR REPLACE FUNCTION public.check_report_authorization_v1(
  p_company_id UUID,
  p_target_employee_id UUID DEFAULT NULL
)
RETURNS TABLE(
  authorized BOOLEAN,
  can_see_salary BOOLEAN,
  can_export BOOLEAN
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_actor_company_id UUID;
BEGIN
  -- Get current user context
  SELECT id, role, company_id INTO v_actor_id, v_actor_role, v_actor_company_id
  FROM public.auth_cache_v1() LIMIT 1;

  IF v_actor_id IS NULL THEN
    RETURN QUERY SELECT false, false, false;
    RETURN;
  END IF;

  -- Check company authorization
  IF v_actor_company_id != p_company_id THEN
    RETURN QUERY SELECT false, false, false;
    RETURN;
  END IF;

  -- Determine access level based on role
  RETURN QUERY
  SELECT
    CASE
      WHEN v_actor_role = 'ADMIN' THEN true
      WHEN v_actor_role = 'MANAGER' AND p_target_employee_id IS NOT NULL THEN
        (SELECT COUNT(*) > 0 FROM public.manager_assignments ma
         WHERE ma.employee_id = p_target_employee_id
           AND ma.company_id = p_company_id
           AND ma.manager_membership_id = v_actor_id
           AND ma.ended_at IS NULL)
      WHEN v_actor_role = 'EMPLOYEE' AND p_target_employee_id = v_actor_id THEN true
      ELSE false
    END::BOOLEAN,
    v_actor_role = 'ADMIN'::BOOLEAN,
    v_actor_role IN ('ADMIN', 'MANAGER')::BOOLEAN;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- REPORT: ATTENDANCE
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_attendance_report_v2(
  p_company_id UUID,
  p_start_date DATE,
  p_end_date DATE,
  p_employee_id UUID DEFAULT NULL,
  p_department TEXT DEFAULT NULL,
  p_limit INTEGER DEFAULT 50,
  p_offset INTEGER DEFAULT 0
)
RETURNS TABLE(
  employee_id UUID,
  employee_name TEXT,
  department TEXT,
  present_days INTEGER,
  absent_days INTEGER,
  late_arrivals INTEGER,
  overtime_hours NUMERIC,
  attendance_percentage NUMERIC
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_company_id UUID;
BEGIN
  SELECT id, role, company_id INTO v_actor_id, v_actor_role, v_company_id
  FROM public.auth_cache_v1() LIMIT 1;

  IF v_actor_id IS NULL THEN
    RETURN;
  END IF;

  IF v_company_id != p_company_id THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    e.id,
    COALESCE(u.full_name, e.name),
    e.department,
    COALESCE((SELECT COUNT(*) FROM public.attendance_records
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND session_date >= p_start_date
        AND session_date <= p_end_date
        AND status = 'PRESENT'), 0)::INTEGER,
    COALESCE((SELECT COUNT(*) FROM public.attendance_records
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND session_date >= p_start_date
        AND session_date <= p_end_date
        AND status = 'ABSENT'), 0)::INTEGER,
    COALESCE((SELECT COUNT(*) FROM public.attendance_records
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND session_date >= p_start_date
        AND session_date <= p_end_date
        AND check_in_time > e.shift_start_time), 0)::INTEGER,
    COALESCE((SELECT SUM(
      EXTRACT(EPOCH FROM (COALESCE(check_out_time, CURRENT_TIME) - check_in_time)) / 3600)
      FROM public.attendance_records
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND session_date >= p_start_date
        AND session_date <= p_end_date
        AND (EXTRACT(EPOCH FROM (COALESCE(check_out_time, CURRENT_TIME) - check_in_time)) / 3600) > 8), 0)::NUMERIC,
    ROUND(
      COALESCE((SELECT COUNT(*) FROM public.attendance_records
        WHERE company_id = p_company_id
          AND employee_id = e.id
          AND session_date >= p_start_date
          AND session_date <= p_end_date
          AND status = 'PRESENT'), 0)::NUMERIC / 
      NULLIF((SELECT COUNT(DISTINCT session_date) FROM public.attendance_records
        WHERE company_id = p_company_id
          AND session_date >= p_start_date
          AND session_date <= p_end_date), 0),
      4
    ) * 100
  FROM public.employees e
  LEFT JOIN auth.users u ON e.id = u.id
  WHERE e.company_id = p_company_id
    AND (p_employee_id IS NULL OR e.id = p_employee_id
      OR (v_actor_role = 'MANAGER' AND EXISTS (
        SELECT 1 FROM public.manager_assignments ma
        WHERE ma.employee_id = e.id
        AND ma.company_id = p_company_id
        AND ma.manager_membership_id = v_actor_id
        AND ma.ended_at IS NULL))
      OR (v_actor_role = 'EMPLOYEE' AND e.id = v_actor_id))
    AND (p_department IS NULL OR e.department = p_department)
  ORDER BY e.name
  LIMIT p_limit OFFSET p_offset;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- REPORT: LEAVE
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_leave_report_v2(
  p_company_id UUID,
  p_start_date DATE DEFAULT NULL,
  p_end_date DATE DEFAULT NULL,
  p_employee_id UUID DEFAULT NULL,
  p_leave_type TEXT DEFAULT NULL,
  p_status TEXT DEFAULT NULL,
  p_limit INTEGER DEFAULT 50,
  p_offset INTEGER DEFAULT 0
)
RETURNS TABLE(
  employee_id UUID,
  employee_name TEXT,
  leave_type TEXT,
  total_days NUMERIC,
  used_days NUMERIC,
  remaining_days NUMERIC,
  pending_requests INTEGER,
  approved_requests INTEGER,
  rejected_requests INTEGER
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_company_id UUID;
BEGIN
  SELECT id, role, company_id INTO v_actor_id, v_actor_role, v_company_id
  FROM public.auth_cache_v1() LIMIT 1;

  IF v_actor_id IS NULL THEN
    RETURN;
  END IF;

  IF v_company_id != p_company_id THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    e.id,
    COALESCE(u.full_name, e.name),
    lp.leave_type,
    lp.annual_days,
    COALESCE((SELECT COALESCE(SUM(num_days), 0)
      FROM public.leave_requests
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND leave_policy_id = lp.id
        AND status = 'APPROVED'
        AND (p_start_date IS NULL OR start_date >= p_start_date)
        AND (p_end_date IS NULL OR end_date <= p_end_date)), 0)::NUMERIC,
    COALESCE(lp.annual_days - 
      (SELECT COALESCE(SUM(num_days), 0)
        FROM public.leave_requests
        WHERE company_id = p_company_id
          AND employee_id = e.id
          AND leave_policy_id = lp.id
          AND status = 'APPROVED'), 0)::NUMERIC,
    COALESCE((SELECT COUNT(*) FROM public.leave_requests
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND leave_policy_id = lp.id
        AND status = 'PENDING'
        AND (p_status IS NULL OR status = p_status)), 0)::INTEGER,
    COALESCE((SELECT COUNT(*) FROM public.leave_requests
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND leave_policy_id = lp.id
        AND status = 'APPROVED'
        AND (p_status IS NULL OR status = p_status)), 0)::INTEGER,
    COALESCE((SELECT COUNT(*) FROM public.leave_requests
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND leave_policy_id = lp.id
        AND status = 'REJECTED'
        AND (p_status IS NULL OR status = p_status)), 0)::INTEGER
  FROM public.employees e
  LEFT JOIN auth.users u ON e.id = u.id
  CROSS JOIN public.leave_policies lp
  WHERE e.company_id = p_company_id
    AND lp.company_id = p_company_id
    AND lp.is_active
    AND (p_employee_id IS NULL OR e.id = p_employee_id
      OR (v_actor_role = 'MANAGER' AND EXISTS (
        SELECT 1 FROM public.manager_assignments ma
        WHERE ma.employee_id = e.id
        AND ma.company_id = p_company_id
        AND ma.manager_membership_id = v_actor_id
        AND ma.ended_at IS NULL))
      OR (v_actor_role = 'EMPLOYEE' AND e.id = v_actor_id))
    AND (p_leave_type IS NULL OR lp.leave_type = p_leave_type)
  ORDER BY e.name, lp.leave_type
  LIMIT p_limit OFFSET p_offset;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- REPORT: PAYROLL
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_payroll_report_v2(
  p_company_id UUID,
  p_period_id UUID,
  p_employee_id UUID DEFAULT NULL,
  p_limit INTEGER DEFAULT 50,
  p_offset INTEGER DEFAULT 0
)
RETURNS TABLE(
  employee_id UUID,
  employee_name TEXT,
  base_salary NUMERIC,
  allowances NUMERIC,
  deductions NUMERIC,
  net_salary NUMERIC,
  payment_status TEXT,
  payment_date DATE
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_company_id UUID;
BEGIN
  SELECT id, role, company_id INTO v_actor_id, v_actor_role, v_company_id
  FROM public.auth_cache_v1() LIMIT 1;

  IF v_actor_id IS NULL THEN
    RETURN;
  END IF;

  IF v_company_id != p_company_id THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    e.id,
    COALESCE(u.full_name, e.name),
    COALESCE(e.base_salary, 0)::NUMERIC,
    COALESCE((SELECT SUM(unit_rate) FROM public.payroll_adjustments
      WHERE company_id = p_company_id
        AND period_id = p_period_id
        AND employee_id = e.id
        AND kind IN ('ALLOWANCE', 'BONUS', 'INCENTIVE')
        AND unit_rate > 0), 0)::NUMERIC,
    COALESCE((SELECT SUM(ABS(unit_rate)) FROM public.payroll_adjustments
      WHERE company_id = p_company_id
        AND period_id = p_period_id
        AND employee_id = e.id
        AND kind IN ('DEDUCTION', 'TAX')
        AND unit_rate < 0), 0)::NUMERIC,
    ROUND(COALESCE(e.base_salary, 0) +
    COALESCE((SELECT COALESCE(SUM(unit_rate), 0) FROM public.payroll_adjustments
      WHERE company_id = p_company_id
        AND period_id = p_period_id
        AND employee_id = e.id
        AND kind IN ('ALLOWANCE', 'BONUS', 'INCENTIVE')
        AND unit_rate > 0), 0) -
    COALESCE((SELECT COALESCE(SUM(ABS(unit_rate)), 0) FROM public.payroll_adjustments
      WHERE company_id = p_company_id
        AND period_id = p_period_id
        AND employee_id = e.id
        AND kind IN ('DEDUCTION', 'TAX')
        AND unit_rate < 0), 0), 2)::NUMERIC,
    COALESCE(ps.status, 'DRAFT'),
    COALESCE(ps.payment_date, CURRENT_DATE)
  FROM public.employees e
  LEFT JOIN auth.users u ON e.id = u.id
  LEFT JOIN public.payroll_sheets ps ON ps.employee_id = e.id AND ps.period_id = p_period_id
  WHERE e.company_id = p_company_id
    AND (p_employee_id IS NULL OR e.id = p_employee_id
      OR (v_actor_role = 'MANAGER' AND EXISTS (
        SELECT 1 FROM public.manager_assignments ma
        WHERE ma.employee_id = e.id
        AND ma.company_id = p_company_id
        AND ma.manager_membership_id = v_actor_id
        AND ma.ended_at IS NULL))
      OR (v_actor_role = 'EMPLOYEE' AND e.id = v_actor_id))
    AND (v_actor_role = 'ADMIN' OR ps.status NOT IN ('DRAFT', 'PENDING_REVIEW'))
  ORDER BY e.name
  LIMIT p_limit OFFSET p_offset;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- REPORT: LOANS
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_loan_report_v1(
  p_company_id UUID,
  p_employee_id UUID DEFAULT NULL,
  p_limit INTEGER DEFAULT 50,
  p_offset INTEGER DEFAULT 0
)
RETURNS TABLE(
  employee_id UUID,
  employee_name TEXT,
  total_outstanding NUMERIC,
  total_disbursed NUMERIC,
  total_repaid NUMERIC,
  active_loans INTEGER
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_company_id UUID;
BEGIN
  SELECT id, role, company_id INTO v_actor_id, v_actor_role, v_company_id
  FROM public.auth_cache_v1() LIMIT 1;

  IF v_actor_id IS NULL THEN
    RETURN;
  END IF;

  IF v_company_id != p_company_id THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    e.id,
    COALESCE(u.full_name, e.name),
    COALESCE((SELECT SUM(outstanding_balance) FROM public.loan_applications
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND status = 'APPROVED'
        AND outstanding_balance > 0), 0)::NUMERIC,
    COALESCE((SELECT SUM(principal_amount) FROM public.loan_applications
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND status = 'APPROVED'), 0)::NUMERIC,
    COALESCE((SELECT SUM(amount) FROM public.loan_repayments
      WHERE company_id = p_company_id
        AND loan_id IN (SELECT id FROM public.loan_applications
          WHERE employee_id = e.id)), 0)::NUMERIC,
    COALESCE((SELECT COUNT(*) FROM public.loan_applications
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND status = 'APPROVED'
        AND outstanding_balance > 0), 0)::INTEGER
  FROM public.employees e
  LEFT JOIN auth.users u ON e.id = u.id
  WHERE e.company_id = p_company_id
    AND (p_employee_id IS NULL OR e.id = p_employee_id
      OR (v_actor_role = 'MANAGER' AND EXISTS (
        SELECT 1 FROM public.manager_assignments ma
        WHERE ma.employee_id = e.id
        AND ma.company_id = p_company_id
        AND ma.manager_membership_id = v_actor_id
        AND ma.ended_at IS NULL))
      OR (v_actor_role = 'EMPLOYEE' AND e.id = v_actor_id))
  ORDER BY e.name
  LIMIT p_limit OFFSET p_offset;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- REPORT: ADVANCES
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_advance_report_v1(
  p_company_id UUID,
  p_employee_id UUID DEFAULT NULL,
  p_limit INTEGER DEFAULT 50,
  p_offset INTEGER DEFAULT 0
)
RETURNS TABLE(
  employee_id UUID,
  employee_name TEXT,
  total_outstanding NUMERIC,
  total_disbursed NUMERIC,
  total_repaid NUMERIC,
  active_advances INTEGER
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_company_id UUID;
BEGIN
  SELECT id, role, company_id INTO v_actor_id, v_actor_role, v_company_id
  FROM public.auth_cache_v1() LIMIT 1;

  IF v_actor_id IS NULL THEN
    RETURN;
  END IF;

  IF v_company_id != p_company_id THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    e.id,
    COALESCE(u.full_name, e.name),
    COALESCE((SELECT SUM(outstanding_balance) FROM public.advance_requests
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND status = 'DISBURSED'
        AND outstanding_balance > 0), 0)::NUMERIC,
    COALESCE((SELECT SUM(amount) FROM public.advance_requests
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND status = 'DISBURSED'), 0)::NUMERIC,
    COALESCE((SELECT SUM(amount) FROM public.advance_repayments
      WHERE company_id = p_company_id
        AND advance_id IN (SELECT id FROM public.advance_requests
          WHERE employee_id = e.id)), 0)::NUMERIC,
    COALESCE((SELECT COUNT(*) FROM public.advance_requests
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND status = 'DISBURSED'
        AND outstanding_balance > 0), 0)::INTEGER
  FROM public.employees e
  LEFT JOIN auth.users u ON e.id = u.id
  WHERE e.company_id = p_company_id
    AND (p_employee_id IS NULL OR e.id = p_employee_id
      OR (v_actor_role = 'MANAGER' AND EXISTS (
        SELECT 1 FROM public.manager_assignments ma
        WHERE ma.employee_id = e.id
        AND ma.company_id = p_company_id
        AND ma.manager_membership_id = v_actor_id
        AND ma.ended_at IS NULL))
      OR (v_actor_role = 'EMPLOYEE' AND e.id = v_actor_id))
  ORDER BY e.name
  LIMIT p_limit OFFSET p_offset;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- REPORT: EXPENSES
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_expense_report_v1(
  p_company_id UUID,
  p_start_date DATE,
  p_end_date DATE,
  p_employee_id UUID DEFAULT NULL,
  p_category TEXT DEFAULT NULL,
  p_status TEXT DEFAULT NULL,
  p_limit INTEGER DEFAULT 50,
  p_offset INTEGER DEFAULT 0
)
RETURNS TABLE(
  employee_id UUID,
  employee_name TEXT,
  category TEXT,
  total_submitted NUMERIC,
  total_approved NUMERIC,
  total_rejected NUMERIC,
  pending_count INTEGER
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_company_id UUID;
BEGIN
  SELECT id, role, company_id INTO v_actor_id, v_actor_role, v_company_id
  FROM public.auth_cache_v1() LIMIT 1;

  IF v_actor_id IS NULL THEN
    RETURN;
  END IF;

  IF v_company_id != p_company_id THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    e.id,
    COALESCE(u.full_name, e.name),
    ec.category_name,
    COALESCE((SELECT SUM(amount) FROM public.expense_claims
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND category_id = ec.id
        AND claim_date >= p_start_date
        AND claim_date <= p_end_date), 0)::NUMERIC,
    COALESCE((SELECT SUM(amount) FROM public.expense_claims
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND category_id = ec.id
        AND status = 'APPROVED'
        AND claim_date >= p_start_date
        AND claim_date <= p_end_date), 0)::NUMERIC,
    COALESCE((SELECT SUM(amount) FROM public.expense_claims
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND category_id = ec.id
        AND status = 'REJECTED'
        AND claim_date >= p_start_date
        AND claim_date <= p_end_date), 0)::NUMERIC,
    COALESCE((SELECT COUNT(*) FROM public.expense_claims
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND category_id = ec.id
        AND status = 'PENDING'
        AND claim_date >= p_start_date
        AND claim_date <= p_end_date), 0)::INTEGER
  FROM public.employees e
  LEFT JOIN auth.users u ON e.id = u.id
  CROSS JOIN public.expense_categories ec
  WHERE e.company_id = p_company_id
    AND ec.company_id = p_company_id
    AND ec.is_active
    AND (p_employee_id IS NULL OR e.id = p_employee_id
      OR (v_actor_role = 'MANAGER' AND EXISTS (
        SELECT 1 FROM public.manager_assignments ma
        WHERE ma.employee_id = e.id
        AND ma.company_id = p_company_id
        AND ma.manager_membership_id = v_actor_id
        AND ma.ended_at IS NULL))
      OR (v_actor_role = 'EMPLOYEE' AND e.id = v_actor_id))
    AND (p_category IS NULL OR ec.category_name = p_category)
  ORDER BY e.name, ec.category_name
  LIMIT p_limit OFFSET p_offset;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- REPORT: ALLOWANCES
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_allowance_report_v1(
  p_company_id UUID,
  p_period_id UUID,
  p_limit INTEGER DEFAULT 50,
  p_offset INTEGER DEFAULT 0
)
RETURNS TABLE(
  employee_id UUID,
  employee_name TEXT,
  allowance_type TEXT,
  monthly_amount NUMERIC,
  total_for_period NUMERIC
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_company_id UUID;
BEGIN
  SELECT id, role, company_id INTO v_actor_id, v_actor_role, v_company_id
  FROM public.auth_cache_v1() LIMIT 1;

  IF v_actor_id IS NULL THEN
    RETURN;
  END IF;

  IF v_company_id != p_company_id THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    e.id,
    COALESCE(u.full_name, e.name),
    at.allowance_type,
    ea.monthly_amount,
    ea.monthly_amount
  FROM public.employees e
  LEFT JOIN auth.users u ON e.id = u.id
  INNER JOIN public.employee_allowances ea ON ea.employee_id = e.id
  INNER JOIN public.allowance_types at ON at.id = ea.allowance_type_id
  WHERE e.company_id = p_company_id
    AND at.company_id = p_company_id
    AND ea.is_active
    AND (v_actor_role = 'ADMIN' OR e.id = v_actor_id)
  ORDER BY e.name, at.allowance_type
  LIMIT p_limit OFFSET p_offset;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- REPORT: DEDUCTIONS
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_deduction_report_v1(
  p_company_id UUID,
  p_period_id UUID,
  p_limit INTEGER DEFAULT 50,
  p_offset INTEGER DEFAULT 0
)
RETURNS TABLE(
  employee_id UUID,
  employee_name TEXT,
  deduction_type TEXT,
  amount NUMERIC
) AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
  v_company_id UUID;
BEGIN
  SELECT id, role, company_id INTO v_actor_id, v_actor_role, v_company_id
  FROM public.auth_cache_v1() LIMIT 1;

  IF v_actor_id IS NULL THEN
    RETURN;
  END IF;

  IF v_company_id != p_company_id THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    e.id,
    COALESCE(u.full_name, e.name),
    pa.kind,
    ABS(pa.unit_rate)
  FROM public.employees e
  LEFT JOIN auth.users u ON e.id = u.id
  INNER JOIN public.payroll_adjustments pa ON pa.employee_id = e.id
  WHERE e.company_id = p_company_id
    AND pa.period_id = p_period_id
    AND pa.kind IN ('DEDUCTION', 'TAX')
    AND (v_actor_role = 'ADMIN' OR e.id = v_actor_id)
  ORDER BY e.name, pa.kind
  LIMIT p_limit OFFSET p_offset;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- LOG EXPORT FOR AUDIT TRAIL
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.export_logs (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  company_id UUID NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  report_type TEXT NOT NULL,
  export_format TEXT NOT NULL CHECK (export_format IN ('CSV', 'XLSX', 'PDF')),
  filters JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_export_logs_company ON public.export_logs(company_id);
CREATE INDEX IF NOT EXISTS idx_export_logs_user ON public.export_logs(user_id);
CREATE INDEX IF NOT EXISTS idx_export_logs_created ON public.export_logs(created_at DESC);

-- Function to log exports
CREATE OR REPLACE FUNCTION public.log_export_v1(
  p_company_id UUID,
  p_report_type TEXT,
  p_export_format TEXT,
  p_filters JSONB DEFAULT NULL
)
RETURNS UUID AS $$
DECLARE
  v_actor_id UUID;
  v_actor_company_id UUID;
  v_export_id UUID;
BEGIN
  SELECT id, company_id INTO v_actor_id, v_actor_company_id
  FROM public.auth_cache_v1() LIMIT 1;

  IF v_actor_id IS NULL OR v_actor_company_id != p_company_id THEN
    RETURN NULL;
  END IF;

  INSERT INTO public.export_logs (company_id, user_id, report_type, export_format, filters)
  VALUES (p_company_id, v_actor_id, p_report_type, p_export_format, p_filters)
  RETURNING id INTO v_export_id;

  RETURN v_export_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

COMMIT;
