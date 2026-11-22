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


select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select test_support.assert_true((public.list_attendance_day('20000000-0000-4000-8000-000000000001','2026-10-01')->'summary'->>'unmarked')::int=2,'unmarked is not absent');
select test_support.assert_true((public.list_attendance_day('20000000-0000-4000-8000-000000000001','2026-10-01')->'summary'->>'absent')::int=0,'no fabricated absence');
select test_support.assert_true(public.list_attendance_day('20000000-0000-4000-8000-000000000001','2026-10-01')->'summary'->'leave'='null'::jsonb,'leave not invented');
select test_support.expect_error($q$select public.get_attendance_settings('20000000-0000-4000-8000-000000000002')$q$,'42501','cross tenant settings');
select test_support.expect_error($q$insert into public.attendance_records(company_id) values(gen_random_uuid())$q$,'42501','direct writes denied');
select test_support.expect_error($q$select public.mark_attendance('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000003','2026-10-01','present','Valid reason',0,gen_random_uuid())$q$,'42501','cross tenant marking');
select test_support.expect_error($q$select public.mark_attendance('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2099-10-01','present','Valid reason',0,gen_random_uuid())$q$,'22023','future denied');
select test_support.expect_error($q$select public.mark_attendance('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2025-10-01','present','Valid reason',0,gen_random_uuid())$q$,'22023','before hire denied');
select public.mark_attendance('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01','present','Verified manual attendance',0,'60000000-0000-4000-8000-000000000001');
select public.mark_attendance('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01','present','Verified manual attendance',0,'60000000-0000-4000-8000-000000000001');
select test_support.assert_true((select count(*) from public.attendance_records)=1,'safe retry unique day');
select test_support.assert_true((select count(*) from public.audit_events where action='attendance.marked')=1,'safe retry one audit');
select test_support.assert_true((select effective_in is null and effective_out is null from public.attendance_records),'manual mark no invented hours');
select test_support.expect_error($q$select public.mark_attendance('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01','absent','Verified manual attendance',0,'60000000-0000-4000-8000-000000000001')$q$,'22023','changed retry rejected');
select test_support.expect_error($q$select public.mark_attendance('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01','absent','Valid reason',1,gen_random_uuid())$q$,'40001','stale version denied');
select public.save_attendance_policy('20000000-0000-4000-8000-000000000001',480,1440,false,100,0,gen_random_uuid());
select test_support.assert_true(public.get_attendance_settings('20000000-0000-4000-8000-000000000001')->'policy'->>'expected_minutes'='480','policy persisted');
reset role;

select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select test_support.assert_true((public.list_attendance_day('20000000-0000-4000-8000-000000000001','2026-10-01')->>'total')::int=1,'employee only self');
select test_support.expect_error($q$select public.mark_attendance('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01','present','Valid reason',2,gen_random_uuid())$q$,'42501','employee manual mark denied');
select test_support.expect_error($q$select public.get_attendance_history('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002','2026-10-01','2026-10-02')$q$,'42501','employee other history denied');
select test_support.expect_error($q$select public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01','present','2026-10-01 09:00',null,'Forgot check out',2,gen_random_uuid())$q$,'22023','paired timestamps required');
select set_config('test.request',(public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01','present','2026-10-01 22:00','2026-10-02 06:30','Overnight shift correction',2,'60000000-0000-4000-8000-000000000002')->>'id'),true);
select test_support.assert_true((select effective_in is null from public.attendance_records),'request does not apply before approval');
select test_support.expect_error($q$select public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01','absent',null,null,'Duplicate pending',2,gen_random_uuid())$q$,'22023','one pending request');
select test_support.expect_error($q$select public.decide_attendance_request(current_setting('test.request')::uuid,true,'Reviewed',gen_random_uuid())$q$,'42501','employee cannot approve');
reset role;

select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select test_support.assert_true(jsonb_array_length(public.list_attendance_requests('20000000-0000-4000-8000-000000000001'))=1,'assigned manager review queue');
select test_support.expect_error($q$select public.save_attendance_policy('20000000-0000-4000-8000-000000000001',480,1440,true,100,1,gen_random_uuid())$q$,'42501','manager cannot edit policy');
select public.decide_attendance_request(current_setting('test.request')::uuid,true,'Checked overnight work','60000000-0000-4000-8000-000000000003');
select public.decide_attendance_request(current_setting('test.request')::uuid,true,'Checked overnight work','60000000-0000-4000-8000-000000000003');
select test_support.assert_true((select count(*) from public.attendance_approvals)=1,'one decision on retry');
select test_support.assert_true((public.get_attendance_detail('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01')->'record'->>'worked_minutes')::int=510,'overnight UTC elapsed');
select test_support.assert_true((public.list_attendance_day('20000000-0000-4000-8000-000000000001','2026-10-01')->'summary'->>'overtime_minutes')::int=30,'overtime duration only');
select test_support.assert_true((public.get_attendance_detail('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01')->'record'->>'punch_in_local')='2026-10-01 22:00','company timezone preserved');
select set_config('test.request2',(public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01','half_day',null,null,'Manager proposal for review',3,gen_random_uuid())->>'id'),true);
select test_support.expect_error($q$select public.decide_attendance_request(current_setting('test.request2')::uuid,true,'Self review',gen_random_uuid())$q$,'42501','manager self approval denied');
select public.cancel_attendance_request(current_setting('test.request2')::uuid,gen_random_uuid());
select test_support.assert_true((select status from public.attendance_requests where id=current_setting('test.request2')::uuid)='cancelled','own pending cancel');
reset role;

-- Explicitly simulate finalized downstream attendance in the isolated fixture.
update public.attendance_records set locked_at=now() where company_id='20000000-0000-4000-8000-000000000001';
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select test_support.expect_error($q$select public.mark_attendance('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01','absent','Locked change',3,gen_random_uuid())$q$,'42501','finalized day immutable');
reset role;
set local role anon;
select test_support.expect_error($q$select public.list_attendance_day('20000000-0000-4000-8000-000000000001')$q$,'42501','anonymous denied');
reset role;
rollback;

