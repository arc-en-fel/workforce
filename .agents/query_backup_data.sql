-- Check schema_migrations table for deployed migrations
SELECT version, description, installed_on FROM _realtime.schema_migrations ORDER BY version;

-- Data counts from critical tables
SELECT 
  (SELECT COUNT(*) FROM auth.users) as auth_users_count,
  (SELECT COUNT(*) FROM public.companies) as companies_count,
  (SELECT COUNT(*) FROM public.employees) as employees_count,
  (SELECT COUNT(*) FROM public.attendance_records) as attendance_records_count,
  (SELECT COUNT(*) FROM public.company_memberships) as company_memberships_count;
