-- Step 3: Create policies and configurations
BEGIN;

-- Create manager assignment
WITH manager_mem AS (
  SELECT cm.id FROM public.company_memberships cm
  WHERE cm.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND cm.role = 'manager' LIMIT 1
),
employee_emp AS (
  SELECT e.id FROM public.employees e
  WHERE e.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND e.employee_code = 'EMP001' LIMIT 1
),
admin_mem AS (
  SELECT cm.id FROM public.company_memberships cm
  WHERE cm.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND cm.role = 'admin' LIMIT 1
)
INSERT INTO public.manager_assignments (id, company_id, employee_id, manager_membership_id, assigned_at, assigned_by)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, e.id, m.id, NOW(), a.id
FROM employee_emp e, manager_mem m, admin_mem a;

-- Create salary agreement
WITH employee_emp AS (
  SELECT e.id FROM public.employees e
  WHERE e.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND e.employee_code = 'EMP001' LIMIT 1
),
admin_mem AS (
  SELECT cm.id FROM public.company_memberships cm
  WHERE cm.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND cm.role = 'admin' LIMIT 1
)
INSERT INTO public.salary_agreements (id, company_id, employee_id, effective_from, effective_to, monthly_base_salary, created_by, created_at, updated_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, e.id, DATE_TRUNC('month', CURRENT_DATE)::date, '2099-12-31'::date, 50000, a.id, NOW(), NOW()
FROM employee_emp e, admin_mem a;

-- Create advance policy
WITH admin_mem AS (
  SELECT cm.id FROM public.company_memberships cm
  WHERE cm.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND cm.role = 'admin' LIMIT 1
)
INSERT INTO public.advance_policies (id, company_id, version, effective_from, effective_to, min_service_days, max_outstanding_balance, max_single_advance, max_monthly_salary_fraction, default_repayment_months, max_repayment_months, require_manager_approval, require_supporting_document, created_by, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, 1, CURRENT_DATE, '2099-12-31'::date, 90, 100000, 50000, 0.5, 10, 12, FALSE, FALSE, a.id, NOW()
FROM admin_mem a;

-- Create loan policy
WITH admin_mem AS (
  SELECT cm.id FROM public.company_memberships cm
  WHERE cm.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND cm.role = 'admin' LIMIT 1
)
INSERT INTO public.loan_policies (id, company_id, version, effective_from, effective_to, min_service_days, max_principal, default_interest_rate, default_term_months, require_manager_approval, require_supporting_document, created_by, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, 1, CURRENT_DATE, '2099-12-31'::date, 180, 200000, 5.0, 12, FALSE, FALSE, a.id, NOW()
FROM admin_mem a;

COMMIT;

-- Verification
SELECT 'Test data setup complete' as status;
SELECT COUNT(*) as "Manager assignments" FROM public.manager_assignments WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
SELECT COUNT(*) as "Salary agreements" FROM public.salary_agreements WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
SELECT COUNT(*) as "Advance policies" FROM public.advance_policies WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
SELECT COUNT(*) as "Loan policies" FROM public.loan_policies WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
