-- Aggregated preservation fingerprint. Does not output business rows or credentials.
select 'companies' as table_name,count(*) as row_count,md5(coalesce(string_agg(to_jsonb(t)::text,'' order by id),'')) as fingerprint from public.companies t
union all select 'company_memberships',count(*),md5(coalesce(string_agg(to_jsonb(t)::text,'' order by id),'')) from public.company_memberships t
union all select 'branches',count(*),md5(coalesce(string_agg(to_jsonb(t)::text,'' order by id),'')) from public.branches t
union all select 'employees',count(*),md5(coalesce(string_agg(to_jsonb(t)::text,'' order by id),'')) from public.employees t
union all select 'employee_private',count(*),md5(coalesce(string_agg(to_jsonb(t)::text,'' order by employee_id),'')) from public.employee_private t
union all select 'manager_assignments',count(*),md5(coalesce(string_agg(to_jsonb(t)::text,'' order by id),'')) from public.manager_assignments t
union all select 'employee_invitations',count(*),md5(coalesce(string_agg(to_jsonb(t)::text,'' order by id),'')) from public.employee_invitations t
union all select 'audit_events',count(*),md5(coalesce(string_agg(to_jsonb(t)::text,'' order by id),'')) from public.audit_events t
union all select 'auth_account_identity_state',count(*),md5(coalesce(string_agg(jsonb_build_object('id',id,'created_at',created_at,'updated_at',updated_at,'confirmed_at',email_confirmed_at,'banned_until',banned_until)::text,'' order by id),'')) from auth.users
order by table_name;