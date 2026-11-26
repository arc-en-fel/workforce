-- Additive attendance foundation. Existing Auth/HR tables and policies are unchanged.
begin;

create table public.attendance_shifts (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.companies(id) on delete restrict,
 name text not null check(length(btrim(name)) between 2 and 80),
 expected_minutes integer not null check(expected_minutes between 1 and 1440),
 max_session_minutes integer not null check(max_session_minutes between expected_minutes and 2160),
 unique(company_id,id)
);
create table public.attendance_policies (
 company_id uuid primary key references public.companies(id) on delete restrict,
 shift_id uuid not null,
 gps_enabled boolean not null default false,
 max_accuracy_m numeric not null default 100 check(max_accuracy_m between 5 and 500),
 row_version bigint not null default 1,
 updated_by uuid not null, updated_at timestamptz not null default now(),
 foreign key(company_id,shift_id) references public.attendance_shifts(company_id,id),
 foreign key(company_id,updated_by) references public.company_memberships(company_id,id)
);
create table public.attendance_workplaces (
 company_id uuid not null, branch_id uuid not null,
 latitude double precision not null check(latitude between -90 and 90),
 longitude double precision not null check(longitude between -180 and 180),
 radius_m numeric not null check(radius_m between 20 and 10000),
 is_active boolean not null default true, row_version bigint not null default 1,
 updated_by uuid not null, updated_at timestamptz not null default now(),
 primary key(company_id,branch_id),
 foreign key(company_id,branch_id) references public.branches(company_id,id),
 foreign key(company_id,updated_by) references public.company_memberships(company_id,id)
);
create table public.attendance_records (
 id uuid primary key default gen_random_uuid(), company_id uuid not null, employee_id uuid not null,
 work_date date not null, timezone text not null,
 status text not null default 'unmarked' check(status in ('unmarked','present','half_day','absent')),
 effective_in timestamptz, effective_out timestamptz,
 expected_minutes integer not null check(expected_minutes between 1 and 1440),
 max_session_minutes integer not null check(max_session_minutes between expected_minutes and 2160),
 row_version bigint not null default 1, locked_at timestamptz,
 updated_by uuid not null, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique(company_id,id), unique(company_id,employee_id,work_date),
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,updated_by) references public.company_memberships(company_id,id),
 check(effective_out is null or (effective_in is not null and effective_out>=effective_in)),
 check(status<>'absent' or (effective_in is null and effective_out is null))
);
create index attendance_company_day on public.attendance_records(company_id,work_date,employee_id);
create table public.attendance_gps_events (
 id uuid primary key default gen_random_uuid(), company_id uuid not null, record_id uuid not null, employee_id uuid not null,
 actor_id uuid not null, kind text not null check(kind in ('in','out')),
 occurred_at timestamptz not null, latitude double precision not null check(latitude between -90 and 90),
 longitude double precision not null check(longitude between -180 and 180),
 accuracy_m numeric not null check(accuracy_m>=0 and accuracy_m<=100000),
 workplace_branch_id uuid not null, workplace_latitude double precision not null,
 workplace_longitude double precision not null, workplace_radius_m numeric not null,
 distance_m numeric not null, exception_reason text,
 foreign key(company_id,record_id) references public.attendance_records(company_id,id),
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,actor_id) references public.company_memberships(company_id,id),
 foreign key(company_id,workplace_branch_id) references public.branches(company_id,id),
 unique(company_id,id)
);
create table public.attendance_sessions (
 id uuid primary key default gen_random_uuid(), company_id uuid not null, record_id uuid not null,
 employee_id uuid not null, punch_in_at timestamptz not null, punch_out_at timestamptz, closed_at timestamptz,
 in_event_id uuid not null, out_event_id uuid,
 unique(record_id), unique(company_id,id),
 foreign key(company_id,record_id) references public.attendance_records(company_id,id),
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,in_event_id) references public.attendance_gps_events(company_id,id),
 foreign key(company_id,out_event_id) references public.attendance_gps_events(company_id,id),
 check(punch_out_at is null or punch_out_at>=punch_in_at)
);
create unique index attendance_one_open_session on public.attendance_sessions(company_id,employee_id) where closed_at is null;
create table public.attendance_requests (
 id uuid primary key default gen_random_uuid(), company_id uuid not null, record_id uuid not null, employee_id uuid not null,
 kind text not null check(kind in ('correction','location_exception')),
 status text not null default 'pending' check(status in ('pending','approved','rejected','cancelled')),
 proposed_status text check(proposed_status in ('present','half_day','absent')),
 proposed_in timestamptz, proposed_out timestamptz, gps_event_id uuid,
 expected_version bigint not null, reason text not null check(length(btrim(reason)) between 5 and 500),
 submitted_by uuid not null, created_at timestamptz not null default now(), decided_at timestamptz,
 foreign key(company_id,record_id) references public.attendance_records(company_id,id),
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,submitted_by) references public.company_memberships(company_id,id),
 foreign key(company_id,gps_event_id) references public.attendance_gps_events(company_id,id),
 unique(company_id,id),
 check((kind='correction' and proposed_status is not null and gps_event_id is null) or
       (kind='location_exception' and proposed_status is null and gps_event_id is not null))
);
create unique index attendance_one_pending_request on public.attendance_requests(record_id) where status='pending';
create index attendance_request_queue on public.attendance_requests(company_id,status,created_at);
create table public.attendance_approvals (
 id uuid primary key default gen_random_uuid(), company_id uuid not null, request_id uuid not null unique,
 employee_id uuid not null, decided_by uuid not null, decision text not null check(decision in ('approved','rejected')),
 reason text not null check(length(btrim(reason)) between 3 and 500),
 created_at timestamptz not null default now(),
 foreign key(company_id,request_id) references public.attendance_requests(company_id,id),
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,decided_by) references public.company_memberships(company_id,id)
);
create trigger attendance_evidence_immutable before update or delete on public.attendance_gps_events
 for each row execute function app_private.prevent_audit_mutation();
create trigger attendance_decision_immutable before update or delete on public.attendance_approvals
 for each row execute function app_private.prevent_audit_mutation();

-- Clients may read only their existing authorized scope. All writes use RPCs.
do $$ declare t text; begin
 foreach t in array array['attendance_shifts','attendance_policies','attendance_workplaces','attendance_records',
  'attendance_gps_events','attendance_sessions','attendance_requests','attendance_approvals'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('revoke all on public.%I from anon,authenticated',t);
  execute format('grant select on public.%I to authenticated',t);
 end loop;
 foreach t in array array['attendance_shifts','attendance_policies','attendance_workplaces'] loop
  execute format('create policy attendance_read on public.%I for select to authenticated using ((app_private.membership(company_id)).id is not null)',t);
 end loop;
 foreach t in array array['attendance_records','attendance_gps_events','attendance_sessions','attendance_requests','attendance_approvals'] loop
  execute format('create policy attendance_read on public.%I for select to authenticated using (app_private.can_read_employee(company_id,employee_id))',t);
 end loop;
end $$;

create function app_private.attendance_actor(p_company uuid)
returns public.company_memberships language plpgsql security definer set search_path='' as $$
declare a public.company_memberships; begin
 perform 1 from public.companies where id=p_company for update;
 a:=app_private.membership(p_company);
 if a.id is null then raise exception using errcode='42501',message='FORBIDDEN'; end if;
 return a;
end $$;
create function app_private.attendance_day(p_company uuid,p_employee uuid,p_day date,p_actor uuid)
returns public.attendance_records language plpgsql security definer set search_path='' as $$
declare e public.employees; d public.attendance_records; zone text; target integer:=480; maximum integer:=1440;
begin
 select * into e from public.employees where company_id=p_company and id=p_employee;
 select timezone into zone from public.companies where id=p_company;
 if e.id is null or not app_private.can_read_employee(p_company,p_employee) then
  raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
 if p_day is null or p_day>(statement_timestamp() at time zone zone)::date or p_day<e.hire_date
  or (e.end_date is not null and p_day>e.end_date) then
  raise exception using errcode='22023',message='INVALID_ATTENDANCE_DATE'; end if;
 select s.expected_minutes,s.max_session_minutes into target,maximum from public.attendance_policies p
  join public.attendance_shifts s on s.company_id=p.company_id and s.id=p.shift_id where p.company_id=p_company;
 insert into public.attendance_records(company_id,employee_id,work_date,timezone,expected_minutes,max_session_minutes,updated_by)
 values(p_company,p_employee,p_day,zone,coalesce(target,480),coalesce(maximum,1440),p_actor)
 on conflict(company_id,employee_id,work_date) do nothing;
 select * into d from public.attendance_records where company_id=p_company and employee_id=p_employee and work_date=p_day for update;
 if d.locked_at is not null then raise exception using errcode='42501',message='ATTENDANCE_LOCKED'; end if;
 return d;
end $$;
create function app_private.attendance_validate_times(p_day date,p_zone text,p_status text,p_in timestamptz,p_out timestamptz,p_max integer)
returns void language plpgsql set search_path='' as $$
begin
 if p_status is null or p_status not in ('present','half_day','absent') then
  raise exception using errcode='22023',message='INVALID_ATTENDANCE_STATUS'; end if;
 if (p_in is null)<>(p_out is null) or
  (p_in is not null and (p_status='absent' or p_out<=p_in or p_out>statement_timestamp()
   or (p_in at time zone p_zone)::date<>p_day or extract(epoch from (p_out-p_in))/60>p_max)) then
  raise exception using errcode='22023',message='INVALID_ATTENDANCE_TIMES'; end if;
end $$;
create function app_private.attendance_json(d public.attendance_records)
returns jsonb language sql stable set search_path='' as $$
 select to_jsonb(d)||jsonb_build_object(
  'punch_in_local',to_char(d.effective_in at time zone d.timezone,'YYYY-MM-DD HH24:MI'),
  'punch_out_local',to_char(d.effective_out at time zone d.timezone,'YYYY-MM-DD HH24:MI'),
  'worked_minutes',case when d.effective_out is not null then floor(extract(epoch from (d.effective_out-d.effective_in))/60)::int end,
  'overtime_minutes',case when d.effective_out is not null then greatest(0,floor(extract(epoch from (d.effective_out-d.effective_in))/60)::int-d.expected_minutes) else 0 end)
$$;
commit;
