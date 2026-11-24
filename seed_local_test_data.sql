-- Seed test data for Phase 5 emulator UAT
-- This script creates test users, company memberships, and policies
-- for local Supabase testing

-- Company ID (Demo Company already exists)
\set company_id '06138f0a-984f-492e-9bab-2ed99610cec9'

-- Step 1: Create test auth users (bypassing email confirmation in development)
-- Note: These are plain passwords for testing only
INSERT INTO auth.users (id, email, email_confirmed_at, encrypted_password, raw_app_meta_data, created_at, updated_at)
VALUES 
  ('11111111-1111-1111-1111-111111111111'::uuid, 'admin@test.local', NOW(), crypt('password123', gen_salt('bf')), '{"provider":"email"}', NOW(), NOW()),
  ('22222222-2222-2222-2222-222222222222'::uuid, 'manager@test.local', NOW(), crypt('password123', gen_salt('bf')), '{"provider":"email"}', NOW(), NOW()),
  ('33333333-3333-3333-3333-333333333333'::uuid, 'employee@test.local', NOW(), crypt('password123', gen_salt('bf')), '{"provider":"email"}', NOW(), NOW())
ON CONFLICT (email) DO NOTHING;

-- Step 2: Create employees
INSERT INTO public.employees (id, company_id, name, email, employment_status, created_by)
VALUES 
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid, :'company_id'::uuid, 'Admin User', 'admin@test.local', 'ACTIVE', 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid, :'company_id'::uuid, 'Manager User', 'manager@test.local', 'ACTIVE', 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid),
  ('cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, :'company_id'::uuid, 'Employee User', 'employee@test.local', 'ACTIVE', 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
ON CONFLICT DO NOTHING;

-- Step 3: Create company memberships (roles)
INSERT INTO public.company_memberships (id, company_id, user_id, role, status, employee_id, created_at)
VALUES 
  (gen_random_uuid(), :'company_id'::uuid, '11111111-1111-1111-1111-111111111111'::uuid, 'admin', 'active', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid, NOW()),
  (gen_random_uuid(), :'company_id'::uuid, '22222222-2222-2222-2222-222222222222'::uuid, 'manager', 'active', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid, NOW()),
  (gen_random_uuid(), :'company_id'::uuid, '33333333-3333-3333-3333-333333333333'::uuid, 'employee', 'active', 'cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, NOW())
ON CONFLICT DO NOTHING;

-- Step 4: Create manager assignment (manager → employee)
INSERT INTO public.manager_assignments (id, company_id, manager_id, employee_id, assigned_at)
VALUES 
  (gen_random_uuid(), :'company_id'::uuid, 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid, 'cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, NOW())
ON CONFLICT DO NOTHING;

-- Step 5: Create salary structure for the employee (needed for advance calculations)
-- First create a salary structure record
INSERT INTO public.salary_structures (id, company_id, employee_id, effective_from, effective_to, monthly_base_salary, created_by)
VALUES 
  (gen_random_uuid(), :'company_id'::uuid, 'cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, DATE_TRUNC('month', NOW()), '2099-12-31'::date, 50000, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
ON CONFLICT DO NOTHING;

-- Step 6: Create advance policy
INSERT INTO public.advance_policies (id, company_id, version, effective_from, effective_to, min_service_days, max_outstanding_balance, max_single_advance, max_monthly_salary_fraction, default_repayment_months, max_repayment_months, require_manager_approval, require_supporting_document, created_by)
VALUES 
  (gen_random_uuid(), :'company_id'::uuid, 1, CURRENT_DATE, '2099-12-31'::date, 90, 100000, 50000, 0.5, 10, 12, FALSE, FALSE, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
ON CONFLICT DO NOTHING;

-- Step 7: Create loan policy
INSERT INTO public.loan_policies (id, company_id, version, effective_from, effective_to, min_service_days, max_principal, default_interest_rate, default_term_months, require_manager_approval, require_supporting_document, created_by)
VALUES 
  (gen_random_uuid(), :'company_id'::uuid, 1, CURRENT_DATE, '2099-12-31'::date, 180, 200000, 5.0, 12, FALSE, FALSE, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
ON CONFLICT DO NOTHING;

-- Verification: Show created data
SELECT 'Test data created successfully' as message;
SELECT COUNT(*) as auth_users FROM auth.users;
SELECT COUNT(*) as employees FROM public.employees WHERE company_id = :'company_id'::uuid;
SELECT COUNT(*) as memberships FROM public.company_memberships WHERE company_id = :'company_id'::uuid;
SELECT COUNT(*) as advance_policies FROM public.advance_policies WHERE company_id = :'company_id'::uuid;
SELECT COUNT(*) as loan_policies FROM public.loan_policies WHERE company_id = :'company_id'::uuid;
