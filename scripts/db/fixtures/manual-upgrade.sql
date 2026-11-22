-- Real PostgreSQL assertions, run on an isolated database after migrations.
-- Everything rolls back. Test identities are synthetic, never production seeds.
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




-- Seed rows using only the seven previously deployed migrations.
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.save_attendance_policy('20000000-0000-4000-8000-000000000001',480,1440,true,100,0,gen_random_uuid());
select public.save_attendance_workplace('20000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001',19,72,150,true,0,gen_random_uuid());
-- Existing approved request, immutable decision, and audit evidence.
select public.mark_attendance('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',(now() at time zone 'Asia/Kolkata')::date-4,'present','Existing approved day',0,gen_random_uuid());
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select set_config('test.old_approved',public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',(now() at time zone 'Asia/Kolkata')::date-4,'half_day',null,null,'Previously reviewed correction',2,gen_random_uuid())->>'id',true);
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select public.decide_attendance_request(current_setting('test.old_approved')::uuid,true,'Prior Manager approval',gen_random_uuid());
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.mark_attendance('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002',(now() at time zone 'Asia/Kolkata')::date-1,'present','Existing manual day',0,gen_random_uuid());
reset role;
set local role authenticated;
select set_config('test.legacy_correction',public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002',(now() at time zone 'Asia/Kolkata')::date-1,'half_day',null,null,'Existing correction',2,gen_random_uuid())->>'id',true);
reset role;
insert into public.manager_assignments(company_id,employee_id,manager_membership_id,assigned_by)
values('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002','30000000-0000-4000-8000-000000000002','30000000-0000-4000-8000-000000000001');
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select set_config('test.legacy_punch',public.punch_attendance('20000000-0000-4000-8000-000000000001','in',19,72,5,'60000000-0000-4000-8000-000000000091')::text,true);
reset role;
