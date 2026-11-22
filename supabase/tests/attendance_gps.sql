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
select public.save_attendance_policy('20000000-0000-4000-8000-000000000001',480,1440,true,100,0,gen_random_uuid());
select public.save_attendance_workplace('20000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001',19.0,72.0,150,true,0,gen_random_uuid());
select test_support.expect_error($q$select public.punch_attendance('20000000-0000-4000-8000-000000000001','in',19,72,10,gen_random_uuid())$q$,'42501','unlinked Admin cannot punch employee');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select test_support.expect_error($q$select public.punch_attendance('20000000-0000-4000-8000-000000000002','in',19,72,10,gen_random_uuid())$q$,'42501','cross tenant punch denied');
select test_support.expect_error($q$select public.punch_attendance('20000000-0000-4000-8000-000000000001','out',19,72,10,gen_random_uuid())$q$,'22023','out before in denied');
select test_support.expect_error($q$select public.punch_attendance('20000000-0000-4000-8000-000000000001','in',91,72,10,gen_random_uuid())$q$,'22023','invalid coordinate denied');
select test_support.expect_error($q$select public.punch_attendance('20000000-0000-4000-8000-000000000001','in','NaN',72,10,gen_random_uuid())$q$,'22023','NaN coordinate denied');
select test_support.expect_error($q$select app_private.apply_attendance_gps(gen_random_uuid(),gen_random_uuid())$q$,'42501','private apply unavailable');
select set_config('test.gps_result',public.punch_attendance('20000000-0000-4000-8000-000000000001','in',19,72,10,'60000000-0000-4000-8000-000000000010')::text,true);
select test_support.assert_true(public.punch_attendance('20000000-0000-4000-8000-000000000001','in',19,72,10,'60000000-0000-4000-8000-000000000010')=current_setting('test.gps_result')::jsonb,'GPS retry identical receipt');
select test_support.assert_true((select count(*) from public.attendance_gps_events)=1,'one event after retry');
select test_support.assert_true((select occurred_at between statement_timestamp()-interval '5 seconds' and clock_timestamp() from public.attendance_gps_events),'server time');
select test_support.assert_true(public.get_my_attendance('20000000-0000-4000-8000-000000000001')->>'open_session'='true','own open session');
select test_support.expect_error($q$select public.punch_attendance('20000000-0000-4000-8000-000000000001','in',19,72,10,gen_random_uuid())$q$,'22023','duplicate in denied');
select set_config('test.exception',public.punch_attendance('20000000-0000-4000-8000-000000000001','out',20,72,350,'60000000-0000-4000-8000-000000000011')->>'request_id',true);
select test_support.assert_true((select effective_out is null from public.attendance_records),'exception does not silently apply');
select test_support.assert_true((select exception_reason='Outside workplace and low location accuracy' from public.attendance_gps_events where kind='out'),'exception evidence');
select test_support.expect_error($q$select public.punch_attendance('20000000-0000-4000-8000-000000000001','out',19,72,10,gen_random_uuid())$q$,'22023','pending blocks conflicting punch');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);
set local role authenticated;
select test_support.assert_true((select count(*) from public.attendance_gps_events)=0,'cross company evidence hidden');
select test_support.expect_error($q$select public.decide_attendance_request(current_setting('test.exception')::uuid,true,'Reviewed location',gen_random_uuid())$q$,'42501','cross tenant approval denied');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select public.decide_attendance_request(current_setting('test.exception')::uuid,true,'Approved off-site exit',gen_random_uuid());
select test_support.assert_true((select effective_out=(select occurred_at from public.attendance_gps_events where kind='out') from public.attendance_records),'approval uses original captured time');
select test_support.assert_true((select punch_out_at=effective_out from public.attendance_sessions s join public.attendance_records r on r.id=s.record_id),'session records same instant');
reset role;
select test_support.expect_error($q$update public.attendance_gps_events set latitude=0 where company_id='20000000-0000-4000-8000-000000000001'$q$,'42501','immutable evidence even owner');
select test_support.expect_error($q$delete from public.attendance_approvals where company_id='20000000-0000-4000-8000-000000000001'$q$,'42501','immutable decisions even owner');
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select set_config('test.correction',public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',
 (public.get_my_attendance('20000000-0000-4000-8000-000000000001')->'record'->>'work_date')::date,'half_day',null,null,'Correct day classification',3,gen_random_uuid())->>'id',true);
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.decide_attendance_request(current_setting('test.correction')::uuid,true,'Verified classification',gen_random_uuid());
select test_support.assert_true((select status='half_day' from public.attendance_records),'correction changes effective day');
select test_support.assert_true((select punch_in_at is not null and punch_out_at is not null from public.attendance_sessions),'original session preserved');
select test_support.assert_true((select count(*) from public.attendance_gps_events)=2,'original GPS evidence preserved');
reset role;
update public.employees set status='inactive',end_date=current_date where id='50000000-0000-4000-8000-000000000001';
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select test_support.expect_error($q$select public.punch_attendance('20000000-0000-4000-8000-000000000001','in',19,72,10,gen_random_uuid())$q$,'42501','inactive employee denied');
reset role;
rollback;

