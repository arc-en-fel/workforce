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



-- Synthetic identities only; no app-supplied employee IDs or timestamps.
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.save_attendance_policy('20000000-0000-4000-8000-000000000001',480,1440,false,100,0,gen_random_uuid());
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select test_support.expect_error($q$select public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','in','Policy disabled',gen_random_uuid())$q$,'42501','manual disabled by default');
select test_support.expect_error($q$select public.save_manual_attendance_policy('20000000-0000-4000-8000-000000000001',true,1,gen_random_uuid())$q$,'42501','Employee cannot enable policy');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.save_manual_attendance_policy('20000000-0000-4000-8000-000000000001',true,1,gen_random_uuid());
reset role;
-- Policy administration is tenant-scoped, versioned, replay-safe, and does
-- not reset the independent GPS policy or bypass the mandatory Admin review.
savepoint policy_review;
set local role authenticated;
select set_config('test.policy_save',public.save_manual_attendance_policy('20000000-0000-4000-8000-000000000001',true,2,'60000000-0000-4000-8000-000000000081')::text,true);
select test_support.assert_true(public.save_manual_attendance_policy('20000000-0000-4000-8000-000000000001',true,2,'60000000-0000-4000-8000-000000000081')=current_setting('test.policy_save')::jsonb,'policy exact replay');
select test_support.assert_true((select row_version=3 from public.attendance_policies),'policy retry does not increment version');
select test_support.expect_error($q$select public.save_manual_attendance_policy('20000000-0000-4000-8000-000000000001',false,2,'60000000-0000-4000-8000-000000000081')$q$,'22023','changed policy retry rejected');
select test_support.expect_error($q$select public.save_manual_attendance_policy('20000000-0000-4000-8000-000000000001',false,2,gen_random_uuid())$q$,'40001','stale policy rejected');
select public.save_attendance_policy('20000000-0000-4000-8000-000000000001',420,1440,true,50,3,gen_random_uuid());
select test_support.assert_true((select manual_enabled from public.attendance_policies),'GPS policy save preserves manual permission');
select set_config('test.gps_policy',(select (to_jsonb(p)-array['manual_enabled','row_version','updated_at','updated_by'])::text from public.attendance_policies p),true);
select public.save_manual_attendance_policy('20000000-0000-4000-8000-000000000001',false,4,gen_random_uuid());
select test_support.assert_true((select to_jsonb(p)-array['manual_enabled','row_version','updated_at','updated_by'] from public.attendance_policies p)=current_setting('test.gps_policy')::jsonb,'manual policy save preserves GPS and shift');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select test_support.expect_error($q$select public.save_manual_attendance_policy('20000000-0000-4000-8000-000000000001',true,5,gen_random_uuid())$q$,'42501','Manager cannot configure manual policy');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);
set local role authenticated;
select test_support.expect_error($q$select public.save_manual_attendance_policy('20000000-0000-4000-8000-000000000001',true,5,gen_random_uuid())$q$,'42501','foreign Admin cannot configure manual policy');
reset role;
rollback to policy_review;
savepoint pristine;
set local role anon;
select test_support.expect_error($q$select public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','in','Test reason',gen_random_uuid())$q$,'42501','anonymous denied');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select test_support.expect_error($q$select public.manual_punch_attendance('20000000-0000-4000-8000-000000000002','in','Test reason',gen_random_uuid())$q$,'42501','cross company denied');
select test_support.expect_error($q$select public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','out','Test reason',gen_random_uuid())$q$,'22023','out without in denied');
select test_support.expect_error($q$select public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','in','',gen_random_uuid())$q$,'22023','reason required');
select set_config('test.in',public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','in','Synthetic manual check in','60000000-0000-4000-8000-000000000001')::text,true);
select test_support.assert_true(public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','in','Synthetic manual check in','60000000-0000-4000-8000-000000000001')=current_setting('test.in')::jsonb,'in replay stable');
select test_support.assert_true((select count(*)=1 from public.attendance_manual_sessions),'one manual session');
select test_support.assert_true((select status='unmarked' and effective_in is null and effective_out is null from public.attendance_records),'in not effective attendance');
select test_support.assert_true((select punch_in_at<=clock_timestamp() and punch_in_at>=statement_timestamp() from public.attendance_manual_sessions),'server timestamp');
select test_support.assert_true(public.get_my_attendance('20000000-0000-4000-8000-000000000001')->'manual_session'->>'closed_at' is null,'open session returned');
select test_support.expect_error($q$select public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','in','Duplicate request',gen_random_uuid())$q$,'22023','duplicate in rejected');
select test_support.expect_error($q$select public.punch_attendance('20000000-0000-4000-8000-000000000001','in',19,72,10,gen_random_uuid())$q$,'22023','manual session blocks GPS');
select test_support.expect_error($q$update public.attendance_manual_sessions set punch_in_at=now()$q$,'42501','direct mutation denied');
reset role;
savepoint locked_manual;
update public.attendance_records set locked_at=now();
set local role authenticated;
select test_support.expect_error($q$select public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','out','Locked test',gen_random_uuid())$q$,'42501','locked checkout denied');
select test_support.expect_error($q$select public.cancel_manual_check_in('20000000-0000-4000-8000-000000000001','Locked test',gen_random_uuid())$q$,'42501','locked cancellation denied');
reset role;
rollback to locked_manual;
set local role authenticated;
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.save_manual_attendance_policy('20000000-0000-4000-8000-000000000001',false,2,gen_random_uuid());
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select set_config('test.out',public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','out','Synthetic manual check out','60000000-0000-4000-8000-000000000002')::text,true);
select test_support.assert_true(public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','out','Synthetic manual check out','60000000-0000-4000-8000-000000000002')=current_setting('test.out')::jsonb,'out replay stable');
select test_support.assert_true((select count(*)=1 from public.attendance_requests where kind='manual_session' and status='pending'),'one pending pair');
select test_support.assert_true((select status='unmarked' and effective_in is null and effective_out is null from public.attendance_records),'out awaits approval');
select test_support.assert_true((select count(*)=0 from public.attendance_gps_events),'no GPS evidence invented');
select set_config('test.request',current_setting('test.out')::jsonb->'manual_session'->>'request_id',true);
select test_support.expect_error($q$select public.decide_attendance_request(current_setting('test.request')::uuid,true,'Self review',gen_random_uuid())$q$,'42501','employee self approval denied');
reset role;
select test_support.expect_error($q$update public.attendance_manual_sessions set punch_in_at=clock_timestamp()-interval '1 hour'$q$,'42501','owner cannot rewrite evidence');
select test_support.expect_error($q$delete from public.attendance_manual_sessions$q$,'42501','owner cannot delete evidence');
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);
set local role authenticated;
select test_support.assert_true((select count(*)=0 from public.attendance_manual_sessions),'other tenant evidence hidden');
select test_support.expect_error($q$select public.decide_attendance_request(current_setting('test.request')::uuid,true,'Other tenant',gen_random_uuid())$q$,'42501','other company review denied');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select test_support.assert_true((public.list_attendance_requests('20000000-0000-4000-8000-000000000001')->0->>'can_review')='false','assigned Manager cannot approve manual request');
select test_support.expect_error($q$select public.decide_attendance_request(current_setting('test.request')::uuid,true,'Manager review',gen_random_uuid())$q$,'42501','Admin approval mandatory');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
savepoint pending_pair;
select public.decide_attendance_request(current_setting('test.request')::uuid,false,'Unverified manual entry',gen_random_uuid());
select test_support.assert_true((select status='unmarked' and effective_in is null from public.attendance_records),'rejection never applies time');
select test_support.assert_true((select punch_out_at is not null from public.attendance_manual_sessions),'rejection preserves evidence');
rollback to pending_pair;
select public.decide_attendance_request(current_setting('test.request')::uuid,true,'Admin verified manual pair','60000000-0000-4000-8000-000000000003');
select public.decide_attendance_request(current_setting('test.request')::uuid,true,'Admin verified manual pair','60000000-0000-4000-8000-000000000003');
select test_support.assert_true((select count(*)=1 from public.attendance_approvals),'one immutable approval after replay');
select test_support.assert_true((select r.status='present' and r.effective_in=m.punch_in_at and r.effective_out=m.punch_out_at from public.attendance_records r join public.attendance_manual_sessions m on m.record_id=r.id),'approval uses original server instants');
select test_support.expect_error($q$select public.mark_attendance('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',(now() at time zone 'Asia/Kolkata')::date,'absent','Cannot overwrite evidence',2,gen_random_uuid())$q$,'22023','Admin must correct manual evidence');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select set_config('test.correction',public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',(now() at time zone 'Asia/Kolkata')::date,'half_day',null,null,'Correct manual classification',2,gen_random_uuid())->>'id',true);
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select test_support.expect_error($q$select public.decide_attendance_request(current_setting('test.correction')::uuid,true,'Manager correction',gen_random_uuid())$q$,'42501','manual corrections also need Admin');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.decide_attendance_request(current_setting('test.correction')::uuid,true,'Admin verified correction',gen_random_uuid());
select test_support.assert_true((select status='half_day' from public.attendance_records),'correction applied');
select test_support.assert_true((select to_jsonb(m) from public.attendance_manual_sessions m)=current_setting('test.out')::jsonb->'manual_session','original manual evidence unchanged');
reset role;
rollback to pristine;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','in','Accidental check in',gen_random_uuid());
select public.cancel_manual_check_in('20000000-0000-4000-8000-000000000001','Cancel accidental check in','60000000-0000-4000-8000-000000000004');
select public.cancel_manual_check_in('20000000-0000-4000-8000-000000000001','Cancel accidental check in','60000000-0000-4000-8000-000000000004');
select test_support.assert_true((select closed_at is not null and punch_out_at is null from public.attendance_manual_sessions),'cancel preserves in and closes only operation');
select test_support.assert_true((select count(*)=0 from public.attendance_requests),'cancel did not request attendance');
select test_support.assert_true((select status='unmarked' from public.attendance_records),'cancel did not mark attendance');
reset role;
rollback to pristine;
savepoint inactive_employee;
update public.employees set status='inactive',end_date=current_date where id='50000000-0000-4000-8000-000000000001';
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select test_support.expect_error($q$select public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','in','Inactive employee',gen_random_uuid())$q$,'42501','inactive employee denied');
reset role;
rollback to inactive_employee;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select test_support.expect_error($q$select public.manual_punch_attendance('20000000-0000-4000-8000-000000000001','in','Admin cannot punch on behalf',gen_random_uuid())$q$,'42501','unlinked Admin cannot punch');
reset role;
rollback;
