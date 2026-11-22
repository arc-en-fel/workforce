-- Read-only structural checks for an already deployed Phase 1 backend.
-- No Auth identities, company fixtures or business records are created.
with expected_tables(name) as (
  values ('companies'),('company_memberships'),('branches'),('employees'),
    ('employee_private'),('manager_assignments'),('audit_events'),('employee_invitations')
), app_tables as (
  select e.name,c.oid,c.relrowsecurity
  from expected_tables e left join pg_catalog.pg_class c
    on c.relnamespace='public'::regnamespace and c.relname=e.name and c.relkind='r'
), checks as (
  select 'all_eight_tables_exist_with_rls' as check_name,
    count(oid)=8 and bool_and(coalesce(relrowsecurity,false)) as passed from app_tables
  union all
  select 'anonymous_cannot_read_application_tables',bool_and(
    oid is not null and not coalesce(has_table_privilege('anon',oid,'SELECT'),true)) from app_tables
  union all
  select 'authenticated_cannot_write_tables_directly',bool_and(oid is not null and
    not coalesce(has_table_privilege('authenticated',oid,'INSERT,UPDATE,DELETE,TRUNCATE'),true)) from app_tables
  union all
  select 'authenticated_can_read_through_rls',bool_and(
    oid is not null and coalesce(has_table_privilege('authenticated',oid,'SELECT'),false)) from app_tables
  union all
  select 'service_delivery_commands_are_restricted',
    has_function_privilege('service_role','public.claim_invitation_delivery(uuid)','EXECUTE') and
    has_function_privilege('service_role','public.record_invitation_delivery(uuid,text)','EXECUTE') and
    not has_function_privilege('authenticated','public.claim_invitation_delivery(uuid)','EXECUTE') and
    not has_function_privilege('authenticated','public.record_invitation_delivery(uuid,text)','EXECUTE') and
    not has_function_privilege('anon','public.claim_invitation_delivery(uuid)','EXECUTE') and
    not has_function_privilege('anon','public.record_invitation_delivery(uuid,text)','EXECUTE')
  union all
  select 'private_state_is_not_client_accessible',
    not has_table_privilege('authenticated','app_private.command_receipts','SELECT,INSERT,UPDATE,DELETE') and
    not has_table_privilege('authenticated','app_private.user_onboarding','SELECT,INSERT,UPDATE,DELETE') and
    not has_schema_privilege('anon','app_private','USAGE')
  union all
  select 'audit_immutability_trigger_exists',exists(select 1 from pg_catalog.pg_trigger
    where tgrelid='public.audit_events'::regclass and tgname='audit_immutable' and tgenabled<>'D')
  union all
  select 'eight_tables_have_select_policies',count(distinct tablename)=8
    from pg_catalog.pg_policies where schemaname='public' and cmd='SELECT'
      and tablename in (select name from expected_tables) and roles=array['authenticated']::name[]
)
select check_name,passed from checks order by check_name;
