-- Real PostgreSQL assertions, run on an isolated database after migrations.
-- Everything rolls back. Test identities are synthetic, never production seeds.
begin;
create schema test_support;
grant usage on schema test_support to authenticated,anon,service_role;
create function test_support.assert_true(value boolean,label text) returns void language plpgsql as $$
begin if value is distinct from true then raise exception 'ASSERTION FAILED: %',label; end if; end $$;
create function test_support.expect_error(statement text,expected_state text,label text) returns void language plpgsql as $$
begin
  begin execute statement;
  exception when others then
    if sqlstate=expected_state then return; end if;
    raise exception 'ASSERTION FAILED: % expected SQLSTATE %, got % (%)',label,expected_state,sqlstate,sqlerrm;
  end;
  raise exception 'ASSERTION FAILED: % did not raise an error',label;
end $$;
grant execute on all functions in schema test_support to authenticated,anon,service_role;

insert into auth.users(id,email,email_confirmed_at,encrypted_password) values
 ('10000000-0000-4000-8000-000000000001','admin-a@example.test',now(),'test-hash'),
 ('10000000-0000-4000-8000-000000000002','manager-a@example.test',now(),'test-hash'),
 ('10000000-0000-4000-8000-000000000003','employee-a@example.test',now(),'test-hash'),
 ('10000000-0000-4000-8000-000000000004','admin-b@example.test',now(),'test-hash'),
 ('10000000-0000-4000-8000-000000000005','unverified@example.test',null,''),
 ('10000000-0000-4000-8000-000000000006','invitee@example.test',now(),''),
 ('10000000-0000-4000-8000-000000000007','wrong-recipient@example.test',now(),'test-hash');
insert into public.companies(id,name,timezone,currency_code,country_code) values
 ('20000000-0000-4000-8000-000000000001','Test Company A','Asia/Kolkata','INR','IN'),
 ('20000000-0000-4000-8000-000000000002','Test Company B','UTC','USD','US');
insert into public.company_memberships(id,company_id,user_id,display_name,role) values
 ('30000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','Admin A','admin'),
 ('30000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002','Manager A','manager'),
 ('30000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000003','Employee A','employee'),
 ('30000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000004','Admin B','admin');
insert into public.branches(id,company_id,code,name,timezone) values
 ('40000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','HQ','Head Office','Asia/Kolkata'),
 ('40000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000002','HQ','Other Office','UTC');
insert into public.employees(id,company_id,membership_id,branch_id,employee_code,full_name,hire_date) values
 ('50000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000003','40000000-0000-4000-8000-000000000001','E001','Assigned Employee','2026-01-01'),
 ('50000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000001',null,'40000000-0000-4000-8000-000000000001','E002','Unassigned Employee','2026-01-01'),
 ('50000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000002',null,'40000000-0000-4000-8000-000000000002','E003','Other Company Employee','2026-01-01');
insert into public.employee_private(company_id,employee_id,email,phone) values
 ('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','employee-a@example.test','+911234567890'),
 ('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002','invitee@example.test',null);
insert into public.manager_assignments(company_id,employee_id,manager_membership_id,assigned_by) values
 ('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000002','30000000-0000-4000-8000-000000000001');

set local role anon;
select test_support.expect_error('select * from public.employees','42501','anonymous read denied');
select test_support.expect_error('select public.get_my_memberships()','42501','anonymous RPC denied');
reset role;

select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select test_support.assert_true((select count(*) from public.employees)=1,'manager reads assigned employee only');
select test_support.assert_true((select count(*) from public.employee_private)=0,'manager cannot read private contact');
select test_support.assert_true((public.list_employees('20000000-0000-4000-8000-000000000001')->>'total')::int=1,'directory RPC obeys RLS');
select test_support.assert_true((public.get_dashboard('20000000-0000-4000-8000-000000000001')->>'total_employees')::int=1,'dashboard uses scoped real count');
select test_support.assert_true(not(public.get_employee('50000000-0000-4000-8000-000000000001') ? 'email'),'manager detail omits contacts');
select test_support.expect_error($q$select public.get_employee('50000000-0000-4000-8000-000000000002')$q$,'42501','unassigned employee RPC denied');
select test_support.expect_error($q$select public.get_employee('50000000-0000-4000-8000-000000000003')$q$,'42501','other company employee RPC denied');
select test_support.expect_error($q$select public.save_branch('20000000-0000-4000-8000-000000000001','{"code":"FORGED","name":"Unauthorized","timezone":"UTC"}',gen_random_uuid())$q$,'42501','manager write denied');
select test_support.expect_error($q$update public.company_memberships set role='admin' where id='30000000-0000-4000-8000-000000000002'$q$,'42501','direct role escalation denied');
select test_support.expect_error($q$select public.record_invitation_delivery(gen_random_uuid(),'sent')$q$,'42501','service RPC not callable by client');
reset role;

select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select test_support.assert_true((select count(*) from public.employees)=1,'employee reads own record only');
select test_support.assert_true((select count(*) from public.employee_private)=1,'employee reads own contact');
select test_support.assert_true(public.get_employee('50000000-0000-4000-8000-000000000001')->>'email'='employee-a@example.test','own detail includes private contact');
select test_support.assert_true(public.get_employee('50000000-0000-4000-8000-000000000001')->>'manager_name'='Manager A','own profile includes permitted manager display name');
select test_support.expect_error($q$insert into public.employees(company_id,employee_code,full_name,hire_date) values('20000000-0000-4000-8000-000000000001','FORGED','Wrong Person','2026-01-01')$q$,'42501','employee cannot directly create HR record');
reset role;

select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select test_support.assert_true((select count(*) from public.employees)=2,'admin scoped to own company');
select test_support.expect_error($q$select public.get_dashboard('20000000-0000-4000-8000-000000000002')$q$,'42501','cross-company admin denied');
select test_support.expect_error($q$update public.employees set full_name='Bypassed' where id='50000000-0000-4000-8000-000000000001'$q$,'42501','admin direct write also denied');
select test_support.expect_error($q$select public.set_membership_access('30000000-0000-4000-8000-000000000001','employee','disabled',1,gen_random_uuid())$q$,'42501','cannot remove own/last-admin access');
select test_support.expect_error($q$select public.list_employees('20000000-0000-4000-8000-000000000001','','all',0,null)$q$,'22023','null limit cannot bypass pagination cap');
do $$
declare employee jsonb; duplicate jsonb; edited jsonb; command_key uuid:=gen_random_uuid(); payload jsonb;
begin
  payload:=jsonb_build_object('employee_code','NEW001','full_name','Created Employee','employment_type','contract','hire_date','2026-01-02','branch_id','40000000-0000-4000-8000-000000000001','manager_membership_id','30000000-0000-4000-8000-000000000002','email','created@example.test','phone','+911234567891');
  employee:=public.save_employee('20000000-0000-4000-8000-000000000001',payload,command_key);
  duplicate:=public.save_employee('20000000-0000-4000-8000-000000000001',payload,command_key);
  perform test_support.assert_true(employee->>'id'=duplicate->>'id','idempotent create has same persisted id');
  perform test_support.assert_true((select count(*) from public.employees where employee_code='NEW001')=1,'idempotent create has one record');
  perform test_support.assert_true(employee->>'manager_name'='Manager A','manager assignment persisted');
  perform test_support.assert_true(employee->>'membership_id' is null,'HR create does not create auth account');
  begin
    perform public.save_employee('20000000-0000-4000-8000-000000000001',payload||'{"full_name":"Altered"}',command_key);
    raise exception 'idempotency conflict was accepted';
  exception when sqlstate '22023' then null; end;
  edited:=public.save_employee('20000000-0000-4000-8000-000000000001',payload||jsonb_build_object('id',employee->>'id','row_version',1,'full_name','Updated Employee'),gen_random_uuid());
  perform test_support.assert_true(edited->>'full_name'='Updated Employee' and (edited->>'row_version')::int=2,'edit persisted with version');
  begin
    perform public.save_employee('20000000-0000-4000-8000-000000000001',payload||jsonb_build_object('id',employee->>'id','row_version',1),gen_random_uuid());
    raise exception 'stale update was accepted';
  exception when sqlstate '40001' then null; end;
  begin
    perform public.save_employee('20000000-0000-4000-8000-000000000001',payload||'{"employee_code":"CROSS","branch_id":"40000000-0000-4000-8000-000000000002"}',gen_random_uuid());
    raise exception 'cross-company branch accepted';
  exception when sqlstate '22023' then null; end;
  begin
    perform public.save_employee('20000000-0000-4000-8000-000000000001',payload||'{"employee_code":"ROLE","role":"admin"}',gen_random_uuid());
    raise exception 'role injection accepted';
  exception when sqlstate '22023' then null; end;
end $$;
select test_support.expect_error($q$select public.save_branch('20000000-0000-4000-8000-000000000001','{"code":"TZ","name":"Invalid Zone","timezone":"Made/Up"}',gen_random_uuid())$q$,'22023','invalid timezone rejected');
select test_support.assert_true((public.list_employees('20000000-0000-4000-8000-000000000001','Updated')->>'total')::int=1,'search queries persisted records');
select test_support.assert_true((public.list_employees('20000000-0000-4000-8000-000000000001','%')->>'total')::int=0,'search wildcard is plain text');
select test_support.assert_true((select count(*) from public.audit_events where action in ('employee.created','employee.updated'))=2,'writes audited once');
select test_support.expect_error('delete from public.audit_events','42501','client cannot delete audit');
select public.prepare_employee_invitation('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002','invitee@example.test','employee','60000000-0000-4000-8000-000000000001');
select public.prepare_employee_invitation('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002','invitee@example.test','employee','60000000-0000-4000-8000-000000000001');
select test_support.assert_true((select count(*) from public.employee_invitations)=1,'invitation preparation retry is idempotent');
select public.prepare_employee_invitation('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002','invitee@example.test','employee',gen_random_uuid());
select test_support.assert_true((select count(*) from public.employee_invitations)=1,'reopened dialog reuses identical pending invitation');
select test_support.expect_error($q$select public.prepare_employee_invitation('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002','invitee@example.test','admin',gen_random_uuid())$q$,'22023','retry cannot silently escalate invitation role');
reset role;

select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000005',true);
set local role authenticated;
select test_support.expect_error('select public.accept_my_invitations()','42501','unverified recipient cannot activate');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000007',true);
set local role authenticated;
select test_support.assert_true((public.accept_my_invitations()->>'accepted')::int=0,'different verified email cannot accept invitation');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000006',true);
set local role authenticated;
select test_support.assert_true((public.accept_my_invitations()->>'accepted')::int=1,'verified intended recipient activates');
select test_support.assert_true((public.accept_my_invitations()->>'accepted')::int=0,'invitation replay cannot duplicate membership');
select test_support.assert_true((public.get_my_memberships()->0->>'role')='employee','recipient role comes from administrator');
select test_support.assert_true((public.get_my_memberships()->0->>'must_set_password')::boolean,'new invited account must set password');
select test_support.expect_error('select public.complete_invited_password_setup()','42501','cannot clear setup without Auth password');
select test_support.assert_true((select count(*) from public.employees)=1,'invited employee sees only linked profile');
reset role;
update auth.users set encrypted_password='new-test-hash' where id='10000000-0000-4000-8000-000000000006';
set local role authenticated;
select public.complete_invited_password_setup();
select test_support.assert_true(not (public.get_my_memberships()->0->>'must_set_password')::boolean,'successful password setup clears private flag');
reset role;

select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.deactivate_employee('50000000-0000-4000-8000-000000000001',1,gen_random_uuid());
select test_support.assert_true((select status from public.company_memberships where id='30000000-0000-4000-8000-000000000003')='disabled','employee deactivation disables login access atomically');
select test_support.assert_true((select status from public.employees where id='50000000-0000-4000-8000-000000000001')='inactive','employee history retained inactive');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select test_support.assert_true((select count(*) from public.employees)=0,'disabled membership denies stale JWT immediately');
select test_support.assert_true(public.get_my_memberships()='[]'::jsonb,'disabled membership cannot restore role shell');
reset role;

select test_support.expect_error($q$insert into public.employees(company_id,branch_id,employee_code,full_name,hire_date) values('20000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000002','BADFK','Cross Company','2026-01-01')$q$,'23503','composite foreign key protects even privileged writes');
select test_support.expect_error('delete from public.audit_events','42501','audit trigger protects privileged accidental mutation');
select 'PASS: Phase 1 PostgreSQL role isolation, scoped reads, private fields, transactional writes, optimistic versions, idempotency, invitations, password setup, deactivation and audit assertions.' as result;
rollback;
