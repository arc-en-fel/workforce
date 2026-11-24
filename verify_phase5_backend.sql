-- Phase 5 Backend Verification Queries
-- Company ID: 06138f0a-984f-492e-9bab-2ed99610cec9

\set ON_ERROR_STOP on

-- 1. Verify test users and memberships
SELECT '=== AUTH USERS ===' as title;
SELECT email, id FROM auth.users WHERE email IN ('d4dkgamingzone@gmail.com', 'deepakbhaskaran4@gmail.com', 'pickachu9744@gmail.com') ORDER BY email;

SELECT '=== COMPANY MEMBERSHIPS ===' as title;
SELECT role, display_name FROM public.company_memberships WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid ORDER BY role;

-- 2. Verify employees
SELECT '=== EMPLOYEES ===' as title;
SELECT employee_code, full_name, status FROM public.employees WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid ORDER BY employee_code;

-- 3. Verify advance policy
SELECT '=== ADVANCE POLICIES ===' as title;
SELECT version, min_service_days, max_single_advance, max_monthly_salary_fraction, effective_from, effective_to 
FROM public.advance_policies WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;

-- 4. Verify loan policy
SELECT '=== LOAN POLICIES ===' as title;
SELECT version, min_service_days, max_single_loan_amount, default_interest_rate, effective_from, effective_to 
FROM public.loan_policies WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;

-- 5. Verify manager assignments
SELECT '=== MANAGER ASSIGNMENTS ===' as title;
SELECT ma.id, e.employee_code as employee, cm.display_name as manager_name 
FROM public.manager_assignments ma
JOIN public.employees e ON ma.company_id = e.company_id AND ma.employee_id = e.id
JOIN public.company_memberships cm ON ma.company_id = cm.company_id AND ma.manager_membership_id = cm.id
WHERE ma.company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;

-- 6. Verify advance requests table is accessible (should be empty initially)
SELECT '=== ADVANCE REQUESTS (EMPTY) ===' as title;
SELECT COUNT(*) as count FROM public.advance_requests WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;

-- 7. Verify loan applications table is accessible (should be empty initially)
SELECT '=== LOAN APPLICATIONS (EMPTY) ===' as title;
SELECT COUNT(*) as count FROM public.loan_applications WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid;

-- 8. Summary
SELECT '=== PHASE 5 BACKEND READY ===' as status;
SELECT '✓ Advance policies: ' || COUNT(*) as advance_check FROM public.advance_policies WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid UNION
SELECT '✓ Loan policies: ' || COUNT(*) FROM public.loan_policies WHERE company_id = '06138f0a-984f-492e-9bab-2ed99610cec9'::uuid UNION
SELECT '✓ Users ready: ' || COUNT(*) FROM auth.users WHERE email IN ('d4dkgamingzone@gmail.com', 'deepakbhaskaran4@gmail.com', 'pickachu9744@gmail.com');
