-- LOCAL ONLY. Depends on the pending manual-attendance migration.
begin;
do $$ begin
 if to_regclass('public.attendance_manual_sessions') is null then raise exception 'MANUAL_ATTENDANCE_MIGRATION_REQUIRED'; end if;
end $$;
create table public.work_calendars (
 company_id uuid primary key references public.companies(id),
 weekly_offs integer[] not null check(weekly_offs <@ array[0,1,2,3,4,5,6] and cardinality(weekly_offs)<7),
 row_version bigint not null default 1,updated_by uuid not null,updated_at timestamptz not null default now(),
 foreign key(company_id,updated_by) references public.company_memberships(company_id,id)
);
create table public.company_holidays (
 id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id),
 holiday_date date not null,name text not null check(length(btrim(name)) between 2 and 120),
 row_version bigint not null default 1,created_by uuid not null,
 unique(company_id,holiday_date),unique(company_id,id),
 foreign key(company_id,created_by) references public.company_memberships(company_id,id)
);
create table public.leave_types (
 id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id),
 code text not null check(code~'^[A-Z0-9_-]{1,30}$'),name text not null check(length(btrim(name)) between 2 and 80),
 unique(company_id,id),unique(company_id,code)
);
create table public.leave_policy_versions (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,type_id uuid not null,version bigint not null,
 effective_from date not null,effective_to date not null check(effective_to>=effective_from),
 paid boolean not null,balance_required boolean not null,allow_negative boolean not null,
 check(balance_required or allow_negative),
 annual_entitlement numeric(9,2) not null check(annual_entitlement between 0 and 9999),
 accrual_frequency text not null check(accrual_frequency in ('none','annual','monthly')),
 carry_forward_limit numeric(9,2) not null check(carry_forward_limit between 0 and 9999),
 maximum_balance numeric(9,2) not null check(maximum_balance between 0 and 9999),
 expiry_days integer check(expiry_days between 0 and 366),
 minimum_service_days integer not null check(minimum_service_days between 0 and 3650),
 minimum_notice_days integer not null check(minimum_notice_days between 0 and 365),
 document_required boolean not null,half_day_allowed boolean not null,
 approval_route text not null check(approval_route in ('admin','manager','manager_admin')),
 admin_override_allowed boolean not null,count_weekly_offs boolean not null,count_holidays boolean not null,
 created_by uuid not null,created_at timestamptz not null default now(),
 unique(company_id,id),unique(type_id,version),
 foreign key(company_id,type_id) references public.leave_types(company_id,id),
 foreign key(company_id,created_by) references public.company_memberships(company_id,id)
);
create table public.leave_accounts (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,employee_id uuid not null,policy_id uuid not null,type_id uuid not null,
 cycle_start date not null,cycle_end date not null,
 check(extract(day from cycle_start)=1 and cycle_end=(cycle_start+interval '1 year'-interval '1 day')::date),
 created_by uuid not null,created_at timestamptz not null default now(),
 unique(company_id,id),unique(company_id,employee_id,type_id,cycle_start),
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,policy_id) references public.leave_policy_versions(company_id,id),
 foreign key(company_id,type_id) references public.leave_types(company_id,id),
 foreign key(company_id,created_by) references public.company_memberships(company_id,id)
);
create table public.leave_attachments (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,employee_id uuid not null,
 uploaded_by uuid not null,object_name text not null unique,original_name text not null check(length(original_name) between 1 and 160),
 content_type text not null check(content_type in ('application/pdf','image/jpeg','image/png')),
 byte_size integer not null check(byte_size between 1 and 5242880),created_at timestamptz not null default now(),
 unique(company_id,id),
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,uploaded_by) references public.company_memberships(company_id,id)
);
create table public.leave_requests (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,employee_id uuid not null,account_id uuid not null,
 start_date date not null,end_date date not null check(end_date>=start_date and end_date-start_date<366),
 day_part text not null check(day_part in ('full','am','pm')),
 units numeric(9,2) not null check(units>0 and units<=366),
 status text not null default 'pending' check(status in ('pending','approved','rejected','cancelled')),
 current_step integer not null default 1 check(current_step in (1,2)),
 reason text not null check(length(btrim(reason)) between 5 and 1000),attachment_id uuid,
 policy_snapshot jsonb not null,submitted_by uuid not null,created_at timestamptz not null default now(),row_version bigint not null default 1,
 unique(company_id,id),
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,account_id) references public.leave_accounts(company_id,id),
 foreign key(company_id,attachment_id) references public.leave_attachments(company_id,id),
 foreign key(company_id,submitted_by) references public.company_memberships(company_id,id)
);
create unique index leave_document_once on public.leave_requests(attachment_id) where attachment_id is not null;
create index leave_request_scope on public.leave_requests(company_id,employee_id,status,start_date);
create table public.leave_request_days (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,employee_id uuid not null,request_id uuid not null,
 work_date date not null,day_part text not null check(day_part in ('full','am','pm')),
 units numeric(3,2) not null check(units in (0.5,1)),paid boolean not null,
 state text not null check(state in ('reserved','approved','released')),
 unique(request_id,work_date),
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,request_id) references public.leave_requests(company_id,id)
);
create index leave_day_scope on public.leave_request_days(company_id,employee_id,work_date,state);
create table public.leave_ledger (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,employee_id uuid not null,account_id uuid not null,request_id uuid,
 kind text not null check(kind in ('opening','accrual','reservation','consumption','release','reversal','carry_in','carry_out','expiration','adjustment','comp_off')),
 balance_delta numeric(10,2) not null,reserved_delta numeric(10,2) not null,
 effective_date date not null,source_key text not null check(length(source_key) between 1 and 160),
 reason text not null check(length(btrim(reason)) between 5 and 1000),actor_id uuid not null,created_at timestamptz not null default now(),
 unique(account_id,source_key),
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,account_id) references public.leave_accounts(company_id,id),
 foreign key(company_id,request_id) references public.leave_requests(company_id,id),
 foreign key(company_id,actor_id) references public.company_memberships(company_id,id)
);
create index leave_balance_account on public.leave_ledger(account_id,effective_date);
create table public.leave_decisions (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,employee_id uuid not null,request_id uuid not null,
 step integer not null,decision text not null check(decision in ('approved','rejected','cancelled','override_approved','override_rejected')),
 actor_id uuid not null,reason text not null check(length(btrim(reason)) between 3 and 1000),created_at timestamptz not null default now(),
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,request_id) references public.leave_requests(company_id,id),
 foreign key(company_id,actor_id) references public.company_memberships(company_id,id)
);
create table public.workforce_period_locks (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,employee_id uuid not null,
 start_date date not null,end_date date not null check(end_date>=start_date),source_id uuid not null,
 created_by uuid not null,created_at timestamptz not null default now(),unique(source_id,employee_id),
 foreign key(company_id,employee_id) references public.employees(company_id,id),
 foreign key(company_id,created_by) references public.company_memberships(company_id,id)
);
do $$ declare t text;begin
 foreach t in array array['work_calendars','company_holidays','leave_types','leave_policy_versions','leave_accounts','leave_attachments','leave_requests','leave_request_days','leave_ledger','leave_decisions','workforce_period_locks'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select on public.%I to authenticated',t);
  if t=any(array['work_calendars','company_holidays','leave_types','leave_policy_versions']) then
   execute format('create policy scoped_read on public.%I for select to authenticated using ((app_private.membership(company_id)).id is not null)',t);
  else
   execute format('create policy scoped_read on public.%I for select to authenticated using (app_private.can_read_employee(company_id,employee_id))',t);
  end if;
 end loop;
 foreach t in array array['leave_policy_versions','leave_accounts','leave_attachments','leave_ledger','leave_decisions','workforce_period_locks'] loop
  execute format('create trigger retained_history before update or delete on public.%I for each row execute function app_private.prevent_audit_mutation()',t);
 end loop;
end $$;
create function app_private.company_today(p_company uuid) returns date language sql stable security definer set search_path='' as $$
 select (statement_timestamp() at time zone timezone)::date from public.companies where id=p_company and (app_private.membership(p_company)).id is not null
$$;
create function app_private.leave_balance(p_account uuid) returns jsonb language sql stable security invoker set search_path='' as $$
 select jsonb_build_object('balance',coalesce(sum(balance_delta),0),'reserved',coalesce(sum(reserved_delta),0),
 'available',coalesce(sum(balance_delta-reserved_delta),0),
 'used',coalesce(-sum(balance_delta) filter(where kind in ('consumption','reversal')),0)) from public.leave_ledger where account_id=p_account
$$;
create function app_private.assert_work_unlocked(p_company uuid,p_employee uuid,p_from date,p_to date) returns void
language plpgsql security definer set search_path='' as $$ begin
 if exists(select 1 from public.workforce_period_locks where company_id=p_company and employee_id=p_employee and daterange(start_date,end_date,'[]')&&daterange(p_from,p_to,'[]'))
 or exists(select 1 from public.attendance_records where company_id=p_company and employee_id=p_employee and work_date between p_from and p_to and locked_at is not null) then
 raise exception using errcode='42501',message='PAYROLL_PERIOD_LOCKED';end if;
end $$;
-- Replaced by private Storage integration. Required documents fail closed first.
create function app_private.leave_attachment_ready(p_attachment uuid) returns boolean language sql stable set search_path='' as $$ select false $$;
create function app_private.assert_leave_attendance(p_company uuid,p_employee uuid,p_date date,p_units numeric) returns void
language plpgsql security definer set search_path='' as $$
declare r public.attendance_records;begin
 select * into r from public.attendance_records where company_id=p_company and employee_id=p_employee and work_date=p_date;
 if exists(select 1 from public.attendance_requests where record_id=r.id and status='pending')
 or exists(select 1 from public.attendance_sessions where record_id=r.id and closed_at is null)
 or exists(select 1 from public.attendance_manual_sessions where record_id=r.id and closed_at is null) then raise exception using errcode='22023',message='RESOLVE_ATTENDANCE_BEFORE_LEAVE';end if;
 if (r.status='present' and p_units>0) or (r.status='half_day' and p_units>0.5) or (p_units=1 and r.effective_in is not null)
 or (p_units=0.5 and r.effective_out is not null and extract(epoch from(r.effective_out-r.effective_in))/60>r.expected_minutes/2.0) then raise exception using errcode='22023',message='LEAVE_ATTENDANCE_CONFLICT';end if;
end $$;
create function app_private.protect_work_day() returns trigger language plpgsql security definer set search_path='' as $$
declare units numeric;begin
 -- The existing locked_at check belongs to commands: setting the lock itself
 -- remains possible. New payroll-period locks close even previously empty days.
 if exists(select 1 from public.workforce_period_locks where company_id=new.company_id and employee_id=new.employee_id and new.work_date between start_date and end_date) then raise exception using errcode='42501',message='PAYROLL_PERIOD_LOCKED';end if;
 select coalesce(sum(d.units),0) into units from public.leave_request_days d where company_id=new.company_id and employee_id=new.employee_id and work_date=new.work_date and state='approved';
 if (new.status='present' and units>0) or (new.status='half_day' and units>0.5) or (units=1 and new.effective_in is not null)
 or (units=0.5 and new.effective_out is not null and extract(epoch from(new.effective_out-new.effective_in))/60>new.expected_minutes/2.0) then raise exception using errcode='22023',message='LEAVE_ATTENDANCE_CONFLICT';end if;
 return new;
end $$;
create trigger workforce_effective_attendance_guard before insert or update on public.attendance_records for each row execute function app_private.protect_work_day();
create function public.get_effective_work_day(p_company_id uuid,p_employee_id uuid,p_date date) returns jsonb
language plpgsql stable security invoker set search_path='' as $$
declare r public.attendance_records;paid numeric;unpaid numeric;part numeric;work numeric;begin
 if not app_private.can_read_employee(p_company_id,p_employee_id) then raise exception using errcode='42501',message='FORBIDDEN';end if;
 select * into r from public.attendance_records where company_id=p_company_id and employee_id=p_employee_id and work_date=p_date;
 select coalesce(sum(units) filter(where d.paid),0),coalesce(sum(units) filter(where not d.paid),0) into paid,unpaid from public.leave_request_days d where company_id=p_company_id and employee_id=p_employee_id and work_date=p_date and state='approved';
 part:=paid+unpaid;work:=case r.status when 'present' then 1 when 'half_day' then 0.5 else 0 end;
 return jsonb_build_object('date',p_date,'attendance',case when r.id is null then '{}'::jsonb else app_private.attendance_json(r) end,
 'effective_status',case when part=1 then case when paid=1 then 'paid_leave' when unpaid=1 then 'unpaid_leave' else 'mixed_leave' end when part>0 then 'half_day_leave' else coalesce(r.status,'unmarked') end,
 'work_units',work,'paid_leave_units',paid,'unpaid_leave_units',unpaid,'payable_units',least(1,work+paid),
 'pending_attendance',exists(select 1 from public.attendance_requests where record_id=r.id and status='pending'),
 'pending_leave',exists(select 1 from public.leave_request_days where company_id=p_company_id and employee_id=p_employee_id and work_date=p_date and state='reserved'),
 'leave_sources',coalesce((select jsonb_agg(jsonb_build_object('request_id',request_id,'units',units,'paid',d.paid,'day_part',day_part)) from public.leave_request_days d where company_id=p_company_id and employee_id=p_employee_id and work_date=p_date and state='approved'),'[]'));
end $$;
grant execute on function app_private.company_today(uuid),app_private.leave_balance(uuid),public.get_effective_work_day(uuid,uuid,date) to authenticated;
revoke all on function app_private.assert_work_unlocked(uuid,uuid,date,date),app_private.assert_leave_attendance(uuid,uuid,date,numeric),app_private.protect_work_day(),app_private.leave_attachment_ready(uuid) from public,anon,authenticated;
commit;
