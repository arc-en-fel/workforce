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

-- Synthetic historical inputs exercise calculation; live leave commands prohibit retroactive applications.
update public.employees set hire_date='2020-10-15',end_date='2020-10-16' where id='50000000-0000-4000-8000-000000000002';
insert into public.employees(id,company_id,employee_code,full_name,hire_date,end_date) values('50000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000001','HOURLY','Hourly test employee','2020-10-20','2020-10-20');
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);set local role authenticated;
select public.save_work_calendar('20000000-0000-4000-8000-000000000001','{}',0,gen_random_uuid());
select set_config('test.policy',public.create_payroll_policy('20000000-0000-4000-8000-000000000001','{"effective_from":"2020-01-01","effective_to":"2099-12-31","monthly_divisor":"calendar_days","paid_weekly_offs":false,"paid_holidays":false,"daily_hours":8,"currency_scale":2,"rounding":"half_up","finalization_enabled":true,"statutory_reviewed":true,"separate_reviewer":false,"rules_note":"Synthetic test policy only. No statutory deductions are assumed."}',gen_random_uuid())->>'id',true);
select set_config('test.allowance',public.create_salary_component('20000000-0000-4000-8000-000000000001','ALLOW','Test allowance','earning',gen_random_uuid())->>'id',true);
select set_config('test.deduction',public.create_salary_component('20000000-0000-4000-8000-000000000001','DEDUCT','Test deduction','deduction',gen_random_uuid())->>'id',true);
select public.create_salary_agreement('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','{"effective_from":"2020-01-01","effective_to":"2020-12-31","pay_basis":"monthly","base_rate":"3100.00","reason":"Synthetic monthly agreement"}',jsonb_build_array(jsonb_build_object('component_id',current_setting('test.allowance'),'calculation','percent_base','amount',10),jsonb_build_object('component_id',current_setting('test.deduction'),'calculation','calendar_prorated','amount',310)),gen_random_uuid());
select test_support.expect_message($q$select public.create_salary_agreement('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','{"effective_from":"2020-01-01","effective_to":"2020-12-31","pay_basis":"monthly","base_rate":"1.00001","reason":"Invalid precision test"}','[]',gen_random_uuid())$q$,'FINANCIAL_PRECISION');
select test_support.expect_message($q$select public.create_salary_agreement('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','{"effective_from":"2020-10-01","effective_to":"2021-01-01","pay_basis":"monthly","base_rate":"5000","reason":"Overlap cannot replace old agreement"}','[]',gen_random_uuid())$q$,'SALARY_AGREEMENT_OVERLAP');
select public.create_salary_agreement('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002','{"effective_from":"2020-10-01","effective_to":"2020-12-31","pay_basis":"daily","base_rate":"100.1250","reason":"Synthetic daily agreement"}','[]',gen_random_uuid());
select public.create_salary_agreement('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000004','{"effective_from":"2020-10-01","effective_to":"2020-12-31","pay_basis":"hourly","base_rate":"50.1250","reason":"Synthetic hourly agreement"}','[]',gen_random_uuid());
select set_config('test.period',public.create_payroll_period('20000000-0000-4000-8000-000000000001','2020-10-01',current_setting('test.policy')::uuid,array['50000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000004']::uuid[],gen_random_uuid())->>'id',true);
select public.calculate_payroll_period(current_setting('test.period')::uuid,1,gen_random_uuid());
select test_support.assert_true((select bool_and(jsonb_array_length(blockers)>0) from public.payroll_items),'unresolved attendance blocks payroll');
select test_support.expect_message($q$select public.review_payroll_period(current_setting('test.period')::uuid,2,'Cannot approve missing attendance',false,gen_random_uuid())$q$,'PAYROLL_UNRESOLVED_INPUTS');
reset role;
insert into public.attendance_records(company_id,employee_id,work_date,timezone,status,expected_minutes,max_session_minutes,updated_by)
select '20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',d::date,'Asia/Kolkata',case extract(day from d) when 1 then 'absent' when 2 then 'half_day' when 3 then 'absent' when 4 then 'absent' when 5 then 'half_day' else 'present' end,480,1440,'30000000-0000-4000-8000-000000000001' from generate_series('2020-10-01'::date,'2020-10-31'::date,interval '1 day') d;
insert into public.attendance_records(company_id,employee_id,work_date,timezone,status,expected_minutes,max_session_minutes,updated_by)
select '20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002',d::date,'Asia/Kolkata','present',480,1440,'30000000-0000-4000-8000-000000000001' from generate_series('2020-10-15'::date,'2020-10-16'::date,interval '1 day') d;
insert into public.attendance_records(company_id,employee_id,work_date,timezone,status,expected_minutes,max_session_minutes,updated_by,effective_in,effective_out)
values('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000004','2020-10-20','Asia/Kolkata','present',480,1440,'30000000-0000-4000-8000-000000000001','2020-10-20T05:00:00Z','2020-10-20T06:30:00Z');
-- Leave reference fixture (approval workflow itself is covered in leave_management.sql).
insert into public.leave_types(id,company_id,code,name) values('70000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','PAYTEST','Payroll fixture leave');
insert into public.leave_policy_versions(id,company_id,type_id,version,effective_from,effective_to,paid,balance_required,allow_negative,annual_entitlement,accrual_frequency,carry_forward_limit,maximum_balance,minimum_service_days,minimum_notice_days,document_required,half_day_allowed,approval_route,admin_override_allowed,count_weekly_offs,count_holidays,created_by)
values('70000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000001','70000000-0000-4000-8000-000000000001',1,'2020-01-01','2020-12-31',true,true,false,20,'none',0,20,0,0,false,true,'admin',false,false,false,'30000000-0000-4000-8000-000000000001');
insert into public.leave_accounts(id,company_id,employee_id,type_id,policy_id,cycle_start,cycle_end,created_by) values('70000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','70000000-0000-4000-8000-000000000001','70000000-0000-4000-8000-000000000002','2020-01-01','2020-12-31','30000000-0000-4000-8000-000000000001');
insert into public.leave_requests(id,company_id,employee_id,account_id,start_date,end_date,day_part,units,status,reason,policy_snapshot,submitted_by)
select ('70000000-0000-4000-8000-00000000000'||n)::uuid,'20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','70000000-0000-4000-8000-000000000003',('2020-10-01'::date+n-1),('2020-10-01'::date+n-1),case when n=5 then 'pm' else 'full' end,case when n=5 then 0.5 else 1 end,'approved','Historical synthetic fixture','{}','30000000-0000-4000-8000-000000000003' from generate_series(3,5) n;
insert into public.leave_request_days(company_id,employee_id,request_id,work_date,day_part,units,paid,state) select company_id,employee_id,id,start_date,day_part,units,start_date<>'2020-10-04','approved' from public.leave_requests;
set local role authenticated;
select public.add_payroll_adjustment(current_setting('test.period')::uuid,'50000000-0000-4000-8000-000000000001','{"kind":"earning","category":"bonus","quantity":"1","unit_rate":"100.005","reason":"Explicit test rounding bonus"}',gen_random_uuid());
select public.calculate_payroll_period(current_setting('test.period')::uuid,3,gen_random_uuid());
select set_config('test.item',(select id::text from public.payroll_items where employee_id='50000000-0000-4000-8000-000000000001' and revision=2),true);
select test_support.assert_true((select gross=3235.01 and deductions=310 and net=2925.01 and blockers='[]' from public.payroll_items where id=current_setting('test.item')::uuid),'monthly proration, paid/unpaid/half leave, component rounding and net');
select test_support.assert_true((select net=200.25 from public.payroll_items where employee_id='50000000-0000-4000-8000-000000000002' and revision=2),'daily partial employment exact calculation');
select test_support.assert_true((select net=75.19 from public.payroll_items where employee_id='50000000-0000-4000-8000-000000000004' and revision=2),'hourly calculation rounds complete component once');
reset role;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);set local role authenticated;
select test_support.assert_true((select count(*)=0 from public.salary_agreements),'assigned Manager cannot read salary agreements');
select test_support.expect_message($q$select public.get_payroll_workspace('20000000-0000-4000-8000-000000000001')$q$,'PAYROLL_ACCESS_DENIED');
select test_support.expect_message($q$select public.calculate_payroll_period(current_setting('test.period')::uuid,4,gen_random_uuid())$q$,'FORBIDDEN');
reset role;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);set local role authenticated;
select test_support.assert_true((select count(*)=0 from public.payroll_items),'other company Admin cannot read salary');
reset role;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);set local role authenticated;
select test_support.assert_true((select count(*)=0 from public.payroll_items),'Employee cannot read draft payroll');
select test_support.assert_true((select count(*)=1 from public.salary_agreements),'Employee can read own agreement only');
reset role;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);set local role authenticated;
savepoint calendar_changed;
select public.save_company_holiday('20000000-0000-4000-8000-000000000001','2020-10-10','Changed calendar input',0,false,gen_random_uuid());
select test_support.expect_message($q$select public.review_payroll_period(current_setting('test.period')::uuid,4,'Review stale calculation',false,gen_random_uuid())$q$,'PAYROLL_INPUTS_CHANGED');
rollback to calendar_changed;
select public.review_payroll_period(current_setting('test.period')::uuid,4,'Reviewed all synthetic calculations',false,gen_random_uuid());
reset role;savepoint attendance_changed;update public.attendance_records set row_version=row_version+1 where employee_id='50000000-0000-4000-8000-000000000001' and work_date='2020-10-10';set local role authenticated;
select test_support.expect_message($q$select public.review_payroll_period(current_setting('test.period')::uuid,5,'Finalize changed evidence',true,gen_random_uuid())$q$,'PAYROLL_INPUTS_CHANGED');
reset role;rollback to attendance_changed;set local role authenticated;
select public.review_payroll_period(current_setting('test.period')::uuid,5,'Finalize synthetic payroll only',true,'80000000-0000-4000-8000-000000000001');
select public.review_payroll_period(current_setting('test.period')::uuid,5,'Finalize synthetic payroll only',true,'80000000-0000-4000-8000-000000000001');
select test_support.assert_true((select count(*)=3 from public.workforce_period_locks),'one lock per employee despite retry');
select test_support.expect_message($q$select public.calculate_payroll_period(current_setting('test.period')::uuid,6,gen_random_uuid())$q$,'IMMUTABLE_PAYROLL');
reset role;
select test_support.expect_message($q$update public.attendance_records set status='absent' where work_date='2020-10-10'$q$,'PAYROLL_PERIOD_LOCKED');
select test_support.expect_error($q$update public.payroll_items set net=1$q$,'42501','financial snapshots immutable');
set local role authenticated;
select set_config('test.payment',public.record_payroll_payment(current_setting('test.item')::uuid,1000,'bank','SYNTHETIC-001','2020-10-31','Recorded test payment only',null,'80000000-0000-4000-8000-000000000002')->>'id',true);
select public.record_payroll_payment(current_setting('test.item')::uuid,1000,'bank','SYNTHETIC-001','2020-10-31','Recorded test payment only',null,'80000000-0000-4000-8000-000000000002');
select test_support.assert_true(public.get_payroll_item(current_setting('test.item')::uuid)->>'payment_status'='partially_paid','partial payment status');
select test_support.expect_message($q$select public.record_payroll_payment(current_setting('test.item')::uuid,1000.001,'bank','SYNTHETIC-PRECISION','2020-10-31','Invalid fractional payment',null,gen_random_uuid())$q$,'INVALID_PAYMENT_AMOUNT');
select test_support.expect_message($q$select public.record_payroll_payment(current_setting('test.item')::uuid,2000,'bank','SYNTHETIC-OVERPAY','2020-10-31','Reject test overpayment',null,gen_random_uuid())$q$,'INVALID_PAYMENT_AMOUNT');
select public.record_payroll_payment(current_setting('test.item')::uuid,1925.01,'cash','SYNTHETIC-002','2020-10-31','Recorded balance payment',null,gen_random_uuid());
select test_support.assert_true(public.get_payroll_item(current_setting('test.item')::uuid)->>'payment_status'='paid','payment settles exact net');
select public.record_payroll_payment(current_setting('test.item')::uuid,null,'bank','SYNTHETIC-REVERSAL','2020-10-31','Reverse incorrect test entry',current_setting('test.payment')::uuid,gen_random_uuid());
select test_support.assert_true((public.get_payroll_item(current_setting('test.item')::uuid)->>'outstanding')::numeric=1000,'reversal retains history and restores outstanding');
select test_support.expect_message($q$select public.record_payroll_payment(current_setting('test.item')::uuid,null,'bank','SYNTHETIC-REVERSAL2','2020-10-31','Cannot reverse twice',current_setting('test.payment')::uuid,gen_random_uuid())$q$,'INVALID_PAYMENT_REVERSAL');
reset role;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);set local role authenticated;
select test_support.assert_true((select count(*)=1 from public.payroll_items),'Employee sees own finalized snapshot only');
select test_support.assert_true(jsonb_array_length(public.get_payroll_workspace('20000000-0000-4000-8000-000000000001')->'items')=1,'Employee salary history includes finalized own item');
select test_support.expect_message($q$select public.record_payroll_payment(current_setting('test.item')::uuid,1,'cash','EMPLOYEE','2020-10-31','Employee cannot record payment',null,gen_random_uuid())$q$,'FORBIDDEN');
select set_config('test.slip',public.prepare_payroll_payslip(current_setting('test.item')::uuid)::text,true);
select test_support.expect_error($q$insert into storage.objects(bucket_id,name,metadata) values('workforce-payslips',current_setting('test.slip')::jsonb->>'object_name','{}')$q$,'42501','Employee cannot forge payslip PDF');
reset role;
insert into storage.objects(bucket_id,name,metadata) values('workforce-payslips',current_setting('test.slip')::jsonb->>'object_name','{"mimetype":"application/pdf"}');
set local role authenticated;select test_support.assert_true((select count(*)=1 from storage.objects),'Employee can read own immutable payslip');
reset role;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);set local role authenticated;
select test_support.assert_true((select count(*)=0 from storage.objects),'Manager cannot download Employee payslip');
reset role;select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);set local role authenticated;
select test_support.assert_true((select count(*)=0 from storage.objects),'foreign Admin cannot download payslip');
reset role;rollback;
