begin;
create function app_private.apply_attendance_gps(p_event uuid,p_actor uuid)
returns void language plpgsql security definer set search_path='' as $$
declare g public.attendance_gps_events; r public.attendance_records; s public.attendance_sessions;
begin
 select * into g from public.attendance_gps_events where id=p_event;
 select * into r from public.attendance_records where id=g.record_id for update;
 if r.id is null or r.locked_at is not null then raise exception using errcode='42501',message='ATTENDANCE_LOCKED'; end if;
 if g.kind='in' then
  if r.status<>'unmarked' or r.effective_in is not null
   or exists(select 1 from public.attendance_sessions where company_id=g.company_id and employee_id=g.employee_id and (closed_at is null or record_id=r.id)) then
   raise exception using errcode='40001',message='ATTENDANCE_CONFLICT'; end if;
  if extract(epoch from (clock_timestamp()-g.occurred_at))/60>r.max_session_minutes then
   raise exception using errcode='22023',message='GPS_EXCEPTION_EXPIRED'; end if;
  insert into public.attendance_sessions(company_id,record_id,employee_id,punch_in_at,in_event_id)
  values(g.company_id,r.id,g.employee_id,g.occurred_at,g.id);
  update public.attendance_records set status='present',effective_in=g.occurred_at,
   row_version=row_version+1,updated_by=p_actor,updated_at=now() where id=r.id;
 else
  select * into s from public.attendance_sessions where record_id=r.id and closed_at is null for update;
  if s.id is null or g.occurred_at<s.punch_in_at or extract(epoch from(g.occurred_at-s.punch_in_at))/60>r.max_session_minutes then
   raise exception using errcode='22023',message='INVALID_PUNCH_SEQUENCE'; end if;
  update public.attendance_sessions set punch_out_at=g.occurred_at,closed_at=g.occurred_at,out_event_id=g.id where id=s.id;
  update public.attendance_records set effective_out=g.occurred_at,row_version=row_version+1,
   updated_by=p_actor,updated_at=now() where id=r.id;
 end if;
end $$;

create function public.punch_attendance(p_company_id uuid,p_kind text,p_latitude double precision,p_longitude double precision,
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

create function public.get_my_attendance(p_company_id uuid)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare a public.company_memberships; e public.employees; r public.attendance_records; s public.attendance_sessions; settings jsonb; day date;
begin
 a:=app_private.membership(p_company_id);
 if a.id is null then raise exception using errcode='42501',message='FORBIDDEN'; end if;
 settings:=public.get_attendance_settings(p_company_id); day:=(settings->>'company_today')::date;
 select * into e from public.employees where company_id=p_company_id and membership_id=a.id;
 select * into s from public.attendance_sessions where company_id=p_company_id and employee_id=e.id and closed_at is null;
 select * into r from public.attendance_records where company_id=p_company_id and employee_id=e.id
  and ((s.id is not null and id=s.record_id) or (s.id is null and work_date=day));
 return jsonb_build_object('settings',settings,'employee',case when e.id is not null then app_private.employee_json(e) end,
  'eligible',e.id is not null and e.status='active' and e.hire_date<=day and (e.end_date is null or e.end_date>=day),
  'record',case when r.id is not null then app_private.attendance_json(r) else '{}'::jsonb end,
  'open_session',s.id is not null,'pending',coalesce((select jsonb_agg(to_jsonb(q)) from public.attendance_requests q
   where company_id=p_company_id and employee_id=e.id and status='pending'),'[]'::jsonb));
end $$;
revoke all on function public.punch_attendance(uuid,text,double precision,double precision,numeric,uuid),
 public.get_my_attendance(uuid) from public,anon;
grant execute on function public.punch_attendance(uuid,text,double precision,double precision,numeric,uuid),
 public.get_my_attendance(uuid) to authenticated;
commit;
