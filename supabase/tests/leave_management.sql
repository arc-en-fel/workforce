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




update public.employees set hire_date='2000-01-01';
create function test_support.expect_message(statement text,expected_message text) returns void language plpgsql as $$
begin
 begin execute statement;exception when others then
 if sqlerrm=expected_message then return;end if;
 raise exception 'Expected %, got %: %',expected_message,sqlstate,sqlerrm;end;
 raise exception 'Expected error % but operation succeeded',expected_message;
end $$;
grant execute on function test_support.expect_message(text,text) to authenticated,anon;
select set_config('test.year',(extract(year from (now() at time zone 'Asia/Kolkata'))::int+1)::text,true);
select set_config('test.day',(make_date(current_setting('test.year')::int,1,8)+((8-extract(dow from make_date(current_setting('test.year')::int,1,8))::int)%7))::text,true);
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.save_work_calendar('20000000-0000-4000-8000-000000000001',array[0,6],0,gen_random_uuid());
select public.save_company_holiday('20000000-0000-4000-8000-000000000001',current_setting('test.day')::date+1,'Synthetic holiday',0,false,gen_random_uuid());
select set_config('test.policy_values',jsonb_build_object('code','TEST_PAID','name','Synthetic paid leave','effective_from','2020-01-01','effective_to','2099-12-31','paid',true,'balance_required',true,'allow_negative',false,'annual_entitlement',20,'accrual_frequency','monthly','carry_forward_limit',4,'maximum_balance',24,'expiry_days',null,'minimum_service_days',0,'minimum_notice_days',0,'document_required',false,'half_day_allowed',true,'approval_route','manager_admin','admin_override_allowed',false,'count_weekly_offs',false,'count_holidays',false)::text,true);
select set_config('test.policy',public.create_leave_policy('20000000-0000-4000-8000-000000000001',current_setting('test.policy_values')::jsonb,gen_random_uuid())->>'id',true);
select set_config('test.account',public.create_leave_account('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.policy')::uuid,make_date(current_setting('test.year')::int,1,1),gen_random_uuid())->>'id',true);
select public.adjust_leave_balance(current_setting('test.account')::uuid,10,'opening','Synthetic starting balance',gen_random_uuid());
reset role;

set local role anon;
select test_support.expect_error($q$select public.get_leave_workspace('20000000-0000-4000-8000-000000000001',current_date,current_date+30)$q$,'42501','anonymous leave denied');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);
set local role authenticated;
select test_support.expect_error($q$select public.preview_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.account')::uuid,current_setting('test.day')::date,current_setting('test.day')::date,'full')$q$,'42501','foreign Admin cannot preview another company');
select test_support.assert_true((select count(*)=0 from public.leave_accounts),'foreign tenant accounts hidden');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select test_support.expect_error($q$select public.adjust_leave_balance(current_setting('test.account')::uuid,10,'adjustment','Forbidden balance change',gen_random_uuid())$q$,'42501','Employee cannot change balance');
select test_support.expect_error($q$update public.leave_ledger set balance_delta=100$q$,'42501','direct ledger writes denied');
select test_support.expect_message($q$select public.preview_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.account')::uuid,current_setting('test.day')::date+2,current_setting('test.day')::date,'full')$q$,'INVALID_LEAVE_DATES_OR_HALF_DAY');
select test_support.expect_message($q$select public.preview_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.account')::uuid,current_setting('test.day')::date,current_setting('test.day')::date+2,'am')$q$,'INVALID_LEAVE_DATES_OR_HALF_DAY');
select test_support.expect_message($q$select public.preview_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.account')::uuid,current_setting('test.day')::date,current_setting('test.day')::date+30,'full')$q$,'INSUFFICIENT_LEAVE_BALANCE');
select test_support.assert_true((public.preview_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.account')::uuid,current_setting('test.day')::date,current_setting('test.day')::date+2,'full')->>'units')::numeric=2,'holiday excluded from duration');
select set_config('test.request',public.submit_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.account')::uuid,current_setting('test.day')::date,current_setting('test.day')::date,'full','Synthetic leave application',null,'60000000-0000-4000-8000-000000000111')::text,true);
select test_support.assert_true(public.submit_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.account')::uuid,current_setting('test.day')::date,current_setting('test.day')::date,'full','Synthetic leave application',null,'60000000-0000-4000-8000-000000000111')=current_setting('test.request')::jsonb,'submit retry returns same request');
select test_support.assert_true((app_private.leave_balance(current_setting('test.account')::uuid)->>'available')::numeric=9,'pending leave reserves one day');
select test_support.assert_true((app_private.leave_balance(current_setting('test.account')::uuid)->>'used')::numeric=0,'pending is not consumed');
select test_support.expect_message($q$select public.submit_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.account')::uuid,current_setting('test.day')::date,current_setting('test.day')::date,'am','Overlapping half leave',null,gen_random_uuid())$q$,'LEAVE_OVERLAP');
select test_support.expect_error($q$select public.decide_leave_request((current_setting('test.request')::jsonb->>'id')::uuid,true,'Self review',1,false,gen_random_uuid())$q$,'42501','self approval denied');
reset role;
savepoint revoke_assignment;
update public.manager_assignments set ended_at=now() where employee_id='50000000-0000-4000-8000-000000000001';
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select test_support.expect_error($q$select public.decide_leave_request((current_setting('test.request')::jsonb->>'id')::uuid,true,'Out of scope',1,false,gen_random_uuid())$q$,'42501','Manager reassignment immediately revokes review');
reset role;rollback to revoke_assignment;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select test_support.expect_message($q$select public.decide_leave_request((current_setting('test.request')::jsonb->>'id')::uuid,true,'Skip Manager step',1,false,gen_random_uuid())$q$,'LEAVE_APPROVAL_LEVEL_REQUIRED');
select test_support.expect_message($q$select public.decide_leave_request((current_setting('test.request')::jsonb->>'id')::uuid,true,'Override without policy',1,true,gen_random_uuid())$q$,'LEAVE_OVERRIDE_FORBIDDEN');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select public.decide_leave_request((current_setting('test.request')::jsonb->>'id')::uuid,true,'Manager checked coverage',1,false,'60000000-0000-4000-8000-000000000112');
select public.decide_leave_request((current_setting('test.request')::jsonb->>'id')::uuid,true,'Manager checked coverage',1,false,'60000000-0000-4000-8000-000000000112');
select test_support.assert_true((select status='pending' and current_step=2 from public.leave_requests),'first approval stays pending');
select test_support.assert_true((select count(*)=1 from public.leave_decisions),'first-step retry has one decision');
select test_support.expect_message($q$select public.decide_leave_request((current_setting('test.request')::jsonb->>'id')::uuid,true,'Manager cannot finish Admin step',2,false,gen_random_uuid())$q$,'LEAVE_APPROVAL_LEVEL_REQUIRED');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.decide_leave_request((current_setting('test.request')::jsonb->>'id')::uuid,true,'Admin checked policy',2,false,'60000000-0000-4000-8000-000000000113');
select public.decide_leave_request((current_setting('test.request')::jsonb->>'id')::uuid,true,'Admin checked policy',2,false,'60000000-0000-4000-8000-000000000113');
select test_support.assert_true((app_private.leave_balance(current_setting('test.account')::uuid)->>'balance')::numeric=9 and (app_private.leave_balance(current_setting('test.account')::uuid)->>'reserved')::numeric=0,'final approval consumes reservation exactly once');
select test_support.assert_true(public.get_effective_work_day('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.day')::date)->>'effective_status'='paid_leave','approved leave overlays effective day');
select test_support.assert_true((select count(*)=0 from public.attendance_records),'leave did not fabricate attendance or GPS');
reset role;
select test_support.expect_message($q$insert into public.attendance_records(company_id,employee_id,work_date,timezone,status,expected_minutes,max_session_minutes,updated_by) values('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.day')::date,'Asia/Kolkata','present',480,1440,'30000000-0000-4000-8000-000000000001')$q$,'LEAVE_ATTENDANCE_CONFLICT');
select test_support.expect_error($q$update public.leave_ledger set balance_delta=99$q$,'42501','ledger is immutable even for database owner');
select test_support.expect_error($q$update public.leave_requests set units=2$q$,'42501','request evidence immutable');
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select public.cancel_leave_request((current_setting('test.request')::jsonb->>'id')::uuid,'Changed travel plans',3,'60000000-0000-4000-8000-000000000114');
select public.cancel_leave_request((current_setting('test.request')::jsonb->>'id')::uuid,'Changed travel plans',3,'60000000-0000-4000-8000-000000000114');
select test_support.assert_true((app_private.leave_balance(current_setting('test.account')::uuid)->>'balance')::numeric=10,'approved cancellation reverses consumption once');
select test_support.assert_true(public.get_effective_work_day('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.day')::date)->>'effective_status'='unmarked','cancel removes overlay without changing raw day');
select set_config('test.rejected',public.submit_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.account')::uuid,current_setting('test.day')::date,current_setting('test.day')::date,'full','New request after cancellation',null,gen_random_uuid())->>'id',true);
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select public.decide_leave_request(current_setting('test.rejected')::uuid,false,'Coverage unavailable',1,false,gen_random_uuid());
select test_support.assert_true((app_private.leave_balance(current_setting('test.account')::uuid)->>'available')::numeric=10,'rejection releases reservation');
select test_support.assert_true(jsonb_array_length(public.get_leave_workspace('20000000-0000-4000-8000-000000000001',current_setting('test.day')::date,current_setting('test.day')::date+10)->'requests')=2,'scoped request history reads cancelled/rejected');
reset role;
-- Two nonoverlapping half-day slots can coexist; full-day overlap cannot.
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select set_config('test.am',public.submit_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.account')::uuid,current_setting('test.day')::date+2,current_setting('test.day')::date+2,'am','Half-day morning request',null,gen_random_uuid())->>'id',true);
select set_config('test.pm',public.submit_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.account')::uuid,current_setting('test.day')::date+2,current_setting('test.day')::date+2,'pm','Half-day afternoon request',null,gen_random_uuid())->>'id',true);
select test_support.assert_true((app_private.leave_balance(current_setting('test.account')::uuid)->>'reserved')::numeric=1,'two halves reserve one day');
select test_support.expect_message($q$select public.submit_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.account')::uuid,current_setting('test.day')::date+2,current_setting('test.day')::date+2,'full','Duplicate full day',null,gen_random_uuid())$q$,'LEAVE_OVERLAP');
select public.cancel_leave_request(current_setting('test.am')::uuid,'Cancel morning only',1,gen_random_uuid());
select test_support.assert_true((app_private.leave_balance(current_setting('test.account')::uuid)->>'reserved')::numeric=0.5,'pending cancellation releases half only');
reset role;
savepoint inactive_review;
update public.employees set status='inactive',end_date=current_date where id='50000000-0000-4000-8000-000000000001';
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select test_support.expect_message($q$select public.decide_leave_request(current_setting('test.pm')::uuid,true,'Employee has left',1,false,gen_random_uuid())$q$,'LEAVE_INELIGIBLE');
reset role;rollback to inactive_review;
-- Accrual is exact, capped and independent of retry keys. No scheduler is implied.
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select set_config('test.old_account',public.create_leave_account('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.policy')::uuid,make_date(current_setting('test.year')::int-2,1,1),gen_random_uuid())->>'id',true);
select set_config('test.next_account',public.create_leave_account('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.policy')::uuid,make_date(current_setting('test.year')::int-1,1,1),gen_random_uuid())->>'id',true);
select public.accrue_leave_account(current_setting('test.old_account')::uuid,make_date(current_setting('test.year')::int-2,12,31),gen_random_uuid());
select public.accrue_leave_account(current_setting('test.old_account')::uuid,make_date(current_setting('test.year')::int-2,12,31),gen_random_uuid());
select test_support.assert_true((app_private.leave_balance(current_setting('test.old_account')::uuid)->>'balance')::numeric=20,'twelve monthly accruals equal exact entitlement');
select test_support.assert_true((select count(*)=12 from public.leave_ledger where account_id=current_setting('test.old_account')::uuid),'new retry key does not duplicate accrual');
select public.carry_leave_balance(current_setting('test.old_account')::uuid,current_setting('test.next_account')::uuid,'Synthetic annual carry forward',gen_random_uuid());
select test_support.assert_true((app_private.leave_balance(current_setting('test.old_account')::uuid)->>'balance')::numeric=16 and (app_private.leave_balance(current_setting('test.next_account')::uuid)->>'balance')::numeric=4,'carry preserves total and honors cap');
select test_support.expect_message($q$select public.carry_leave_balance(current_setting('test.old_account')::uuid,current_setting('test.next_account')::uuid,'Duplicate carry attempt',gen_random_uuid())$q$,'CARRY_FORWARD_UNAVAILABLE');
-- Unpaid leave is explicitly uncapped; no legal entitlement is assumed.
select set_config('test.unpaid_policy',public.create_leave_policy('20000000-0000-4000-8000-000000000001',current_setting('test.policy_values')::jsonb||'{"code":"TEST_UNPAID","name":"Synthetic unpaid leave","paid":false,"balance_required":false,"allow_negative":true,"annual_entitlement":0,"accrual_frequency":"none","approval_route":"admin","admin_override_allowed":true}'::jsonb,gen_random_uuid())->>'id',true);
select set_config('test.unpaid_account',public.create_leave_account('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.unpaid_policy')::uuid,make_date(current_setting('test.year')::int,1,1),gen_random_uuid())->>'id',true);
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select set_config('test.unpaid_request',public.submit_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.unpaid_account')::uuid,current_setting('test.day')::date+7,current_setting('test.day')::date+7,'full','Synthetic unpaid request',null,gen_random_uuid())->>'id',true);
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.decide_leave_request(current_setting('test.unpaid_request')::uuid,true,'Unpaid leave authorized',1,false,gen_random_uuid());
select test_support.assert_true(public.get_effective_work_day('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.day')::date+7)->>'effective_status'='unpaid_leave','unpaid classification preserved');
select test_support.assert_true((public.get_effective_work_day('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.day')::date+7)->>'payable_units')::numeric=0,'unpaid leave is not payable');
reset role;
-- Payroll locks cover dates even when no raw attendance row exists.
insert into public.workforce_period_locks(company_id,employee_id,start_date,end_date,source_id,created_by)
values('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.day')::date+7,current_setting('test.day')::date+7,gen_random_uuid(),'30000000-0000-4000-8000-000000000001');
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select test_support.expect_message($q$select public.cancel_leave_request(current_setting('test.unpaid_request')::uuid,'Cannot alter finalized inputs',2,gen_random_uuid())$q$,'PAYROLL_PERIOD_LOCKED');
reset role;

-- Final approval rejects a present day; an explicitly reviewed half day combines with leave.
insert into public.attendance_records(company_id,employee_id,work_date,timezone,status,expected_minutes,max_session_minutes,updated_by,effective_in,effective_out)
values('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.day')::date+2,'Asia/Kolkata','present',480,1440,'30000000-0000-4000-8000-000000000001',(current_setting('test.day')::date+2)::timestamp at time zone 'UTC',((current_setting('test.day')::date+2)::timestamp+interval '4 hours') at time zone 'UTC');
select set_config('test.record',(select id::text from public.attendance_records limit 1),true);
insert into public.attendance_gps_events(company_id,record_id,employee_id,actor_id,kind,occurred_at,latitude,longitude,accuracy_m,workplace_branch_id,workplace_latitude,workplace_longitude,workplace_radius_m,distance_m)
values('20000000-0000-4000-8000-000000000001',current_setting('test.record')::uuid,'50000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000003','in',current_setting('test.day')::date+2,19,72,10,'40000000-0000-4000-8000-000000000001',19,72,150,0);
select set_config('test.gps',(select jsonb_agg(to_jsonb(g))::text from public.attendance_gps_events g),true);
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);set local role authenticated;
select public.decide_leave_request(current_setting('test.pm')::uuid,true,'Manager reviewed half day',1,false,gen_random_uuid());
reset role;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);set local role authenticated;
select test_support.expect_message($q$select public.decide_leave_request(current_setting('test.pm')::uuid,true,'Conflicting present day',2,false,gen_random_uuid())$q$,'LEAVE_ATTENDANCE_CONFLICT');
reset role;
update public.attendance_records set status='half_day' where id=current_setting('test.record')::uuid;
select set_config('test.raw',(select to_jsonb(r)::text from public.attendance_records r where id=current_setting('test.record')::uuid),true);
set local role authenticated;
select public.decide_leave_request(current_setting('test.pm')::uuid,true,'Reviewed half day evidence',2,false,gen_random_uuid());
select test_support.assert_true((public.get_effective_work_day('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.day')::date+2)->>'payable_units')::numeric=1,'half work plus half paid leave equals one day');
select test_support.assert_true((select to_jsonb(r)=current_setting('test.raw')::jsonb from public.attendance_records r where id=current_setting('test.record')::uuid),'leave preserves raw attendance');
select test_support.assert_true((select jsonb_agg(to_jsonb(g))=current_setting('test.gps')::jsonb from public.attendance_gps_events g),'original GPS evidence unchanged');
reset role;
select test_support.expect_message($q$update public.attendance_records set effective_out=effective_in+interval '5 hours' where id=current_setting('test.record')::uuid$q$,'LEAVE_ATTENDANCE_CONFLICT');
-- Private document preparation, upload, proof of completion and current-scope reads.
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);set local role authenticated;
select set_config('test.doc',public.prepare_leave_attachment('20000000-0000-4000-8000-000000000001','test.pdf','application/pdf',42,gen_random_uuid())::text,true);
select test_support.expect_error($q$insert into storage.objects(bucket_id,name,metadata) values('workforce-leave-documents','arbitrary-name','{}')$q$,'42501','unprepared upload denied');
insert into storage.objects(bucket_id,name,metadata) values('workforce-leave-documents',current_setting('test.doc')::jsonb->>'object_name','{"size":42,"mimetype":"application/pdf"}');
select test_support.assert_true((select count(*)=1 from storage.objects),'uploader can read private object');
update storage.objects set metadata='{}' where name=current_setting('test.doc')::jsonb->>'object_name';
select test_support.assert_true((select metadata->>'size'='42' from storage.objects),'authenticated object overwrite forbidden');
delete from storage.objects where name=current_setting('test.doc')::jsonb->>'object_name';
select test_support.assert_true((select count(*)=1 from storage.objects),'evidence cannot be deleted by uploader');
reset role;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);set local role authenticated;
select test_support.assert_true((select count(*)=0 from storage.objects),'other tenant cannot read private document');
reset role;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);set local role authenticated;
select set_config('test.docpolicy',public.create_leave_policy('20000000-0000-4000-8000-000000000001',current_setting('test.policy_values')::jsonb||'{"code":"DOC","name":"Document required","document_required":true,"half_day_allowed":false,"approval_route":"admin"}',gen_random_uuid())->>'id',true);
select set_config('test.docaccount',public.create_leave_account('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.docpolicy')::uuid,make_date(current_setting('test.year')::int,1,1),gen_random_uuid())->>'id',true);
select public.adjust_leave_balance(current_setting('test.docaccount')::uuid,2,'opening','Document test balance',gen_random_uuid());
reset role;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);set local role authenticated;
select test_support.expect_message($q$select public.preview_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.docaccount')::uuid,current_setting('test.day')::date+14,current_setting('test.day')::date+14,'am')$q$,'INVALID_LEAVE_DATES_OR_HALF_DAY');
select test_support.expect_message($q$select public.submit_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.docaccount')::uuid,current_setting('test.day')::date+14,current_setting('test.day')::date+14,'full','Required document test',null,gen_random_uuid())$q$,'LEAVE_DOCUMENT_REQUIRED');
select public.submit_leave_request('20000000-0000-4000-8000-000000000001',current_setting('test.docaccount')::uuid,current_setting('test.day')::date+14,current_setting('test.day')::date+14,'full','Required document test',(current_setting('test.doc')::jsonb->>'id')::uuid,gen_random_uuid());
reset role;

select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);set local role authenticated;
select set_config('test.expiry_policy',public.create_leave_policy('20000000-0000-4000-8000-000000000001',current_setting('test.policy_values')::jsonb||'{"code":"EXPIRY","name":"Expiry fixture","expiry_days":0,"accrual_frequency":"none","annual_entitlement":0}',gen_random_uuid())->>'id',true);
select set_config('test.expired',public.create_leave_account('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.expiry_policy')::uuid,make_date(current_setting('test.year')::int-2,1,1),gen_random_uuid())->>'id',true);
select set_config('test.expiry_next',public.create_leave_account('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',current_setting('test.expiry_policy')::uuid,make_date(current_setting('test.year')::int-1,1,1),gen_random_uuid())->>'id',true);
select public.adjust_leave_balance(current_setting('test.expired')::uuid,5,'opening','Synthetic balance before expiry',gen_random_uuid());
select test_support.expect_message($q$select public.carry_leave_balance(current_setting('test.expired')::uuid,current_setting('test.expiry_next')::uuid,'Expired credit cannot revive',gen_random_uuid())$q$,'LEAVE_BALANCE_EXPIRED');
select public.accrue_leave_account(current_setting('test.expired')::uuid,app_private.company_today('20000000-0000-4000-8000-000000000001'),gen_random_uuid());
select public.accrue_leave_account(current_setting('test.expired')::uuid,app_private.company_today('20000000-0000-4000-8000-000000000001'),gen_random_uuid());
select test_support.assert_true((select count(*)=1 and sum(balance_delta)=-5 from public.leave_ledger where account_id=current_setting('test.expired')::uuid and kind='expiration'),'expiry posted once even with new command keys');
reset role;rollback;
