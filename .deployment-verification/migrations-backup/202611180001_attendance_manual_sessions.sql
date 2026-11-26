-- Employee manual punches are unverified requests, never GPS evidence.
-- Additive migration: existing rows, accounts, grants and GPS evidence are preserved.
begin;
alter table public.attendance_policies add column manual_enabled boolean not null default false;

create function public.save_manual_attendance_policy(p_company_id uuid,p_enabled boolean,p_expected_version bigint,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships; p public.attendance_policies; cached jsonb; result jsonb;
begin
 a:=app_private.require_admin(p_company_id);
 cached:=app_private.begin_command(p_company_id,a.id,'attendance.manual_policy',p_idempotency_key,jsonb_build_array(p_enabled,p_expected_version));
 if cached is not null then return cached; end if;
 if p_enabled is null then raise exception using errcode='22023',message='INVALID_ATTENDANCE_POLICY'; end if;
 select * into p from public.attendance_policies where company_id=p_company_id for update;
 if p.company_id is null then raise exception using errcode='22023',message='INVALID_ATTENDANCE_POLICY'; end if;
 if p.row_version is distinct from p_expected_version then raise exception using errcode='40001',message='ATTENDANCE_CONFLICT'; end if;
 update public.attendance_policies set manual_enabled=p_enabled,row_version=row_version+1,updated_by=a.id,updated_at=now()
 where company_id=p_company_id returning to_jsonb(attendance_policies.*) into result;
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details)
 values(p_company_id,a.id,'attendance.manual_policy_saved',p_company_id,result);
 perform app_private.finish_command(p_company_id,a.id,'attendance.manual_policy',p_idempotency_key,result);
 return result;
end $$;
revoke all on function public.save_manual_attendance_policy(uuid,boolean,bigint,uuid) from public,anon;
grant execute on function public.save_manual_attendance_policy(uuid,boolean,bigint,uuid) to authenticated;

create table public.attendance_manual_sessions (
 id uuid primary key default gen_random_uuid(), company_id uuid not null, employee_id uuid not null,
 record_id uuid not null unique, submitted_by uuid not null,
 punch_in_at timestamptz not null, punch_out_at timestamptz, closed_at timestamptz,
 reason text not null check(length(btrim(reason)) between 5 and 500), request_id uuid unique,
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,record_id) references public.attendance_records(company_id,id),
 foreign key(company_id,submitted_by) references public.company_memberships(company_id,id),
 foreign key(company_id,request_id) references public.attendance_requests(company_id,id),
 check(punch_out_at is null or (punch_out_at>punch_in_at and closed_at is not null and request_id is not null)),
 check(closed_at is null or closed_at>=punch_in_at)
);
create unique index attendance_one_open_manual_session
 on public.attendance_manual_sessions(company_id,employee_id) where closed_at is null;
alter table public.attendance_manual_sessions enable row level security;
revoke all on public.attendance_manual_sessions from anon,authenticated;
grant select on public.attendance_manual_sessions to authenticated;
create policy attendance_read on public.attendance_manual_sessions for select to authenticated
 using(app_private.can_read_employee(company_id,employee_id));

-- Original timestamps and reasons remain evidence even after an approved correction.
create function app_private.protect_manual_session() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception using errcode='42501',message='IMMUTABLE_ATTENDANCE_EVIDENCE'; end if;
 if (to_jsonb(new)-array['punch_out_at','closed_at','request_id']) is distinct from
    (to_jsonb(old)-array['punch_out_at','closed_at','request_id'])
  or (old.punch_out_at is not null and new.punch_out_at is distinct from old.punch_out_at)
  or (old.closed_at is not null and new.closed_at is distinct from old.closed_at)
  or (old.request_id is not null and new.request_id is distinct from old.request_id) then
  raise exception using errcode='42501',message='IMMUTABLE_ATTENDANCE_EVIDENCE'; end if;
 return new;
end $$;
revoke all on function app_private.protect_manual_session() from public,anon,authenticated;
create trigger manual_evidence_preserved before update or delete on public.attendance_manual_sessions
 for each row execute function app_private.protect_manual_session();
alter table public.attendance_requests drop constraint attendance_requests_kind_check;
alter table public.attendance_requests add constraint attendance_requests_kind_check
 check(kind in ('correction','location_exception','manual_session'));
alter table public.attendance_requests drop constraint attendance_requests_check;
alter table public.attendance_requests add constraint attendance_requests_check check(
 (kind='correction' and proposed_status is not null and gps_event_id is null) or
 (kind='location_exception' and proposed_status is null and gps_event_id is not null) or
 (kind='manual_session' and proposed_status='present' and proposed_in is not null and proposed_out is not null and gps_event_id is null));

create function public.manual_punch_attendance(p_company_id uuid,p_kind text,p_reason text,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships; e public.employees; d public.attendance_records;
 s public.attendance_manual_sessions; stamp timestamptz; day date; zone text;
 cached jsonb; result jsonb; new_request_id uuid;
begin
 a:=app_private.attendance_actor(p_company_id);
 select * into e from public.employees where company_id=p_company_id and membership_id=a.id;
 if a.role<>'employee' or e.id is null or e.status<>'active' then
  raise exception using errcode='42501',message='ATTENDANCE_EMPLOYEE_INELIGIBLE'; end if;
 cached:=app_private.begin_command(p_company_id,a.id,'attendance.manual_punch',p_idempotency_key,jsonb_build_array(p_kind,p_reason));
 if cached is not null then return cached; end if;
 if p_kind is null or p_kind not in ('in','out') then raise exception using errcode='22023',message='INVALID_PUNCH_SEQUENCE'; end if;
 if p_reason is null or length(btrim(p_reason)) not between 5 and 500 then raise exception using errcode='22023',message='ATTENDANCE_REASON_REQUIRED'; end if;
 stamp:=clock_timestamp();
 select timezone into zone from public.companies where id=p_company_id;
 day:=(stamp at time zone zone)::date;
 if e.hire_date>day or (e.end_date is not null and e.end_date<day) then
  raise exception using errcode='42501',message='ATTENDANCE_EMPLOYEE_INELIGIBLE'; end if;
 if exists(select 1 from public.attendance_sessions where company_id=p_company_id and employee_id=e.id and closed_at is null) then
  raise exception using errcode='22023',message='GPS_SESSION_OPEN'; end if;
 if exists(select 1 from public.attendance_requests where company_id=p_company_id and employee_id=e.id and status='pending') then
  raise exception using errcode='22023',message='ATTENDANCE_REQUEST_PENDING'; end if;
 select * into s from public.attendance_manual_sessions where company_id=p_company_id and employee_id=e.id and closed_at is null for update;
 if p_kind='in' then
  if not coalesce((select manual_enabled from public.attendance_policies where company_id=p_company_id),false) then
   raise exception using errcode='42501',message='MANUAL_ATTENDANCE_DISABLED'; end if;
  if s.id is not null then raise exception using errcode='22023',message='ALREADY_CHECKED_IN'; end if;
  d:=app_private.attendance_day(p_company_id,e.id,day,a.id);
  if d.status<>'unmarked' or d.effective_in is not null
   or exists(select 1 from public.attendance_sessions where record_id=d.id)
   or exists(select 1 from public.attendance_manual_sessions where record_id=d.id) then
   raise exception using errcode='22023',message='USE_ATTENDANCE_CORRECTION'; end if;
  insert into public.attendance_manual_sessions(company_id,employee_id,record_id,submitted_by,punch_in_at,reason)
  values(p_company_id,e.id,d.id,a.id,stamp,btrim(p_reason)) returning * into s;
 else
  if s.id is null then raise exception using errcode='22023',message='NOT_CHECKED_IN'; end if;
  select * into d from public.attendance_records where id=s.record_id for update;
  if d.locked_at is not null then raise exception using errcode='42501',message='ATTENDANCE_LOCKED'; end if;
  if extract(epoch from(stamp-s.punch_in_at))/60>d.max_session_minutes then
   raise exception using errcode='22023',message='SESSION_TOO_LONG'; end if;
  -- Validate against the just-captured server clock (statement time can precede a lock wait).
  if stamp<=s.punch_in_at then raise exception using errcode='22023',message='INVALID_PUNCH_SEQUENCE'; end if;
  insert into public.attendance_requests(company_id,record_id,employee_id,kind,proposed_status,proposed_in,proposed_out,expected_version,reason,submitted_by)
  values(p_company_id,d.id,e.id,'manual_session','present',s.punch_in_at,stamp,d.row_version,btrim(p_reason),a.id)
  returning id into new_request_id;
  update public.attendance_manual_sessions set punch_out_at=stamp,closed_at=stamp,request_id=new_request_id
   where id=s.id returning * into s;
 end if;
 result:=jsonb_build_object('manual_session',to_jsonb(s),'record',app_private.attendance_json(d),'pending_review',p_kind='out');
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details)
 values(p_company_id,a.id,'attendance.manual_'||p_kind,s.id,result);
 perform app_private.finish_command(p_company_id,a.id,'attendance.manual_punch',p_idempotency_key,result);
 return result;
end $$;

create function public.cancel_manual_check_in(p_company_id uuid,p_reason text,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships; s public.attendance_manual_sessions; cached jsonb; result jsonb;
begin
 a:=app_private.attendance_actor(p_company_id);
 cached:=app_private.begin_command(p_company_id,a.id,'attendance.manual_cancel',p_idempotency_key,to_jsonb(p_reason));
 if cached is not null then return cached; end if;
 select m.* into s from public.attendance_manual_sessions m join public.employees e on e.id=m.employee_id
 where m.company_id=p_company_id and e.membership_id=a.id and e.status='active' and m.closed_at is null for update of m;
 if a.role<>'employee' or s.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
 if p_reason is null or length(btrim(p_reason)) not between 5 and 500 then raise exception using errcode='22023',message='ATTENDANCE_REASON_REQUIRED'; end if;
 if exists(select 1 from public.attendance_records where id=s.record_id and locked_at is not null) then raise exception using errcode='42501',message='ATTENDANCE_LOCKED'; end if;
 if exists(select 1 from public.attendance_requests where record_id=s.record_id and status='pending') then raise exception using errcode='22023',message='ATTENDANCE_REQUEST_PENDING'; end if;
 update public.attendance_manual_sessions set closed_at=clock_timestamp() where id=s.id returning to_jsonb(attendance_manual_sessions.*) into result;
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details)
 values(p_company_id,a.id,'attendance.manual_cancelled',s.id,jsonb_build_object('session',result,'reason',btrim(p_reason)));
 perform app_private.finish_command(p_company_id,a.id,'attendance.manual_cancel',p_idempotency_key,result);
 return result;
end $$;
revoke all on function public.manual_punch_attendance(uuid,text,text,uuid),public.cancel_manual_check_in(uuid,text,uuid) from public,anon;
grant execute on function public.manual_punch_attendance(uuid,text,text,uuid),public.cancel_manual_check_in(uuid,text,uuid) to authenticated;
create or replace function public.mark_attendance(p_company_id uuid,p_employee_id uuid,p_date date,p_status text,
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
 if exists(select 1 from public.attendance_sessions where record_id=d.id)
  or exists(select 1 from public.attendance_manual_sessions where record_id=d.id) then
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

-- Validation occurs after acquiring locks; use the current server clock.
create or replace function app_private.attendance_validate_times(p_day date,p_zone text,p_status text,p_in timestamptz,p_out timestamptz,p_max integer)
returns void language plpgsql set search_path='' as $$
begin
 if p_status is null or p_status not in ('present','half_day','absent') then
  raise exception using errcode='22023',message='INVALID_ATTENDANCE_STATUS'; end if;
 if (p_in is null)<>(p_out is null) or
  (p_in is not null and (p_status='absent' or p_out<=p_in or p_out>clock_timestamp()
   or (p_in at time zone p_zone)::date<>p_day or extract(epoch from (p_out-p_in))/60>p_max)) then
  raise exception using errcode='22023',message='INVALID_ATTENDANCE_TIMES'; end if;
end $$;

create or replace function public.decide_attendance_request(p_request_id uuid,p_approve boolean,p_reason text,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships; r public.attendance_requests; d public.attendance_records; cached jsonb; result jsonb; original jsonb;
begin
 select * into r from public.attendance_requests where id=p_request_id;
 if r.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
 a:=app_private.attendance_actor(r.company_id);
 if a.role not in ('admin','manager') or not app_private.can_read_employee(r.company_id,r.employee_id) then raise exception using errcode='42501',message='FORBIDDEN'; end if;
 if a.role<>'admin' and (r.kind='manual_session' or exists(select 1 from public.attendance_manual_sessions where record_id=r.record_id)) then
  raise exception using errcode='42501',message='ADMIN_APPROVAL_REQUIRED'; end if;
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
   update public.attendance_manual_sessions set closed_at=clock_timestamp() where record_id=d.id and closed_at is null;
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

create or replace function public.punch_attendance(p_company_id uuid,p_kind text,p_latitude double precision,p_longitude double precision,
 p_accuracy_m numeric,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships; e public.employees; p public.attendance_policies; w public.attendance_workplaces;
 r public.attendance_records; s public.attendance_sessions; stamp timestamptz; zone text; day date;
 distance double precision; exception_reason text; event_id uuid; request_id uuid; cached jsonb; result jsonb;
begin
 a:=app_private.attendance_actor(p_company_id);
 select * into e from public.employees where company_id=p_company_id and membership_id=a.id;
 if e.id is null or e.status<>'active' then raise exception using errcode='42501',message='ATTENDANCE_EMPLOYEE_INELIGIBLE'; end if;
 cached:=app_private.begin_command(p_company_id,a.id,'attendance.punch',p_idempotency_key,
  jsonb_build_array(p_kind,p_latitude,p_longitude,p_accuracy_m));
 if cached is not null then return cached; end if;
 if exists(select 1 from public.attendance_manual_sessions where company_id=p_company_id and employee_id=e.id and closed_at is null) then
  raise exception using errcode='22023',message='MANUAL_SESSION_OPEN'; end if;
 if p_kind is null or p_kind not in ('in','out') or p_latitude is null or p_latitude not between -90 and 90
  or p_longitude is null or p_longitude not between -180 and 180 or p_accuracy_m is null or p_accuracy_m not between 0 and 100000 then
  raise exception using errcode='22023',message='INVALID_GPS'; end if;
 select * into p from public.attendance_policies where company_id=p_company_id;
 select * into w from public.attendance_workplaces where company_id=p_company_id and branch_id=e.branch_id;
 if p.company_id is null or not p.gps_enabled or w.branch_id is null or not w.is_active
  or not exists(select 1 from public.branches where id=e.branch_id and company_id=p_company_id and is_active) then
  raise exception using errcode='22023',message='GPS_NOT_CONFIGURED'; end if;
 if exists(select 1 from public.attendance_requests where company_id=p_company_id and employee_id=e.id and status='pending') then
  raise exception using errcode='22023',message='ATTENDANCE_REQUEST_PENDING'; end if;
 -- The client never supplies a timestamp. Capture only after acquiring the company lock.
 stamp:=clock_timestamp();
 select timezone into zone from public.companies where id=p_company_id;
 day:=(stamp at time zone zone)::date;
 if e.hire_date>day or (e.end_date is not null and e.end_date<day) then
  raise exception using errcode='42501',message='ATTENDANCE_EMPLOYEE_INELIGIBLE'; end if;
 select * into s from public.attendance_sessions where company_id=p_company_id and employee_id=e.id and closed_at is null for update;
 if p_kind='in' then
  if s.id is not null then raise exception using errcode='22023',message='ALREADY_CHECKED_IN'; end if;
  r:=app_private.attendance_day(p_company_id,e.id,day,a.id);
  if r.status<>'unmarked' or exists(select 1 from public.attendance_sessions where record_id=r.id) then
   raise exception using errcode='22023',message='USE_ATTENDANCE_CORRECTION'; end if;
 else
  if s.id is null then raise exception using errcode='22023',message='NOT_CHECKED_IN'; end if;
  select * into r from public.attendance_records where id=s.record_id for update;
  if r.locked_at is not null then raise exception using errcode='42501',message='ATTENDANCE_LOCKED'; end if;
  if extract(epoch from (stamp-s.punch_in_at))/60>r.max_session_minutes then
   raise exception using errcode='22023',message='SESSION_TOO_LONG'; end if;
 end if;
 distance:=6371000*2*asin(sqrt(least(1.0,greatest(0.0,
  power(sin(radians(p_latitude-w.latitude)/2),2)+cos(radians(w.latitude))*cos(radians(p_latitude))*
  power(sin(radians(p_longitude-w.longitude)/2),2)))));
 exception_reason:=case when p_accuracy_m>p.max_accuracy_m and distance>w.radius_m then 'Outside workplace and low location accuracy'
  when p_accuracy_m>p.max_accuracy_m then 'Low location accuracy'
  when distance>w.radius_m then 'Outside workplace geofence' end;
 insert into public.attendance_gps_events(company_id,record_id,employee_id,actor_id,kind,occurred_at,latitude,longitude,accuracy_m,
  workplace_branch_id,workplace_latitude,workplace_longitude,workplace_radius_m,distance_m,exception_reason)
 values(p_company_id,r.id,e.id,a.id,p_kind,stamp,p_latitude,p_longitude,p_accuracy_m,
  w.branch_id,w.latitude,w.longitude,w.radius_m,round(distance::numeric,2),exception_reason) returning id into event_id;
 if exception_reason is not null then
  insert into public.attendance_requests(company_id,record_id,employee_id,kind,gps_event_id,expected_version,reason,submitted_by)
  values(p_company_id,r.id,e.id,'location_exception',event_id,r.row_version,exception_reason,a.id) returning id into request_id;
 else
  perform app_private.apply_attendance_gps(event_id,a.id);
 end if;
 select * into r from public.attendance_records where id=r.id;
 result:=jsonb_build_object('record',app_private.attendance_json(r),'event_id',event_id,'request_id',request_id,
  'pending_review',exception_reason is not null,'message',coalesce(exception_reason,'Punch recorded'));
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details)
 values(p_company_id,a.id,'attendance.gps_recorded',r.id,result);
 perform app_private.finish_command(p_company_id,a.id,'attendance.punch',p_idempotency_key,result);
 return result;
end $$;

create or replace function public.get_my_attendance(p_company_id uuid)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare a public.company_memberships; e public.employees; r public.attendance_records; s public.attendance_sessions; settings jsonb; day date; ms public.attendance_manual_sessions;
begin
 a:=app_private.membership(p_company_id);
 if a.id is null then raise exception using errcode='42501',message='FORBIDDEN'; end if;
 settings:=public.get_attendance_settings(p_company_id); day:=(settings->>'company_today')::date;
 select * into e from public.employees where company_id=p_company_id and membership_id=a.id;
 select * into s from public.attendance_sessions where company_id=p_company_id and employee_id=e.id and closed_at is null;
 select * into ms from public.attendance_manual_sessions where company_id=p_company_id and employee_id=e.id and closed_at is null;
 select * into r from public.attendance_records where company_id=p_company_id and employee_id=e.id
  and ((s.id is not null and id=s.record_id) or (s.id is null and ((ms.id is not null and id=ms.record_id) or (ms.id is null and work_date=day))));
 return jsonb_build_object('settings',settings,'employee',case when e.id is not null then app_private.employee_json(e) end,
  'eligible',e.id is not null and e.status='active' and e.hire_date<=day and (e.end_date is null or e.end_date>=day),
  'record',case when r.id is not null then app_private.attendance_json(r) else '{}'::jsonb end,
  'manual_session',(select to_jsonb(m)||jsonb_build_object(
    'punch_in_local',to_char(m.punch_in_at at time zone r.timezone,'YYYY-MM-DD HH24:MI'),
    'punch_out_local',to_char(m.punch_out_at at time zone r.timezone,'YYYY-MM-DD HH24:MI'),
    'request_status',(select status from public.attendance_requests where id=m.request_id))
    from public.attendance_manual_sessions m where m.record_id=r.id),
  'open_session',s.id is not null,'pending',coalesce((select jsonb_agg(to_jsonb(q)) from public.attendance_requests q
   where company_id=p_company_id and employee_id=e.id and status='pending'),'[]'::jsonb));
end $$;

create or replace function public.list_attendance_requests(p_company_id uuid,p_status text default 'pending')
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare a public.company_memberships; result jsonb; begin
 a:=app_private.membership(p_company_id);
 if a.id is null then raise exception using errcode='42501',message='FORBIDDEN'; end if;
 if p_status is null or p_status not in ('pending','approved','rejected','cancelled') then
  raise exception using errcode='22023',message='INVALID_FILTER'; end if;
 select coalesce(jsonb_agg(item order by created_at),'[]'::jsonb) into result from (
 select q.created_at,to_jsonb(q)||jsonb_build_object('employee_name',e.full_name,'employee_code',e.employee_code,
  'work_date',r.work_date,'timezone',r.timezone,'record',app_private.attendance_json(r),
  'proposed_in_local',to_char(q.proposed_in at time zone r.timezone,'YYYY-MM-DD HH24:MI'),
  'proposed_out_local',to_char(q.proposed_out at time zone r.timezone,'YYYY-MM-DD HH24:MI'),
  'gps_event',(select to_jsonb(g) from public.attendance_gps_events g where g.id=q.gps_event_id),
  'admin_only',q.kind='manual_session' or exists(select 1 from public.attendance_manual_sessions where record_id=r.id),
  'can_review',a.role in ('admin','manager') and (a.role='admin' or (q.kind<>'manual_session' and not exists(select 1 from public.attendance_manual_sessions where record_id=r.id))) and q.submitted_by<>a.id and e.membership_id is distinct from a.id,
  'can_cancel',q.submitted_by=a.id) item
 from public.attendance_requests q join public.employees e on e.id=q.employee_id
 join public.attendance_records r on r.id=q.record_id
 where q.company_id=p_company_id and q.status=p_status order by q.created_at limit 200) items;
 return result;
end $$;

create or replace function public.get_attendance_detail(p_company_id uuid,p_employee_id uuid,p_date date)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare r public.attendance_records; result jsonb; begin
 if not app_private.can_read_employee(p_company_id,p_employee_id) then
  raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
 select * into r from public.attendance_records where company_id=p_company_id and employee_id=p_employee_id and work_date=p_date;
 select jsonb_build_object('employee',(select app_private.employee_json(e) from public.employees e where id=p_employee_id),
  'date',p_date,'record',case when r.id is null then '{}'::jsonb else app_private.attendance_json(r) end,
  'sessions',coalesce((select jsonb_agg(to_jsonb(s)) from public.attendance_sessions s where record_id=r.id),'[]'::jsonb),
  'manual_sessions',coalesce((select jsonb_agg(to_jsonb(m)) from public.attendance_manual_sessions m where record_id=r.id),'[]'::jsonb),
  'gps_events',coalesce((select jsonb_agg(to_jsonb(g) order by occurred_at) from public.attendance_gps_events g where record_id=r.id),'[]'::jsonb),
  'requests',coalesce((select jsonb_agg(to_jsonb(q)||jsonb_build_object('approval',
    (select to_jsonb(a) from public.attendance_approvals a where a.request_id=q.id)) order by created_at desc)
    from public.attendance_requests q where record_id=r.id),'[]'::jsonb)) into result;
 return result;
end $$;

notify pgrst, 'reload schema';
commit;
