-- Execute only against the reviewed Phase 1 project with an administrative
-- connection. This tests the DEPLOYED PostgreSQL functions and policies.
-- It does NOT prove login, JWT signature validation, email or mobile behavior.
-- All random fixture users are unverified and passwordless; no email is sent,
-- no Auth session is issued, and every fixture/helper rolls back on completion.
-- Run this entire file as one SQL request, never selected fragments.
begin;
set local lock_timeout = '3s';
set local statement_timeout = '30s';

create temporary table phase1_workflow_check_result (label text, passed boolean);

create function pg_temp.workflow_assert(value boolean,label text)
returns void language plpgsql security invoker set search_path='' as $$
begin
  if value is distinct from true then
    raise exception 'HOSTED WORKFLOW ASSERTION FAILED: %',label;
  end if;
end $$;

create function pg_temp.workflow_denied(statement text,expected_state text,expected_message text,label text)
returns void language plpgsql security invoker set search_path='' as $$
begin
  begin
    execute statement;
  exception when others then
    if sqlstate=expected_state and (expected_message is null or sqlerrm=expected_message) then return; end if;
    raise exception 'HOSTED WORKFLOW ASSERTION FAILED: % expected %, got %',label,expected_state,sqlstate;
  end;
  raise exception 'HOSTED WORKFLOW ASSERTION FAILED: % unexpectedly succeeded',label;
end $$;
grant execute on function pg_temp.workflow_assert(boolean,text),
  pg_temp.workflow_denied(text,text,text,text) to authenticated,anon;

do $verification$
declare
  company_a uuid:=gen_random_uuid(); company_b uuid:=gen_random_uuid();
  admin_user uuid:=gen_random_uuid(); manager_one_user uuid:=gen_random_uuid();
  manager_two_user uuid:=gen_random_uuid(); employee_user uuid:=gen_random_uuid();
  other_admin_user uuid:=gen_random_uuid();
  admin_member uuid:=gen_random_uuid(); manager_one uuid:=gen_random_uuid();
  manager_two uuid:=gen_random_uuid(); employee_member uuid:=gen_random_uuid();
  other_admin_member uuid:=gen_random_uuid(); other_employee uuid:=gen_random_uuid();
  branch jsonb; employee jsonb; unassigned jsonb; edited jsonb; duplicate jsonb;
  payload jsonb; create_key uuid:=gen_random_uuid();
begin
  perform pg_temp.workflow_assert(to_regclass('auth.users') is not null and
    to_regprocedure('public.save_employee(uuid,jsonb,uuid)') is not null and
    to_regprocedure('public.complete_invited_password_setup()') is not null,
    'existing Phase 1 deployment required');

  -- No email, password, confirmation timestamp or identity token is assigned.
  insert into auth.users(id) values(admin_user),(manager_one_user),(manager_two_user),
    (employee_user),(other_admin_user);
  insert into public.companies(id,name,timezone,currency_code,country_code) values
    (company_a,'Workflow verification '||company_a::text,'UTC','USD','US'),
    (company_b,'Workflow verification '||company_b::text,'UTC','USD','US');
  insert into public.company_memberships(id,company_id,user_id,display_name,role) values
    (admin_member,company_a,admin_user,'Workflow Admin','admin'),
    (manager_one,company_a,manager_one_user,'Workflow Manager One','manager'),
    (manager_two,company_a,manager_two_user,'Workflow Manager Two','manager'),
    (employee_member,company_a,employee_user,'Workflow Employee','employee'),
    (other_admin_member,company_b,other_admin_user,'Other Workflow Admin','admin');
  insert into public.employees(id,company_id,employee_code,full_name,hire_date) values
    (other_employee,company_b,'OTHER','Other company fixture',current_date);

  perform set_config('request.jwt.claim.sub',admin_user::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',admin_user,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  branch:=public.save_branch(company_a,jsonb_build_object('code','TEST','name','Workflow branch','timezone','UTC'),gen_random_uuid());
  payload:=jsonb_build_object('employee_code','ASSIGNED','full_name','Workflow Employee',
    'hire_date',current_date,'employment_type','regular','branch_id',branch->>'id',
    'manager_membership_id',manager_one,'email','workflow-contact@example.test','phone','+15550101001');
  employee:=public.save_employee(company_a,payload,create_key);
  duplicate:=public.save_employee(company_a,payload,create_key);
  perform pg_temp.workflow_assert(employee->>'id'=duplicate->>'id' and
    (select count(*) from public.employees where company_id=company_a and employee_code='ASSIGNED')=1,
    'idempotent create persists exactly one HR record');
  perform pg_temp.workflow_assert(employee->>'membership_id' is null and
    employee->>'manager_membership_id'=manager_one::text and employee->>'branch_id'=branch->>'id',
    'employee creation saves branch/manager without creating login');
  perform pg_temp.workflow_denied(format('select public.save_employee(%L,%L::jsonb,%L)',
    company_a,(payload||'{"full_name":"Different retry"}'::jsonb)::text,create_key),
    '22023','IDEMPOTENCY_CONFLICT','conflicting create retry');
  unassigned:=public.save_employee(company_a,jsonb_build_object('employee_code','UNASSIGNED',
    'full_name','Unassigned fixture','hire_date',current_date,'employment_type','contract'),gen_random_uuid());
  perform pg_temp.workflow_assert((public.get_dashboard(company_a)->>'total_employees')::int=2,
    'Admin dashboard uses only own company records');
  perform pg_temp.workflow_assert(public.get_my_memberships()->0->>'role'='admin',
    'Admin membership resolves from database');
  perform pg_temp.workflow_denied(format('select public.get_dashboard(%L)',company_b),
    '42501','FORBIDDEN','cross-company Admin dashboard');
  perform pg_temp.workflow_denied(format('update public.employees set full_name=%L where id=%L',
    'Unauthorized direct edit',employee->>'id'),'42501',null,'Admin direct table writes');
  perform pg_temp.workflow_denied(format('select public.set_membership_access(%L,%L,%L,1,%L)',
    admin_member,'employee','disabled',gen_random_uuid()),'42501','CANNOT_CHANGE_OWN_ACCESS','self Admin access removal');
  execute 'reset role';
  -- Test-only association is never committed; it is not a user activation flow.
  update public.employees set membership_id=employee_member where company_id=company_a and id=(employee->>'id')::uuid;
  insert into pg_temp.phase1_workflow_check_result values('Admin create/dashboard/idempotency/tenant scope',true);

  perform set_config('request.jwt.claim.sub',manager_one_user::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',manager_one_user,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  perform pg_temp.workflow_assert((select count(*) from public.employees)=1 and
    (public.list_employees(company_a)->>'total')::int=1 and
    (public.get_dashboard(company_a)->>'total_employees')::int=1,
    'Manager directory/dashboard see assigned employee only');
  perform pg_temp.workflow_assert((select count(*) from public.employee_private)=0 and
    not(public.get_employee((employee->>'id')::uuid) ? 'email'),
    'Manager cannot see assigned employee private contact');
  perform pg_temp.workflow_denied(format('select public.get_employee(%L)',unassigned->>'id'),
    '42501','NOT_FOUND_OR_FORBIDDEN','Manager unassigned access');
  perform pg_temp.workflow_denied(format('select public.get_employee(%L)',other_employee),
    '42501','NOT_FOUND_OR_FORBIDDEN','Manager other-company access');
  perform pg_temp.workflow_denied(format('select public.save_employee(%L,%L::jsonb,%L)',company_a,payload::text,gen_random_uuid()),
    '42501','FORBIDDEN','Manager employee mutation');
  perform pg_temp.workflow_denied(format('select public.set_membership_access(%L,%L,%L,1,%L)',
    employee_member,'admin','active',gen_random_uuid()),'42501','FORBIDDEN','Manager role escalation');
  perform pg_temp.workflow_denied(format('select public.claim_invitation_delivery(%L)',gen_random_uuid()),
    '42501',null,'Manager service-only delivery command');
  execute 'reset role';
  insert into pg_temp.phase1_workflow_check_result values('Manager assignment scope/privacy/write restrictions',true);

  perform set_config('request.jwt.claim.sub',employee_user::text,true);
  -- Editable user metadata is deliberately misleading; database role wins.
  perform set_config('request.jwt.claims',jsonb_build_object('sub',employee_user,'role','authenticated',
    'user_metadata',jsonb_build_object('role','admin','company_id',company_b))::text,true);
  execute 'set local role authenticated';
  perform pg_temp.workflow_assert((select count(*) from public.employees)=1 and
    (select count(*) from public.employee_private)=1 and
    public.get_my_memberships()->0->>'role'='employee',
    'Employee own work/private scope ignores forged metadata');
  perform pg_temp.workflow_assert(public.get_employee((employee->>'id')::uuid)->>'email'='workflow-contact@example.test',
    'Employee can read own contact');
  perform pg_temp.workflow_denied(format('select public.get_employee(%L)',unassigned->>'id'),
    '42501','NOT_FOUND_OR_FORBIDDEN','Employee other-profile access');
  perform pg_temp.workflow_denied(format('select public.save_employee(%L,%L::jsonb,%L)',company_a,payload::text,gen_random_uuid()),
    '42501','FORBIDDEN','Employee HR mutation');
  perform pg_temp.workflow_denied(format('update public.company_memberships set role=%L where id=%L',
    'admin',employee_member),'42501',null,'Employee direct role escalation');
  -- These fixture users are unverified; real activation checks must reject them.
  perform pg_temp.workflow_denied('select public.accept_my_invitations()',
    '42501','EMAIL_NOT_VERIFIED','unverified fixture cannot activate invitations');
  execute 'reset role';
  insert into pg_temp.phase1_workflow_check_result values('Employee own scope/metadata denial/unverified activation denial',true);

  perform set_config('request.jwt.claim.sub',admin_user::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',admin_user,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  edited:=public.save_employee(company_a,payload||jsonb_build_object('id',employee->>'id','row_version',1,
    'full_name','Edited workflow employee','manager_membership_id',manager_two),gen_random_uuid());
  perform pg_temp.workflow_assert(edited->>'full_name'='Edited workflow employee' and
    (edited->>'row_version')::int=2 and edited->>'manager_membership_id'=manager_two::text,
    'edit and manager reassignment persist');
  perform pg_temp.workflow_assert((select count(*) from public.manager_assignments where company_id=company_a
    and employee_id=(employee->>'id')::uuid and ended_at is null)=1 and
    (select count(*) from public.manager_assignments where company_id=company_a
    and employee_id=(employee->>'id')::uuid and manager_membership_id=manager_one and ended_at is not null)=1,
    'manager reassignment retains history and one current assignment');
  perform pg_temp.workflow_assert((public.list_employees(company_a,'Edited','all',0,1)->>'total')::int=1,
    'search/pagination reads edited employee');
  perform pg_temp.workflow_denied(format('select public.save_employee(%L,%L::jsonb,%L)',company_a,
    (payload||jsonb_build_object('id',employee->>'id','row_version',1))::text,gen_random_uuid()),
    '40001','STALE_VERSION','stale employee edit');
  perform pg_temp.workflow_denied(format('select public.save_employee(%L,%L::jsonb,%L)',company_a,
    (payload||jsonb_build_object('id',employee->>'id','row_version',2,'manager_membership_id',other_admin_member))::text,gen_random_uuid()),
    '22023','INVALID_MANAGER','foreign-company manager assignment');
  execute 'reset role';
  insert into pg_temp.phase1_workflow_check_result values('Employee edits/search/stale versions/manager reassignment',true);

  perform set_config('request.jwt.claim.sub',manager_one_user::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',manager_one_user,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  perform pg_temp.workflow_assert((select count(*) from public.employees)=0,
    'former manager immediately loses reassigned employee');
  execute 'reset role';
  perform set_config('request.jwt.claim.sub',manager_two_user::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',manager_two_user,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  perform pg_temp.workflow_assert((select count(*) from public.employees)=1,
    'new manager immediately receives assigned work scope');
  execute 'reset role';
  insert into pg_temp.phase1_workflow_check_result values('Old/new manager scope changes immediately',true);

  perform set_config('request.jwt.claim.sub',admin_user::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',admin_user,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  perform public.deactivate_employee((employee->>'id')::uuid,2,gen_random_uuid());
  perform pg_temp.workflow_assert(public.get_employee((employee->>'id')::uuid)->>'status'='inactive' and
    (select status from public.company_memberships where id=employee_member)='disabled' and
    (select count(*) from public.manager_assignments where employee_id=(employee->>'id')::uuid and ended_at is null)=0,
    'deactivation retains HR history, disables access and ends assignment');
  perform pg_temp.workflow_assert((select count(*) from public.audit_events where company_id=company_a
    and subject_id=(employee->>'id')::uuid and action in ('employee.created','employee.updated','employee.deactivated'))=3,
    'create/edit/deactivation audit events each recorded once');
  perform pg_temp.workflow_denied(format('delete from public.audit_events where company_id=%L',company_a),
    '42501',null,'Admin cannot delete audit');
  execute 'reset role';
  perform set_config('request.jwt.claim.sub',employee_user::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',employee_user,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  perform pg_temp.workflow_assert((select count(*) from public.employees)=0 and public.get_my_memberships()='[]'::jsonb,
    'disabled employee immediately loses database access with same simulated subject');
  execute 'reset role';
  insert into pg_temp.phase1_workflow_check_result values('Deactivation/access revocation/audit retention',true);

  perform set_config('request.jwt.claim.sub','',true);
  perform set_config('request.jwt.claims','{}',true);
  execute 'set local role anon';
  perform pg_temp.workflow_denied('select count(*) from public.employees','42501',null,'anonymous employee reads');
  perform pg_temp.workflow_denied('select public.get_my_memberships()','42501',null,'anonymous membership RPC');
  execute 'reset role';
  insert into pg_temp.phase1_workflow_check_result values('Anonymous access denied',true);

  perform pg_temp.workflow_assert((select count(*) from auth.users where id in
    (admin_user,manager_one_user,manager_two_user,employee_user,other_admin_user)
    and email_confirmed_at is null and coalesce(encrypted_password,'')='')=5,
    'test never confirms email or creates passwords');
end $verification$;

-- The Management API may return only the last statement's result. The final
-- success row is reached only if every assertion above succeeds. PostgreSQL
-- stops this single request on any error, and the transaction must be discarded.
rollback;
select 'PASS: seven deployed PostgreSQL workflow groups; all fixtures rolled back. JWT subjects were simulated; no login, email or device claim.' as result;
