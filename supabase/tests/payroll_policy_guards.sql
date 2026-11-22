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

select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000004',true);set local role authenticated;
select public.save_work_calendar('20000000-0000-4000-8000-000000000002','{}',0,gen_random_uuid());
select set_config('test.pvalues','{"effective_from":"2020-01-01","effective_to":"2020-12-31","monthly_divisor":"calendar_days","paid_weekly_offs":false,"paid_holidays":false,"daily_hours":8,"currency_scale":2,"rounding":"half_up","finalization_enabled":false,"statutory_reviewed":false,"separate_reviewer":false,"rules_note":"Synthetic policy intentionally awaiting business rule approval."}',true);
select set_config('test.policy',public.create_payroll_policy('20000000-0000-4000-8000-000000000002',current_setting('test.pvalues')::jsonb,gen_random_uuid())->>'id',true);
select public.create_salary_agreement('20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000003','{"effective_from":"2020-01-01","effective_to":"2022-12-31","pay_basis":"monthly","base_rate":100,"reason":"Synthetic guard test agreement"}','[]',gen_random_uuid());
select set_config('test.period',public.create_payroll_period('20000000-0000-4000-8000-000000000002','2020-10-01',current_setting('test.policy')::uuid,array['50000000-0000-4000-8000-000000000003']::uuid[],gen_random_uuid())->>'id',true);
reset role;
insert into public.attendance_records(company_id,employee_id,work_date,timezone,status,expected_minutes,max_session_minutes,updated_by)
select '20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000003',d::date,'UTC','absent',480,1440,'30000000-0000-4000-8000-000000000004' from generate_series('2020-10-01'::date,'2020-10-31'::date,interval '1 day') d;
set local role authenticated;
select public.calculate_payroll_period(current_setting('test.period')::uuid,1,gen_random_uuid());
select public.review_payroll_period(current_setting('test.period')::uuid,2,'Reviewed zero-pay absence fixture',false,gen_random_uuid());
select test_support.expect_message($q$select public.review_payroll_period(current_setting('test.period')::uuid,3,'Cannot finalize unconfirmed rules',true,gen_random_uuid())$q$,'PAYROLL_FINALIZATION_NOT_READY');
savepoint negative_adjustment;
select public.add_payroll_adjustment(current_setting('test.period')::uuid,'50000000-0000-4000-8000-000000000003','{"kind":"deduction","category":"advance_recovery","quantity":1,"unit_rate":1,"reason":"Would produce negative net"}',gen_random_uuid());
select public.calculate_payroll_period(current_setting('test.period')::uuid,4,gen_random_uuid());
select test_support.assert_true((select blockers @> '[{"code":"NEGATIVE_NET_PAY"}]' from public.payroll_items where period_id=current_setting('test.period')::uuid and revision=2),'negative net blocks finalization');
rollback to negative_adjustment;
select set_config('test.policy2',public.create_payroll_policy('20000000-0000-4000-8000-000000000002',current_setting('test.pvalues')::jsonb||'{"effective_from":"2021-01-01","effective_to":"2021-12-31","finalization_enabled":true,"statutory_reviewed":true,"separate_reviewer":true}',gen_random_uuid())->>'id',true);
select set_config('test.period2',public.create_payroll_period('20000000-0000-4000-8000-000000000002','2021-10-01',current_setting('test.policy2')::uuid,array['50000000-0000-4000-8000-000000000003']::uuid[],gen_random_uuid())->>'id',true);
reset role;
insert into public.attendance_records(company_id,employee_id,work_date,timezone,status,expected_minutes,max_session_minutes,updated_by)
select '20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000003',d::date,'UTC','absent',480,1440,'30000000-0000-4000-8000-000000000004' from generate_series('2021-10-01'::date,'2021-10-31'::date,interval '1 day') d;
set local role authenticated;
select public.calculate_payroll_period(current_setting('test.period2')::uuid,1,gen_random_uuid());
select public.review_payroll_period(current_setting('test.period2')::uuid,2,'First administrator review',false,gen_random_uuid());
select test_support.expect_message($q$select public.review_payroll_period(current_setting('test.period2')::uuid,3,'Same reviewer cannot finalize',true,gen_random_uuid())$q$,'SEPARATE_PAYROLL_REVIEWER_REQUIRED');
select test_support.expect_error($q$select public.create_payroll_policy('20000000-0000-4000-8000-000000000002',current_setting('test.pvalues')::jsonb||'{"effective_from":"2022-01-01","effective_to":"2022-12-31","monthly_divisor":"working_days","paid_weekly_offs":true}',gen_random_uuid())$q$,'23514','working-day divisor cannot also pay weekly offs');
reset role;
insert into public.company_memberships(id,company_id,user_id,display_name,role) values('30000000-0000-4000-8000-000000000005','20000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001','Synthetic second Admin','admin');
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);set local role authenticated;
select public.review_payroll_period(current_setting('test.period2')::uuid,3,'Independent authorized finalizer',true,gen_random_uuid());
select test_support.assert_true((select status='finalized' and reviewed_by<>finalized_by from public.payroll_periods where id=current_setting('test.period2')::uuid),'two separate Admins retained in finalized audit');
reset role;rollback;
