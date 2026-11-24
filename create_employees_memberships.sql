-- Create employees
INSERT INTO public.employees (id, company_id, name, email, employment_status, created_by)
VALUES 
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid, '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, 'Admin User', 'admin@test.local', 'ACTIVE', 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid, '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, 'Manager User', 'manager@test.local', 'ACTIVE', 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid),
  ('cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, 'Employee User', 'employee@test.local', 'ACTIVE', 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
ON CONFLICT DO NOTHING;

-- Create company memberships (roles)
INSERT INTO public.company_memberships (id, company_id, user_id, role, status, employee_id, created_at)
VALUES 
  (gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, '11111111-1111-1111-1111-111111111111'::uuid, 'admin', 'active', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid, NOW()),
  (gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, '22222222-2222-2222-2222-222222222222'::uuid, 'manager', 'active', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid, NOW()),
  (gen_random_uuid(), '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid, '33333333-3333-3333-3333-333333333333'::uuid, 'employee', 'active', 'cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, NOW())
ON CONFLICT DO NOTHING;

SELECT 'Employees and memberships created' as step;
