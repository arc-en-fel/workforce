-- Complete seed for local testing - Demo Company
-- Company ID: 06138f0a-984f-492e-9bab-2ed99610cec9

BEGIN;

-- Step 1: Ensure auth users exist
INSERT INTO auth.users (id, email, email_confirmed_at, encrypted_password, raw_app_meta_data, created_at, updated_at)
VALUES 
  ('11111111-1111-1111-1111-111111111111'::uuid, 'admin@test.local', NOW(), crypt('password123', gen_salt('bf')), '{"provider":"email"}', NOW(), NOW()),
  ('22222222-2222-2222-2222-222222222222'::uuid, 'manager@test.local', NOW(), crypt('password123', gen_salt('bf')), '{"provider":"email"}', NOW(), NOW()),
  ('33333333-3333-3333-3333-333333333333'::uuid, 'employee@test.local', NOW(), crypt('password123', gen_salt('bf')), '{"provider":"email"}', NOW(), NOW())
ON CONFLICT (email) DO NOTHING;

-- Step 2: Create company memberships
-- Admin membership
INSERT INTO public.company_memberships (id, company_id, user_id, display_name, role, status, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, '11111111-1111-1111-1111-111111111111'::uuid, 'Admin User', 'admin', 'active', NOW()
WHERE NOT EXISTS (SELECT 1 FROM public.company_memberships WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND user_id = '11111111-1111-1111-1111-111111111111'::uuid);

-- Manager membership  
INSERT INTO public.company_memberships (id, company_id, user_id, display_name, role, status, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, '22222222-2222-2222-2222-222222222222'::uuid, 'Manager User', 'manager', 'active', NOW()
WHERE NOT EXISTS (SELECT 1 FROM public.company_memberships WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND user_id = '22222222-2222-2222-2222-222222222222'::uuid);

-- Employee membership
INSERT INTO public.company_memberships (id, company_id, user_id, display_name, role, status, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, '33333333-3333-3333-3333-333333333333'::uuid, 'Employee User', 'employee', 'active', NOW()
WHERE NOT EXISTS (SELECT 1 FROM public.company_memberships WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND user_id = '33333333-3333-3333-3333-333333333333'::uuid);

-- Step 3: Get membership IDs and create employees
WITH memberships AS (
  SELECT id, user_id FROM public.company_memberships
  WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid
)
INSERT INTO public.employees (id, company_id, membership_id, employee_code, full_name, employment_type, hire_date, status, created_at, updated_at)
SELECT 
  CASE 
    WHEN m.user_id = '11111111-1111-1111-1111-111111111111'::uuid THEN 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid
    WHEN m.user_id = '22222222-2222-2222-2222-222222222222'::uuid THEN 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid
    WHEN m.user_id = '33333333-3333-3333-3333-333333333333'::uuid THEN 'cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid
  END,
  '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid,
  m.id,
  CASE 
    WHEN m.user_id = '11111111-1111-1111-1111-111111111111'::uuid THEN 'ADM001'
    WHEN m.user_id = '22222222-2222-2222-2222-222222222222'::uuid THEN 'MGR001'
    WHEN m.user_id = '33333333-3333-3333-3333-333333333333'::uuid THEN 'EMP001'
  END,
  CASE 
    WHEN m.user_id = '11111111-1111-1111-1111-111111111111'::uuid THEN 'Admin User'
    WHEN m.user_id = '22222222-2222-2222-2222-222222222222'::uuid THEN 'Manager User'
    WHEN m.user_id = '33333333-3333-3333-3333-333333333333'::uuid THEN 'Employee User'
  END,
  'regular',
  CURRENT_DATE - INTERVAL '365 days',
  'active',
  NOW(),
  NOW()
FROM memberships m
WHERE NOT EXISTS (
  SELECT 1 FROM public.employees e 
  WHERE e.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid 
  AND e.membership_id = m.id
);

-- Step 4: Create manager assignment (manager → employee)
WITH manager_emp AS (
  SELECT id FROM public.employees 
  WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND employee_code = 'MGR001'
),
employee_emp AS (
  SELECT id FROM public.employees 
  WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND employee_code = 'EMP001'
)
INSERT INTO public.manager_assignments (id, company_id, manager_id, employee_id, assigned_at, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, m.id, e.id, NOW(), NOW()
FROM manager_emp m, employee_emp e
WHERE NOT EXISTS (
  SELECT 1 FROM public.manager_assignments ma
  WHERE ma.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid
  AND ma.manager_id = m.id
  AND ma.employee_id = e.id
);

-- Step 5: Create salary agreement for employee
WITH employee_emp AS (
  SELECT id FROM public.employees 
  WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND employee_code = 'EMP001'
),
membership_data AS (
  SELECT cm.id FROM public.company_memberships cm
  WHERE cm.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid 
  AND cm.user_id = '11111111-1111-1111-1111-111111111111'::uuid
)
INSERT INTO public.salary_agreements (id, company_id, employee_id, effective_from, effective_to, monthly_base_salary, created_by, created_at, updated_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, e.id, DATE_TRUNC('month', CURRENT_DATE)::date, '2099-12-31'::date, 50000, m.id, NOW(), NOW()
FROM employee_emp e, membership_data m
WHERE NOT EXISTS (
  SELECT 1 FROM public.salary_agreements sa
  WHERE sa.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid
  AND sa.employee_id = e.id
);

-- Step 6: Create advance policy
WITH membership_data AS (
  SELECT cm.id FROM public.company_memberships cm
  WHERE cm.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid 
  AND cm.user_id = '11111111-1111-1111-1111-111111111111'::uuid
)
INSERT INTO public.advance_policies (id, company_id, version, effective_from, effective_to, min_service_days, max_outstanding_balance, max_single_advance, max_monthly_salary_fraction, default_repayment_months, max_repayment_months, require_manager_approval, require_supporting_document, created_by, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, 1, CURRENT_DATE, '2099-12-31'::date, 90, 100000, 50000, 0.5, 10, 12, FALSE, FALSE, m.id, NOW()
FROM membership_data m
WHERE NOT EXISTS (
  SELECT 1 FROM public.advance_policies ap
  WHERE ap.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid
);

-- Step 7: Create loan policy
WITH membership_data AS (
  SELECT cm.id FROM public.company_memberships cm
  WHERE cm.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid 
  AND cm.user_id = '11111111-1111-1111-1111-111111111111'::uuid
)
INSERT INTO public.loan_policies (id, company_id, version, effective_from, effective_to, min_service_days, max_principal, default_interest_rate, default_term_months, require_manager_approval, require_supporting_document, created_by, created_at)
SELECT gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, 1, CURRENT_DATE, '2099-12-31'::date, 180, 200000, 5.0, 12, FALSE, FALSE, m.id, NOW()
FROM membership_data m
WHERE NOT EXISTS (
  SELECT 1 FROM public.loan_policies lp
  WHERE lp.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid
);

COMMIT;

-- Verification
SELECT 'Seed completed' as status;
SELECT COUNT(*) as auth_users FROM auth.users;
SELECT COUNT(*) as employees FROM public.employees WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
SELECT COUNT(*) as memberships FROM public.company_memberships WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
SELECT COUNT(*) as advance_policies FROM public.advance_policies WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
SELECT COUNT(*) as loan_policies FROM public.loan_policies WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
