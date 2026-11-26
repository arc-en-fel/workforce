-- Phase 8: Reports, Dashboards, and Exports Foundation
-- Date: 26 November 2026
-- Adds: Report generation functions for all major entities

BEGIN;

-- ============================================================================
-- REPORT GENERATION RPCs (Attendance)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_attendance_report_v1(
  p_company_id UUID,
  p_start_date DATE,
  p_end_date DATE,
  p_employee_id UUID DEFAULT NULL,
  p_department TEXT DEFAULT NULL
)
RETURNS TABLE(
  employee_id UUID,
  employee_name TEXT,
  department TEXT,
  present_days INTEGER,
  absent_days INTEGER,
  late_arrivals INTEGER,
  early_departures INTEGER,
  total_working_hours NUMERIC,
  attendance_percentage NUMERIC
) AS $$
BEGIN
  RETURN QUERY
  SELECT
    e.id,
    COALESCE(u.full_name, e.name),
    e.department,
    COALESCE((SELECT COUNT(*) FROM public.attendance_sessions
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND session_date >= p_start_date
        AND session_date <= p_end_date
        AND status = 'PRESENT'), 0)::INTEGER,
    COALESCE((SELECT COUNT(*) FROM public.attendance_sessions
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND session_date >= p_start_date
        AND session_date <= p_end_date
        AND status = 'ABSENT'), 0)::INTEGER,
    COALESCE((SELECT COUNT(*) FROM public.attendance_sessions
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND session_date >= p_start_date
        AND session_date <= p_end_date
        AND check_in_time > CURRENT_TIME), 0)::INTEGER,
    COALESCE((SELECT COUNT(*) FROM public.attendance_sessions
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND session_date >= p_start_date
        AND session_date <= p_end_date
        AND check_out_time < CURRENT_TIME), 0)::INTEGER,
    COALESCE((SELECT SUM(EXTRACT(EPOCH FROM (check_out_time - check_in_time)) / 3600)
      FROM public.attendance_sessions
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND session_date >= p_start_date
        AND session_date <= p_end_date), 0)::NUMERIC,
    ROUND(
      COALESCE((SELECT COUNT(*) FROM public.attendance_sessions
        WHERE company_id = p_company_id
          AND employee_id = e.id
          AND session_date >= p_start_date
          AND session_date <= p_end_date
          AND status = 'PRESENT'), 0)::NUMERIC / 
      NULLIF((SELECT COUNT(DISTINCT session_date) FROM public.attendance_sessions
        WHERE company_id = p_company_id
          AND session_date >= p_start_date
          AND session_date <= p_end_date), 0),
      2
    ) * 100
  FROM public.employees e
  LEFT JOIN auth.users u ON e.id = u.id
  WHERE e.company_id = p_company_id
    AND (p_employee_id IS NULL OR e.id = p_employee_id)
    AND (p_department IS NULL OR e.department = p_department)
  ORDER BY e.name;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- REPORT GENERATION RPCs (Leave)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_leave_report_v1(
  p_company_id UUID,
  p_start_date DATE DEFAULT NULL,
  p_end_date DATE DEFAULT NULL,
  p_employee_id UUID DEFAULT NULL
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
BEGIN
  RETURN QUERY
  SELECT
    e.id,
    COALESCE(u.full_name, e.name),
    lp.leave_type,
    lp.annual_days,
    COALESCE((SELECT COUNT(*) * lp.days_per_request
      FROM public.leave_requests
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND leave_policy_id = lp.id
        AND status = 'APPROVED'
        AND (p_start_date IS NULL OR start_date >= p_start_date)
        AND (p_end_date IS NULL OR end_date <= p_end_date)), 0)::NUMERIC,
    COALESCE(lp.annual_days - 
      (SELECT COUNT(*) * lp.days_per_request
        FROM public.leave_requests
        WHERE company_id = p_company_id
          AND employee_id = e.id
          AND leave_policy_id = lp.id
          AND status = 'APPROVED'), 0)::NUMERIC,
    COALESCE((SELECT COUNT(*) FROM public.leave_requests
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND leave_policy_id = lp.id
        AND status = 'PENDING'), 0)::INTEGER,
    COALESCE((SELECT COUNT(*) FROM public.leave_requests
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND leave_policy_id = lp.id
        AND status = 'APPROVED'), 0)::INTEGER,
    COALESCE((SELECT COUNT(*) FROM public.leave_requests
      WHERE company_id = p_company_id
        AND employee_id = e.id
        AND leave_policy_id = lp.id
        AND status = 'REJECTED'), 0)::INTEGER
  FROM public.employees e
  LEFT JOIN auth.users u ON e.id = u.id
  CROSS JOIN public.leave_policies lp
  WHERE e.company_id = p_company_id
    AND lp.company_id = p_company_id
    AND lp.is_active
    AND (p_employee_id IS NULL OR e.id = p_employee_id)
  ORDER BY e.name, lp.leave_type;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- REPORT GENERATION RPCs (Payroll)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_payroll_report_v1(
  p_company_id UUID,
  p_period_id UUID,
  p_employee_id UUID DEFAULT NULL
)
RETURNS TABLE(
  employee_id UUID,
  employee_name TEXT,
  base_salary NUMERIC,
  additions NUMERIC,
  deductions NUMERIC,
  net_salary NUMERIC,
  payment_status TEXT,
  payment_date DATE
) AS $$
BEGIN
  RETURN QUERY
  SELECT
    e.id,
    COALESCE(u.full_name, e.name),
    e.base_salary,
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
        AND unit_rate < 0), 0)::NUMERIC,
    COALESCE(e.base_salary, 0) +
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
        AND unit_rate < 0), 0),
    COALESCE(ps.status, 'DRAFT'),
    COALESCE(ps.payment_date, CURRENT_DATE)
  FROM public.employees e
  LEFT JOIN auth.users u ON e.id = u.id
  LEFT JOIN public.payroll_sheets ps ON ps.employee_id = e.id AND ps.period_id = p_period_id
  WHERE e.company_id = p_company_id
    AND (p_employee_id IS NULL OR e.id = p_employee_id)
  ORDER BY e.name;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- REPORT GENERATION RPCs (Financial - Advances & Loans)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_financial_report_v1(
  p_company_id UUID,
  p_start_date DATE DEFAULT NULL,
  p_end_date DATE DEFAULT NULL
)
RETURNS TABLE(
  report_type TEXT,
  total_amount NUMERIC,
  approved_amount NUMERIC,
  pending_amount NUMERIC,
  rejected_amount NUMERIC,
  avg_processing_days NUMERIC,
  count_active INTEGER
) AS $$
BEGIN
  RETURN QUERY
  -- Advances report
  SELECT
    'ADVANCES'::TEXT,
    COALESCE(SUM(amount), 0),
    COALESCE(SUM(CASE WHEN status = 'DISBURSED' THEN amount ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN status IN ('SUBMITTED', 'PENDING_ADMIN_APPROVAL') THEN amount ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN status = 'REJECTED' THEN amount ELSE 0 END), 0),
    COALESCE(AVG(EXTRACT(DAY FROM approved_at - created_at)), 0),
    COALESCE((SELECT COUNT(*) FROM public.advance_requests
      WHERE company_id = p_company_id
        AND status NOT IN ('CANCELLED', 'REJECTED')
        AND created_at >= COALESCE(p_start_date, '1900-01-01')
        AND created_at <= COALESCE(p_end_date, CURRENT_DATE))::INTEGER, 0)
  FROM public.advance_requests
  WHERE company_id = p_company_id
    AND created_at >= COALESCE(p_start_date, '1900-01-01')
    AND created_at <= COALESCE(p_end_date, CURRENT_DATE)

  UNION ALL

  -- Loans report
  SELECT
    'LOANS'::TEXT,
    COALESCE(SUM(principal_amount), 0),
    COALESCE(SUM(CASE WHEN status = 'APPROVED' THEN principal_amount ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN status = 'PENDING' THEN principal_amount ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN status = 'REJECTED' THEN principal_amount ELSE 0 END), 0),
    COALESCE(AVG(EXTRACT(DAY FROM approved_at - created_at)), 0),
    COALESCE((SELECT COUNT(*) FROM public.loan_applications
      WHERE company_id = p_company_id
        AND status NOT IN ('CANCELLED', 'REJECTED')
        AND created_at >= COALESCE(p_start_date, '1900-01-01')
        AND created_at <= COALESCE(p_end_date, CURRENT_DATE))::INTEGER, 0)
  FROM public.loan_applications
  WHERE company_id = p_company_id
    AND created_at >= COALESCE(p_start_date, '1900-01-01')
    AND created_at <= COALESCE(p_end_date, CURRENT_DATE);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

COMMIT;
