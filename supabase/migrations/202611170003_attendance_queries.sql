begin;
grant execute on function app_private.attendance_json(public.attendance_records) to authenticated;

create function public.get_attendance_settings(p_company_id uuid)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare result jsonb; zone text; begin
 if (app_private.membership(p_company_id)).id is null then raise exception using errcode='42501',message='FORBIDDEN'; end if;
 select timezone into zone from public.companies where id=p_company_id;
 select jsonb_build_object('company_today',(statement_timestamp() at time zone zone)::date,'timezone',zone,
  'policy', (select to_jsonb(p)||jsonb_build_object('expected_minutes',s.expected_minutes,'max_session_minutes',s.max_session_minutes)
   from public.attendance_policies p join public.attendance_shifts s on s.id=p.shift_id where p.company_id=p_company_id),
  'workplaces',coalesce((select jsonb_agg(to_jsonb(w)) from public.attendance_workplaces w where company_id=p_company_id),'[]'::jsonb),
  'branches',coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',name,'is_active',is_active) order by name)
   from public.branches where company_id=p_company_id),'[]'::jsonb)) into result;
 return result;
end $$;

create function public.list_attendance_day(p_company_id uuid,p_date date default null,p_search text default '',
 p_branch_id uuid default null,p_status text default 'all',p_offset integer default 0,p_limit integer default 50)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare day date; zone text; result jsonb; begin
 if (app_private.membership(p_company_id)).id is null then raise exception using errcode='42501',message='FORBIDDEN'; end if;
 select timezone into zone from public.companies where id=p_company_id;
 day:=coalesce(p_date,(statement_timestamp() at time zone zone)::date);
 if p_limit is null or p_limit not between 1 and 100 or p_offset is null or p_offset<0 or p_offset>100000
  or p_status is null or p_status not in ('all','unmarked','present','half_day','absent')
  or p_search is null or length(p_search)>100 then raise exception using errcode='22023',message='INVALID_FILTER'; end if;
 with scoped as (
  select e.id,e.full_name,e.employee_code,e.branch_id,b.name branch_name,e.status employee_status,
   coalesce(r.status,'unmarked') attendance_status,
   coalesce(app_private.attendance_json(r),'{}'::jsonb) record,
   r.effective_in,r.effective_out,
   coalesce((select count(*) from public.attendance_requests q where q.record_id=r.id and q.status='pending'),0) pending
  from public.employees e left join public.branches b on b.id=e.branch_id
   left join public.attendance_records r on r.company_id=e.company_id and r.employee_id=e.id and r.work_date=day
  where e.company_id=p_company_id and e.hire_date<=day and (e.end_date is null or e.end_date>=day)
   and (p_branch_id is null or e.branch_id=p_branch_id)
   and (p_search='' or strpos(lower(e.full_name||' '||e.employee_code),lower(p_search))>0)
 ), filtered as (select * from scoped where p_status='all' or attendance_status=p_status),
 page as (select * from filtered order by lower(full_name),id limit p_limit offset p_offset)
 select jsonb_build_object('date',day,'timezone',zone,'total',(select count(*) from filtered),
  'pending_total',(select count(*) from public.attendance_requests where company_id=p_company_id and status='pending'),
  'summary',(select jsonb_build_object('present',count(*) filter(where attendance_status='present'),
   'absent',count(*) filter(where attendance_status='absent'),'half_day',count(*) filter(where attendance_status='half_day'),
   'unmarked',count(*) filter(where attendance_status='unmarked'),'leave',null,'leave_enabled',false,
   'punch_ins',count(effective_in),'punch_outs',count(effective_out),'pending',coalesce(sum(pending),0),
   'overtime_minutes',coalesce(sum((record->>'overtime_minutes')::int),0)) from scoped),
  'items',coalesce((select jsonb_agg(to_jsonb(page)) from page),'[]'::jsonb)) into result;
 return result;
end $$;

create function public.get_attendance_history(p_company_id uuid,p_employee_id uuid,p_from date,p_to date)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare result jsonb; zone text; begin
 if not app_private.can_read_employee(p_company_id,p_employee_id) then
  raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
 if p_from is null or p_to is null or p_to<p_from or p_to-p_from>92 then
  raise exception using errcode='22023',message='INVALID_DATE_RANGE'; end if;
 select timezone into zone from public.companies where id=p_company_id;
 select jsonb_build_object('employee',(select app_private.employee_json(e) from public.employees e where id=p_employee_id),
  'timezone',zone,'items',coalesce((select jsonb_agg(jsonb_build_object('date',g.day::date,'record',
    coalesce(app_private.attendance_json(r),'{}'::jsonb)) order by g.day desc)
   from generate_series(p_from::timestamp,p_to::timestamp,interval '1 day') g(day)
   left join public.attendance_records r on r.company_id=p_company_id and r.employee_id=p_employee_id and r.work_date=g.day::date
   where g.day::date<=(statement_timestamp() at time zone zone)::date
    and exists(select 1 from public.employees e where e.id=p_employee_id and e.hire_date<=g.day::date
     and (e.end_date is null or e.end_date>=g.day::date))),'[]'::jsonb)) into result;
 return result;
end $$;

create function public.list_attendance_requests(p_company_id uuid,p_status text default 'pending')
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
  'can_review',a.role in ('admin','manager') and q.submitted_by<>a.id and e.membership_id is distinct from a.id,
  'can_cancel',q.submitted_by=a.id) item
 from public.attendance_requests q join public.employees e on e.id=q.employee_id
 join public.attendance_records r on r.id=q.record_id
 where q.company_id=p_company_id and q.status=p_status order by q.created_at limit 200) items;
 return result;
end $$;

create function public.get_attendance_detail(p_company_id uuid,p_employee_id uuid,p_date date)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare r public.attendance_records; result jsonb; begin
 if not app_private.can_read_employee(p_company_id,p_employee_id) then
  raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
 select * into r from public.attendance_records where company_id=p_company_id and employee_id=p_employee_id and work_date=p_date;
 select jsonb_build_object('employee',(select app_private.employee_json(e) from public.employees e where id=p_employee_id),
  'date',p_date,'record',case when r.id is null then '{}'::jsonb else app_private.attendance_json(r) end,
  'sessions',coalesce((select jsonb_agg(to_jsonb(s)) from public.attendance_sessions s where record_id=r.id),'[]'::jsonb),
  'gps_events',coalesce((select jsonb_agg(to_jsonb(g) order by occurred_at) from public.attendance_gps_events g where record_id=r.id),'[]'::jsonb),
  'requests',coalesce((select jsonb_agg(to_jsonb(q)||jsonb_build_object('approval',
    (select to_jsonb(a) from public.attendance_approvals a where a.request_id=q.id)) order by created_at desc)
    from public.attendance_requests q where record_id=r.id),'[]'::jsonb)) into result;
 return result;
end $$;

revoke all on function public.get_attendance_settings(uuid),public.list_attendance_day(uuid,date,text,uuid,text,integer,integer),
 public.get_attendance_history(uuid,uuid,date,date),public.list_attendance_requests(uuid,text),
 public.get_attendance_detail(uuid,uuid,date) from public,anon;
grant execute on function public.get_attendance_settings(uuid),public.list_attendance_day(uuid,date,text,uuid,text,integer,integer),
 public.get_attendance_history(uuid,uuid,date,date),public.list_attendance_requests(uuid,text),
 public.get_attendance_detail(uuid,uuid,date) to authenticated;
commit;
