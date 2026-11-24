-- Step 3: Create policies and configurations
BEGIN;

-- Get IDs we need
WITH ids AS (
  SELECT 
    (SELECT id FROM public.employees WHERE employee_code = 'EMP001' AND company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid LIMIT 1) as employee_id,
    (SELECT id FROM public.employees WHERE employee_code = 'MGR001' AND company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid LIMIT 1) as manager_id,
    (SELECT id FROM public.company_memberships WHERE role = 'admin' AND company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid LIMIT 1) as admin_id
)
-- Create manager assignment
INSERT INTO public.manager_assignments (id, company_id, manager_id, employee_id, assigned_at, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, manager_id, employee_id, NOW(), NOW()
FROM ids
WHERE employee_id IS NOT NULL AND manager_id IS NOT NULL;

-- Create salary agreement
WITH employee_id_data AS (
  SELECT id FROM public.employees WHERE employee_code = 'EMP001' AND company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid LIMIT 1
),
admin_id_data AS (
  SELECT id FROM public.company_memberships WHERE role = 'admin' AND company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid LIMIT 1
)
INSERT INTO public.salary_agreements (id, company_id, employee_id, effective_from, effective_to, monthly_base_salary, created_by, created_at, updated_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, e.id, DATE_TRUNC('month', CURRENT_DATE)::date, '2099-12-31'::date, 50000, a.id, NOW(), NOW()
FROM employee_id_data e, admin_id_data a;

-- Create advance policy
WITH admin_id_data AS (
  SELECT id FROM public.company_memberships WHERE role = 'admin' AND company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid LIMIT 1
)
INSERT INTO public.advance_policies (id, company_id, version, effective_from, effective_to, min_service_days, max_outstanding_balance, max_single_advance, max_monthly_salary_fraction, default_repayment_months, max_repayment_months, require_manager_approval, require_supporting_document, created_by, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, 1, CURRENT_DATE, '2099-12-31'::date, 90, 100000, 50000, 0.5, 10, 12, FALSE, FALSE, a.id, NOW()
FROM admin_id_data a;

-- Create loan policy
WITH admin_id_data AS (
  SELECT id FROM public.company_memberships WHERE role = 'admin' AND company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid LIMIT 1
)
INSERT INTO public.loan_policies (id, company_id, version, effective_from, effective_to, min_service_days, max_principal, default_interest_rate, default_term_months, require_manager_approval, require_supporting_document, created_by, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, 1, CURRENT_DATE, '2099-12-31'::date, 180, 200000, 5.0, 12, FALSE, FALSE, a.id, NOW()
FROM admin_id_data a;

COMMIT;

-- Verification
SELECT COUNT(*) as "Manager assignments" FROM public.manager_assignments WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
SELECT COUNT(*) as "Salary agreements" FROM public.salary_agreements WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
SELECT COUNT(*) as "Advance policies" FROM public.advance_policies WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
SELECT COUNT(*) as "Loan policies" FROM public.loan_policies WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
