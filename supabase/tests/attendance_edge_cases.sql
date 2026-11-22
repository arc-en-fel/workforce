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


-- DST gaps and folds must not silently select the wrong instant.
update public.companies set timezone='America/New_York' where id='20000000-0000-4000-8000-000000000001';
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select test_support.expect_error($q$select public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-03-08','present','2026-03-08 02:30','2026-03-08 10:00','DST gap review',0,gen_random_uuid())$q$,'22023','DST nonexistent clock rejected');
select test_support.expect_error($q$select public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-11-01','present','2026-11-01 01:30','2026-11-01 09:00','DST fold review',0,gen_random_uuid())$q$,'22023','DST repeated clock rejected');
select set_config('test.dst',public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-03-07','present','2026-03-07 22:00','2026-03-08 06:00','Overnight across DST',0,gen_random_uuid())->>'id',true);
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select public.decide_attendance_request(current_setting('test.dst')::uuid,true,'Reviewed DST hours',gen_random_uuid());
select test_support.assert_true((public.get_attendance_detail('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-03-07')->'record'->>'worked_minutes')::int=420,'DST actual elapsed hours');
reset role;
update public.companies set timezone='Australia/Lord_Howe' where id='20000000-0000-4000-8000-000000000001';
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select test_support.expect_error($q$select public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-04-05','present','2026-04-05 01:45','2026-04-05 09:00','Half hour DST fold',0,gen_random_uuid())$q$,'22023','30-minute DST ambiguity rejected');
select set_config('test.reassign',public.request_attendance_correction('20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','2026-10-01','absent',null,null,'Day correction request',0,gen_random_uuid())->>'id',true);
reset role;
update public.manager_assignments set ended_at=now() where company_id='20000000-0000-4000-8000-000000000001';
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select test_support.assert_true(jsonb_array_length(public.list_attendance_requests('20000000-0000-4000-8000-000000000001'))=0,'former manager loses request visibility');
select test_support.expect_error($q$select public.decide_attendance_request(current_setting('test.reassign')::uuid,true,'No longer assigned',gen_random_uuid())$q$,'42501','former manager cannot approve');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.decide_attendance_request(current_setting('test.reassign')::uuid,false,'Request not supported',gen_random_uuid());
select test_support.assert_true((select status from public.attendance_records where work_date='2026-10-01')='unmarked','rejected correction leaves day unmarked');
reset role;
-- An isolated backdated evidence fixture exercises actual GPS checkout over midnight.
update public.companies set timezone='Asia/Kolkata' where id='20000000-0000-4000-8000-000000000001';
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.save_attendance_policy('20000000-0000-4000-8000-000000000001',480,2160,true,100,0,gen_random_uuid());
select public.save_attendance_workplace('20000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001',19,72,150,true,0,gen_random_uuid());
reset role;
do $$ declare c uuid:='20000000-0000-4000-8000-000000000001'; e uuid:='50000000-0000-4000-8000-000000000001';
 a uuid:='30000000-0000-4000-8000-000000000003'; r uuid; g uuid; start_time timestamptz;
begin
 start_time:=(((clock_timestamp() at time zone 'Asia/Kolkata')::date)::timestamp-interval '1 hour') at time zone 'Asia/Kolkata';
 insert into public.attendance_records(company_id,employee_id,work_date,timezone,status,effective_in,expected_minutes,max_session_minutes,updated_by)
 values(c,e,(start_time at time zone 'Asia/Kolkata')::date,'Asia/Kolkata','present',start_time,480,2160,a) returning id into r;
 insert into public.attendance_gps_events(company_id,employee_id,record_id,actor_id,kind,occurred_at,latitude,longitude,accuracy_m,
 workplace_branch_id,workplace_latitude,workplace_longitude,workplace_radius_m,distance_m)
 values(c,e,r,a,'in',start_time,19,72,10,'40000000-0000-4000-8000-000000000001',19,72,150,0) returning id into g;
 insert into public.attendance_sessions(company_id,employee_id,record_id,punch_in_at,in_event_id) values(c,e,r,start_time,g);
 perform set_config('test.overnight',r::text,true);
end $$;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select public.punch_attendance('20000000-0000-4000-8000-000000000001','out',19,72,10,gen_random_uuid());
select test_support.assert_true((select effective_out is not null and (effective_out at time zone timezone)::date>work_date from public.attendance_records where id=current_setting('test.overnight')::uuid),'GPS checkout stays on previous checkin day');
select test_support.assert_true((select count(*) from public.attendance_records where work_date=(clock_timestamp() at time zone 'Asia/Kolkata')::date)=0,'overnight checkout creates no extra day');
reset role;
rollback;

