begin;
create function public.save_attendance_policy(p_company_id uuid,p_expected_minutes integer,p_max_session_minutes integer,
 p_gps_enabled boolean,p_max_accuracy_m numeric,p_expected_version bigint,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships; p public.attendance_policies; shift uuid; cached jsonb; result jsonb;
begin
 a:=app_private.require_admin(p_company_id);
 cached:=app_private.begin_command(p_company_id,a.id,'attendance.policy',p_idempotency_key,
  jsonb_build_array(p_expected_minutes,p_max_session_minutes,p_gps_enabled,p_max_accuracy_m,p_expected_version));
 if cached is not null then return cached; end if;
 if p_expected_minutes is null or p_expected_minutes not between 1 and 1440 or p_max_session_minutes is null
  or p_max_session_minutes not between p_expected_minutes and 2160 or p_gps_enabled is null or
  p_max_accuracy_m is null or p_max_accuracy_m not between 5 and 500 then
  raise exception using errcode='22023',message='INVALID_ATTENDANCE_POLICY'; end if;
 select * into p from public.attendance_policies where company_id=p_company_id for update;
 if coalesce(p.row_version,0) is distinct from p_expected_version then
  raise exception using errcode='40001',message='ATTENDANCE_CONFLICT'; end if;
 -- Keep old shift templates as evidence of previous duration policies.
 insert into public.attendance_shifts(company_id,name,expected_minutes,max_session_minutes)
 values(p_company_id,'Daily attendance target',p_expected_minutes,p_max_session_minutes) returning id into shift;
 insert into public.attendance_policies(company_id,shift_id,gps_enabled,max_accuracy_m,updated_by)
 values(p_company_id,shift,p_gps_enabled,p_max_accuracy_m,a.id)
 on conflict(company_id) do update set shift_id=excluded.shift_id,gps_enabled=excluded.gps_enabled,
  max_accuracy_m=excluded.max_accuracy_m,row_version=public.attendance_policies.row_version+1,updated_by=a.id,updated_at=now()
 returning to_jsonb(public.attendance_policies.*) into result;
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details)
 values(p_company_id,a.id,'attendance.policy_saved',shift,result);
 perform app_private.finish_command(p_company_id,a.id,'attendance.policy',p_idempotency_key,result);
 return result;
end $$;

create function public.save_attendance_workplace(p_company_id uuid,p_branch_id uuid,p_latitude double precision,
 p_longitude double precision,p_radius_m numeric,p_is_active boolean,p_expected_version bigint,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships; w public.attendance_workplaces; cached jsonb; result jsonb;
begin
 a:=app_private.require_admin(p_company_id);
 cached:=app_private.begin_command(p_company_id,a.id,'attendance.workplace',p_idempotency_key,
  jsonb_build_array(p_branch_id,p_latitude,p_longitude,p_radius_m,p_is_active,p_expected_version));
 if cached is not null then return cached; end if;
 if not exists(select 1 from public.branches where company_id=p_company_id and id=p_branch_id and is_active) then
  raise exception using errcode='22023',message='INVALID_BRANCH'; end if;
 if p_latitude is null or p_latitude not between -90 and 90 or p_longitude is null or p_longitude not between -180 and 180
  or p_radius_m is null or p_radius_m not between 20 and 10000 or p_is_active is null then
  raise exception using errcode='22023',message='INVALID_WORKPLACE'; end if;
 select * into w from public.attendance_workplaces where company_id=p_company_id and branch_id=p_branch_id for update;
 if coalesce(w.row_version,0) is distinct from p_expected_version then raise exception using errcode='40001',message='ATTENDANCE_CONFLICT'; end if;
 insert into public.attendance_workplaces(company_id,branch_id,latitude,longitude,radius_m,is_active,updated_by)
 values(p_company_id,p_branch_id,p_latitude,p_longitude,p_radius_m,p_is_active,a.id)
 on conflict(company_id,branch_id) do update set latitude=excluded.latitude,longitude=excluded.longitude,
 radius_m=excluded.radius_m,is_active=excluded.is_active,row_version=public.attendance_workplaces.row_version+1,updated_by=a.id,updated_at=now()
 returning to_jsonb(public.attendance_workplaces.*) into result;
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details)
 values(p_company_id,a.id,'attendance.workplace_saved',p_branch_id,result);
 perform app_private.finish_command(p_company_id,a.id,'attendance.workplace',p_idempotency_key,result);
 return result;
end $$;

create function public.mark_attendance(p_company_id uuid,p_employee_id uuid,p_date date,p_status text,
 p_reason text,p_expected_version bigint,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships; d public.attendance_records; original jsonb; cached jsonb; result jsonb; existed boolean;
begin
 a:=app_private.require_admin(p_company_id);
 cached:=app_private.begin_command(p_company_id,a.id,'attendance.mark',p_idempotency_key,
  jsonb_build_array(p_employee_id,p_date,p_status,p_reason,p_expected_version));
 if cached is not null then return cached; end if;
 if p_reason is null or length(btrim(p_reason)) not between 5 and 500 then
  raise exception using errcode='22023',message='ATTENDANCE_REASON_REQUIRED'; end if;
 perform app_private.attendance_validate_times(p_date,'UTC',p_status,null,null,1440);
 select exists(select 1 from public.attendance_records where company_id=p_company_id and employee_id=p_employee_id and work_date=p_date) into existed;
 d:=app_private.attendance_day(p_company_id,p_employee_id,p_date,a.id);
 if (case when existed then d.row_version else 0 end) is distinct from p_expected_version then
  raise exception using errcode='40001',message='ATTENDANCE_CONFLICT'; end if;
 if exists(select 1 from public.attendance_sessions where record_id=d.id) then
  raise exception using errcode='22023',message='USE_ATTENDANCE_CORRECTION'; end if;
 if exists(select 1 from public.attendance_requests where record_id=d.id and status='pending') then
  raise exception using errcode='22023',message='ATTENDANCE_REQUEST_PENDING'; end if;
 original:=app_private.attendance_json(d);
 update public.attendance_records set status=p_status,effective_in=null,effective_out=null,row_version=row_version+1,
  updated_by=a.id,updated_at=now() where id=d.id returning * into d;
 result:=app_private.attendance_json(d);
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details)
 values(p_company_id,a.id,'attendance.marked',d.id,jsonb_build_object('before',original,'after',result,'reason',btrim(p_reason)));
 perform app_private.finish_command(p_company_id,a.id,'attendance.mark',p_idempotency_key,result);
 return result;
end $$;

-- Proposed correction times are explicitly company-local strings. PostgreSQL
-- converts them; the mobile device timezone never determines attendance dates.
create function public.request_attendance_correction(p_company_id uuid,p_employee_id uuid,p_date date,
 p_status text,p_in_local text,p_out_local text,p_reason text,p_expected_version bigint,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships; d public.attendance_records; e public.employees; i timestamptz; o timestamptz;
 cached jsonb; result jsonb; existed boolean;
begin
 a:=app_private.attendance_actor(p_company_id);
 if not app_private.can_read_employee(p_company_id,p_employee_id) then raise exception using errcode='42501',message='FORBIDDEN'; end if;
 cached:=app_private.begin_command(p_company_id,a.id,'attendance.request',p_idempotency_key,
  jsonb_build_array(p_employee_id,p_date,p_status,p_in_local,p_out_local,p_reason,p_expected_version));
 if cached is not null then return cached; end if;
 if p_reason is null or length(btrim(p_reason)) not between 5 and 500 then raise exception using errcode='22023',message='ATTENDANCE_REASON_REQUIRED'; end if;
 select exists(select 1 from public.attendance_records where company_id=p_company_id and employee_id=p_employee_id and work_date=p_date) into existed;
 d:=app_private.attendance_day(p_company_id,p_employee_id,p_date,a.id);
 if (case when existed then d.row_version else 0 end) is distinct from p_expected_version then raise exception using errcode='40001',message='ATTENDANCE_CONFLICT'; end if;
 if exists(select 1 from public.attendance_requests where record_id=d.id and status='pending') then raise exception using errcode='22023',message='ATTENDANCE_REQUEST_PENDING'; end if;
 if p_in_local is not null then
  if p_in_local !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$' then raise exception using errcode='22023',message='INVALID_ATTENDANCE_TIMES'; end if;
  i:=p_in_local::timestamp at time zone d.timezone;
  if to_char(i at time zone d.timezone,'YYYY-MM-DD HH24:MI')<>p_in_local then raise exception using errcode='22023',message='INVALID_ATTENDANCE_TIMES'; end if;
 end if;
 if p_out_local is not null then
  if p_out_local !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$' then raise exception using errcode='22023',message='INVALID_ATTENDANCE_TIMES'; end if;
  o:=p_out_local::timestamp at time zone d.timezone;
  if to_char(o at time zone d.timezone,'YYYY-MM-DD HH24:MI')<>p_out_local then raise exception using errcode='22023',message='INVALID_ATTENDANCE_TIMES'; end if;
 end if;
 -- Reject ambiguous local clock values during a DST fold rather than choosing
 -- an offset silently. Original GPS instants remain unambiguous.
 if exists (
  select 1 from (values(i),(o)) instants(t)
  cross join (values(interval '-2 days'),(interval '2 days')) offsets(delta)
  cross join lateral (select (t at time zone d.timezone)-(t at time zone 'UTC')
   - (((t+delta) at time zone d.timezone) - ((t+delta) at time zone 'UTC')) difference) changes
  where t is not null and difference<>interval '0'
   and (t+difference) at time zone d.timezone=t at time zone d.timezone
 ) then
  raise exception using errcode='22023',message='AMBIGUOUS_LOCAL_TIME'; end if;
 perform app_private.attendance_validate_times(d.work_date,d.timezone,p_status,i,o,d.max_session_minutes);
 insert into public.attendance_requests(company_id,record_id,employee_id,kind,proposed_status,proposed_in,proposed_out,
  expected_version,reason,submitted_by) values(p_company_id,d.id,p_employee_id,'correction',p_status,i,o,d.row_version,btrim(p_reason),a.id)
 returning to_jsonb(public.attendance_requests.*) into result;
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details)
 values(p_company_id,a.id,'attendance.correction_requested',(result->>'id')::uuid,result);
 perform app_private.finish_command(p_company_id,a.id,'attendance.request',p_idempotency_key,result);
 return result;
end $$;

create function public.decide_attendance_request(p_request_id uuid,p_approve boolean,p_reason text,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships; r public.attendance_requests; d public.attendance_records; cached jsonb; result jsonb; original jsonb;
begin
 select * into r from public.attendance_requests where id=p_request_id;
 if r.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
 a:=app_private.attendance_actor(r.company_id);
 if a.role not in ('admin','manager') or not app_private.can_read_employee(r.company_id,r.employee_id) then raise exception using errcode='42501',message='FORBIDDEN'; end if;
 if r.submitted_by=a.id or exists(select 1 from public.employees where id=r.employee_id and membership_id=a.id) then
  raise exception using errcode='42501',message='SELF_APPROVAL_FORBIDDEN'; end if;
 cached:=app_private.begin_command(r.company_id,a.id,'attendance.decide',p_idempotency_key,jsonb_build_array(p_request_id,p_approve,p_reason));
 if cached is not null then return cached; end if;
 select * into r from public.attendance_requests where id=p_request_id for update;
 if p_approve is null or p_reason is null or length(btrim(p_reason)) not between 3 and 500 then raise exception using errcode='22023',message='ATTENDANCE_REASON_REQUIRED'; end if;
 if r.status<>'pending' then raise exception using errcode='40001',message='ATTENDANCE_ALREADY_DECIDED'; end if;
 select * into d from public.attendance_records where id=r.record_id for update;
 if d.locked_at is not null then raise exception using errcode='42501',message='ATTENDANCE_LOCKED'; end if;
 original:=app_private.attendance_json(d);
 if p_approve then
  if d.row_version<>r.expected_version then raise exception using errcode='40001',message='ATTENDANCE_CONFLICT'; end if;
  if r.kind='location_exception' then
   perform app_private.apply_attendance_gps(r.gps_event_id,a.id);
  else
   perform app_private.attendance_validate_times(d.work_date,d.timezone,r.proposed_status,r.proposed_in,r.proposed_out,d.max_session_minutes);
   update public.attendance_records set status=r.proposed_status,effective_in=r.proposed_in,effective_out=r.proposed_out,
    row_version=row_version+1,updated_by=a.id,updated_at=now() where id=d.id;
   -- End the operational session; never invent or replace original GPS evidence.
   update public.attendance_sessions set closed_at=now() where record_id=d.id and closed_at is null;
  end if;
 end if;
 update public.attendance_requests set status=case when p_approve then 'approved' else 'rejected' end,decided_at=now()
  where id=r.id returning to_jsonb(public.attendance_requests.*) into result;
 insert into public.attendance_approvals(company_id,request_id,employee_id,decided_by,decision,reason)
 values(r.company_id,r.id,r.employee_id,a.id,result->>'status',btrim(p_reason));
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details)
 values(r.company_id,a.id,'attendance.request_decided',r.id,jsonb_build_object('request',result,'before',original,
  'after',(select app_private.attendance_json(x) from public.attendance_records x where x.id=d.id),'reason',btrim(p_reason)));
 perform app_private.finish_command(r.company_id,a.id,'attendance.decide',p_idempotency_key,result);
 return result;
end $$;

create function public.cancel_attendance_request(p_request_id uuid,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships; r public.attendance_requests; cached jsonb; result jsonb;
begin
 select * into r from public.attendance_requests where id=p_request_id;
 if r.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
 a:=app_private.attendance_actor(r.company_id);
 if r.submitted_by<>a.id or not app_private.can_read_employee(r.company_id,r.employee_id) then raise exception using errcode='42501',message='FORBIDDEN'; end if;
 cached:=app_private.begin_command(r.company_id,a.id,'attendance.cancel',p_idempotency_key,to_jsonb(p_request_id));
 if cached is not null then return cached; end if;
 if r.status<>'pending' then raise exception using errcode='40001',message='ATTENDANCE_ALREADY_DECIDED'; end if;
 update public.attendance_requests set status='cancelled',decided_at=now() where id=r.id returning to_jsonb(public.attendance_requests.*) into result;
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details)
 values(r.company_id,a.id,'attendance.request_cancelled',r.id,result);
 perform app_private.finish_command(r.company_id,a.id,'attendance.cancel',p_idempotency_key,result);
 return result;
end $$;

revoke all on function public.save_attendance_policy(uuid,integer,integer,boolean,numeric,bigint,uuid),
 public.save_attendance_workplace(uuid,uuid,double precision,double precision,numeric,boolean,bigint,uuid),
 public.mark_attendance(uuid,uuid,date,text,text,bigint,uuid),
 public.request_attendance_correction(uuid,uuid,date,text,text,text,text,bigint,uuid),
 public.decide_attendance_request(uuid,boolean,text,uuid),public.cancel_attendance_request(uuid,uuid) from public,anon;
grant execute on function public.save_attendance_policy(uuid,integer,integer,boolean,numeric,bigint,uuid),
 public.save_attendance_workplace(uuid,uuid,double precision,double precision,numeric,boolean,bigint,uuid),
 public.mark_attendance(uuid,uuid,date,text,text,bigint,uuid),
 public.request_attendance_correction(uuid,uuid,date,text,text,text,text,bigint,uuid),
 public.decide_attendance_request(uuid,boolean,text,uuid),public.cancel_attendance_request(uuid,uuid) to authenticated;
commit;
