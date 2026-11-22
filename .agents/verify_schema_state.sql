-- VERIFY ACTUAL SCHEMA STATE ON HOSTED DATABASE
-- Run via: psql -U postgres -h <host> -d postgres -f this_file.sql

-- 1. Check schema_migrations table - what is actually recorded?
SELECT 'SCHEMA_MIGRATIONS_TABLE' as check_name, version, description, installed_on 
FROM _realtime.schema_migrations 
ORDER BY version;

-- 2. Check attendance_manual_sessions table existence
SELECT 'attendance_manual_sessions_exists' as check_name, 
  EXISTS(SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='attendance_manual_sessions') as exists;

-- 3. Check work_calendars (leave foundation) table existence
SELECT 'work_calendars_exists' as check_name,
  EXISTS(SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='work_calendars') as exists;

-- 4. Check leave_types table existence
SELECT 'leave_types_exists' as check_name,
  EXISTS(SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='leave_types') as exists;

-- 5. Check leave_policy_versions table existence
SELECT 'leave_policy_versions_exists' as check_name,
  EXISTS(SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='leave_policy_versions') as exists;

-- 6. Check leave_accounts table existence
SELECT 'leave_accounts_exists' as check_name,
  EXISTS(SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='leave_accounts') as exists;

-- 7. Check salary_agreements (payroll foundation) table existence
SELECT 'salary_agreements_exists' as check_name,
  EXISTS(SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='salary_agreements') as exists;

-- 8. Check payroll_periods table existence
SELECT 'payroll_periods_exists' as check_name,
  EXISTS(SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='payroll_periods') as exists;

-- 9. Check payslip_runs table existence
SELECT 'payslip_runs_exists' as check_name,
  EXISTS(SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='payslip_runs') as exists;

-- 10. Check payslips table existence
SELECT 'payslips_exists' as check_name,
  EXISTS(SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='payslips') as exists;

-- 11. Check for any functions matching payroll patterns
SELECT 'payroll_functions' as check_name, COUNT(*) as count
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_name LIKE '%payroll%' OR routine_name LIKE '%salary%' OR routine_name LIKE '%payslip%';

-- 12. Check for any functions matching leave patterns
SELECT 'leave_functions' as check_name, COUNT(*) as count
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND (routine_name LIKE '%leave%' OR routine_name LIKE '%calendar%' OR routine_name LIKE '%holiday%');

-- 13. Verify critical existing tables are intact
SELECT 'companies_table_count' as check_name, COUNT(*) as row_count FROM public.companies;
SELECT 'employees_table_count' as check_name, COUNT(*) as row_count FROM public.employees;
SELECT 'attendance_records_table_count' as check_name, COUNT(*) as row_count FROM public.attendance_records;
SELECT 'company_memberships_table_count' as check_name, COUNT(*) as row_count FROM public.company_memberships;

-- 14. List all tables in public schema
SELECT 'all_public_tables' as check_name, table_name 
FROM information_schema.tables 
WHERE table_schema = 'public' 
ORDER BY table_name;
