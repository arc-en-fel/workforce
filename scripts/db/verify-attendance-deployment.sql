with attendance as (select c.oid,c.relname,c.relrowsecurity from pg_class c
 where c.relnamespace='public'::regnamespace and c.relname in
 ('attendance_shifts','attendance_policies','attendance_workplaces','attendance_records','attendance_sessions','attendance_gps_events','attendance_requests','attendance_approvals')),
functions as (select p.oid,p.proname,p.prosecdef,p.proconfig from pg_proc p where p.pronamespace='public'::regnamespace and
 (p.proname like '%attendance%' or p.proname='punch_attendance'))
select 'eight_attendance_tables_rls' check_name,count(*)=8 and bool_and(relrowsecurity) passed from attendance
union all select 'no_direct_writes',bool_and(not has_table_privilege('authenticated',oid,'INSERT,UPDATE,DELETE,TRUNCATE')) from attendance
union all select 'no_anonymous_reads',bool_and(not has_table_privilege('anon',oid,'SELECT')) from attendance
union all select 'scoped_authenticated_reads',bool_and(has_table_privilege('authenticated',oid,'SELECT')) from attendance
union all select 'no_anonymous_rpc',bool_and(not has_function_privilege('anon',oid,'EXECUTE')) from functions
union all select 'authenticated_rpc_available',count(*)=13 and bool_and(has_function_privilege('authenticated',oid,'EXECUTE')) from functions
union all select 'fixed_definer_search_path',bool_and(proconfig @> array['search_path=""']) from functions where prosecdef
union all select 'private_gps_apply_denied',not has_function_privilege('authenticated','app_private.apply_attendance_gps(uuid,uuid)','EXECUTE')
union all select 'immutable_evidence_and_decisions',count(*)=2 from pg_trigger where not tgisinternal and tgname in ('attendance_evidence_immutable','attendance_decision_immutable')
union all select 'all_tables_select_policy',count(*)=8 from pg_policies where schemaname='public' and tablename in(select relname from attendance) and cmd='SELECT' and roles=array['authenticated']::name[]
order by check_name;