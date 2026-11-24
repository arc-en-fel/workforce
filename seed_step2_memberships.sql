-- Step 2: Create memberships and employees
BEGIN;

-- Delete existing test data
DELETE FROM public.employees WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND employee_code IN ('ADM001', 'MGR001', 'EMP001');
DELETE FROM public.company_memberships WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND user_id IN ('11111111-1111-1111-1111-111111111111'::uuid, '22222222-2222-2222-2222-222222222222'::uuid, '33333333-3333-3333-3333-333333333333'::uuid);

-- Create memberships
INSERT INTO public.company_memberships (id, company_id, user_id, display_name, role, status, created_at)
VALUES 
  (gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, '11111111-1111-1111-1111-111111111111'::uuid, 'Admin User', 'admin', 'active', NOW()),
  (gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, '22222222-2222-2222-2222-222222222222'::uuid, 'Manager User', 'manager', 'active', NOW()),
  (gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, '33333333-3333-3333-3333-333333333333'::uuid, 'Employee User', 'employee', 'active', NOW());

-- Create employees linked to memberships
INSERT INTO public.employees (id, company_id, membership_id, employee_code, full_name, employment_type, hire_date, status, created_at, updated_at)
SELECT 
  CASE WHEN cm.display_name = 'Admin User' THEN 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid
       WHEN cm.display_name = 'Manager User' THEN 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid
       WHEN cm.display_name = 'Employee User' THEN 'cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid
  END,
  cm.company_id,
  cm.id,
  CASE WHEN cm.display_name = 'Admin User' THEN 'ADM001'
       WHEN cm.display_name = 'Manager User' THEN 'MGR001'
       WHEN cm.display_name = 'Employee User' THEN 'EMP001'
  END,
  cm.display_name,
  'regular',
  CURRENT_DATE - INTERVAL '365 days',
  'active',
  NOW(),
  NOW()
FROM public.company_memberships cm
WHERE cm.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid AND cm.display_name IN ('Admin User', 'Manager User', 'Employee User');

COMMIT;

SELECT COUNT(*) as "Memberships created" FROM public.company_memberships WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
SELECT COUNT(*) as "Employees created" FROM public.employees WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;
