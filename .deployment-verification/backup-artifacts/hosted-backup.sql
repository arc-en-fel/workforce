


SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE SCHEMA IF NOT EXISTS "app_private";


ALTER SCHEMA "app_private" OWNER TO "postgres";


COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE EXTENSION IF NOT EXISTS "pg_stat_statements" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "pgcrypto" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "supabase_vault" WITH SCHEMA "vault";






CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA "extensions";






CREATE OR REPLACE FUNCTION "app_private"."apply_attendance_gps"("p_event" "uuid", "p_actor" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "app_private"."apply_attendance_gps"("p_event" "uuid", "p_actor" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."assert_leave_attendance"("p_company" "uuid", "p_employee" "uuid", "p_date" "date", "p_units" numeric) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare r public.attendance_records;begin
 select * into r from public.attendance_records where company_id=p_company and employee_id=p_employee and work_date=p_date;
 if exists(select 1 from public.attendance_requests where record_id=r.id and status='pending')
 or exists(select 1 from public.attendance_sessions where record_id=r.id and closed_at is null)
 or exists(select 1 from public.attendance_manual_sessions where record_id=r.id and closed_at is null) then raise exception using errcode='22023',message='RESOLVE_ATTENDANCE_BEFORE_LEAVE';end if;
 if (r.status='present' and p_units>0) or (r.status='half_day' and p_units>0.5) or (p_units=1 and r.effective_in is not null)
 or (p_units=0.5 and r.effective_out is not null and extract(epoch from(r.effective_out-r.effective_in))/60>r.expected_minutes/2.0) then raise exception using errcode='22023',message='LEAVE_ATTENDANCE_CONFLICT';end if;
end $$;


ALTER FUNCTION "app_private"."assert_leave_attendance"("p_company" "uuid", "p_employee" "uuid", "p_date" "date", "p_units" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."assert_work_unlocked"("p_company" "uuid", "p_employee" "uuid", "p_from" "date", "p_to" "date") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ begin
 if exists(select 1 from public.workforce_period_locks where company_id=p_company and employee_id=p_employee and daterange(start_date,end_date,'[]')&&daterange(p_from,p_to,'[]'))
 or exists(select 1 from public.attendance_records where company_id=p_company and employee_id=p_employee and work_date between p_from and p_to and locked_at is not null) then
 raise exception using errcode='42501',message='PAYROLL_PERIOD_LOCKED';end if;
end $$;


ALTER FUNCTION "app_private"."assert_work_unlocked"("p_company" "uuid", "p_employee" "uuid", "p_from" "date", "p_to" "date") OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."company_memberships" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "user_id" "uuid",
    "display_name" "text" NOT NULL,
    "role" "text" NOT NULL,
    "status" "text" DEFAULT 'active'::"text" NOT NULL,
    "row_version" bigint DEFAULT 1 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "company_memberships_check" CHECK ((("status" <> 'active'::"text") OR ("user_id" IS NOT NULL))),
    CONSTRAINT "company_memberships_display_name_check" CHECK ((("length"("btrim"("display_name")) >= 1) AND ("length"("btrim"("display_name")) <= 120))),
    CONSTRAINT "company_memberships_role_check" CHECK (("role" = ANY (ARRAY['admin'::"text", 'manager'::"text", 'employee'::"text"]))),
    CONSTRAINT "company_memberships_status_check" CHECK (("status" = ANY (ARRAY['active'::"text", 'disabled'::"text"])))
);


ALTER TABLE "public"."company_memberships" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."attendance_actor"("p_company" "uuid") RETURNS "public"."company_memberships"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships; begin
 perform 1 from public.companies where id=p_company for update;
 a:=app_private.membership(p_company);
 if a.id is null then raise exception using errcode='42501',message='FORBIDDEN'; end if;
 return a;
end $$;


ALTER FUNCTION "app_private"."attendance_actor"("p_company" "uuid") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."attendance_records" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "work_date" "date" NOT NULL,
    "timezone" "text" NOT NULL,
    "status" "text" DEFAULT 'unmarked'::"text" NOT NULL,
    "effective_in" timestamp with time zone,
    "effective_out" timestamp with time zone,
    "expected_minutes" integer NOT NULL,
    "max_session_minutes" integer NOT NULL,
    "row_version" bigint DEFAULT 1 NOT NULL,
    "locked_at" timestamp with time zone,
    "updated_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "attendance_records_check" CHECK ((("max_session_minutes" >= "expected_minutes") AND ("max_session_minutes" <= 2160))),
    CONSTRAINT "attendance_records_check1" CHECK ((("effective_out" IS NULL) OR (("effective_in" IS NOT NULL) AND ("effective_out" >= "effective_in")))),
    CONSTRAINT "attendance_records_check2" CHECK ((("status" <> 'absent'::"text") OR (("effective_in" IS NULL) AND ("effective_out" IS NULL)))),
    CONSTRAINT "attendance_records_expected_minutes_check" CHECK ((("expected_minutes" >= 1) AND ("expected_minutes" <= 1440))),
    CONSTRAINT "attendance_records_status_check" CHECK (("status" = ANY (ARRAY['unmarked'::"text", 'present'::"text", 'half_day'::"text", 'absent'::"text"])))
);


ALTER TABLE "public"."attendance_records" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."attendance_day"("p_company" "uuid", "p_employee" "uuid", "p_day" "date", "p_actor" "uuid") RETURNS "public"."attendance_records"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "app_private"."attendance_day"("p_company" "uuid", "p_employee" "uuid", "p_day" "date", "p_actor" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."attendance_json"("d" "public"."attendance_records") RETURNS "jsonb"
    LANGUAGE "sql" STABLE
    SET "search_path" TO ''
    AS $$
 select to_jsonb(d)||jsonb_build_object(
  'punch_in_local',to_char(d.effective_in at time zone d.timezone,'YYYY-MM-DD HH24:MI'),
  'punch_out_local',to_char(d.effective_out at time zone d.timezone,'YYYY-MM-DD HH24:MI'),
  'worked_minutes',case when d.effective_out is not null then floor(extract(epoch from (d.effective_out-d.effective_in))/60)::int end,
  'overtime_minutes',case when d.effective_out is not null then greatest(0,floor(extract(epoch from (d.effective_out-d.effective_in))/60)::int-d.expected_minutes) else 0 end)
$$;


ALTER FUNCTION "app_private"."attendance_json"("d" "public"."attendance_records") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."attendance_validate_times"("p_day" "date", "p_zone" "text", "p_status" "text", "p_in" timestamp with time zone, "p_out" timestamp with time zone, "p_max" integer) RETURNS "void"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
begin
 if p_status is null or p_status not in ('present','half_day','absent') then
  raise exception using errcode='22023',message='INVALID_ATTENDANCE_STATUS'; end if;
 if (p_in is null)<>(p_out is null) or
  (p_in is not null and (p_status='absent' or p_out<=p_in or p_out>clock_timestamp()
   or (p_in at time zone p_zone)::date<>p_day or extract(epoch from (p_out-p_in))/60>p_max)) then
  raise exception using errcode='22023',message='INVALID_ATTENDANCE_TIMES'; end if;
end $$;


ALTER FUNCTION "app_private"."attendance_validate_times"("p_day" "date", "p_zone" "text", "p_status" "text", "p_in" timestamp with time zone, "p_out" timestamp with time zone, "p_max" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."begin_command"("p_company_id" "uuid", "p_actor_id" "uuid", "p_command" "text", "p_key" "uuid", "p_payload" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ declare receipt app_private.command_receipts;
begin
  if p_key is null then raise exception using errcode='22023',message='IDEMPOTENCY_KEY_REQUIRED'; end if;
  insert into app_private.command_receipts(company_id,actor_membership_id,command_name,command_key,payload)
  values(p_company_id,p_actor_id,p_command,p_key,p_payload) on conflict do nothing;
  select * into receipt from app_private.command_receipts where company_id=p_company_id and actor_membership_id=p_actor_id and command_name=p_command and command_key=p_key for update;
  if receipt.payload <> p_payload then raise exception using errcode='22023',message='IDEMPOTENCY_CONFLICT'; end if;
  return receipt.result;
end $$;


ALTER FUNCTION "app_private"."begin_command"("p_company_id" "uuid", "p_actor_id" "uuid", "p_command" "text", "p_key" "uuid", "p_payload" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."calculate_payroll_employee"("p_period" "uuid", "p_employee" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare r public.payroll_periods;p public.payroll_policies;e public.employees;cal public.work_calendars;agreement public.salary_agreements;c record;ad public.payroll_adjustments;d date;w jsonb;days jsonb:='[]';raw_lines jsonb:='[]';lines jsonb;blockers jsonb:='[]';snapshot jsonb;
 divisor numeric;calendar_days numeric;paid_units numeric;paid_hours numeric;base numeric;amount numeric;gross numeric;deductions numeric;off_day boolean;holiday boolean;curr text;begin
 select * into r from public.payroll_periods where id=p_period;
 if not app_private.is_admin(r.company_id) then raise exception using errcode='42501',message='FORBIDDEN';end if;
 select * into p from public.payroll_policies where id=r.policy_id;select * into e from public.employees where id=p_employee and company_id=r.company_id;
 select * into cal from public.work_calendars where company_id=r.company_id;select currency_code into curr from public.companies where id=r.company_id;
 if e.id is null or cal.company_id is null then raise exception using errcode='22023',message='PAYROLL_SETUP_REQUIRED';end if;
 calendar_days:=r.end_date-r.start_date+1;
 select case when p.monthly_divisor='calendar_days' then calendar_days else count(*) end into divisor
 from generate_series(r.start_date::timestamp,r.end_date::timestamp,interval '1 day') x
 where not extract(dow from x)::int=any(cal.weekly_offs) and not exists(select 1 from public.company_holidays where company_id=r.company_id and holiday_date=x::date);
 if divisor=0 then blockers:=blockers||jsonb_build_array(jsonb_build_object('code','ZERO_PAYROLL_DIVISOR'));divisor:=1;end if;
 for d in select x::date from generate_series(greatest(r.start_date,e.hire_date)::timestamp,least(r.end_date,coalesce(e.end_date,r.end_date))::timestamp,interval '1 day') x loop
  w:=public.get_effective_work_day(r.company_id,e.id,d);
  off_day:=extract(dow from d)::int=any(cal.weekly_offs);holiday:=exists(select 1 from public.company_holidays where company_id=r.company_id and holiday_date=d);
  if (w->>'pending_attendance')::boolean or (w->>'pending_leave')::boolean then blockers:=blockers||jsonb_build_array(jsonb_build_object('code','PENDING_ATTENDANCE_OR_LEAVE','date',d));end if;
  if exists(select 1 from public.attendance_sessions s join public.attendance_records ar on ar.id=s.record_id where s.employee_id=e.id and ar.work_date=d and s.closed_at is null)
   or exists(select 1 from public.attendance_manual_sessions s join public.attendance_records ar on ar.id=s.record_id where s.employee_id=e.id and ar.work_date=d and s.closed_at is null)
   or (w->'attendance'->>'effective_in' is not null and w->'attendance'->>'effective_out' is null) then blockers:=blockers||jsonb_build_array(jsonb_build_object('code','OPEN_ATTENDANCE','date',d));end if;
  if not off_day and not holiday and coalesce(w->'attendance'->>'status','unmarked')='unmarked' and (w->>'paid_leave_units')::numeric+(w->>'unpaid_leave_units')::numeric<1 then blockers:=blockers||jsonb_build_array(jsonb_build_object('code','UNRESOLVED_ATTENDANCE','date',d));end if;
  paid_units:=(w->>'payable_units')::numeric;
  if (holiday and p.paid_holidays) or (off_day and not holiday and p.paid_weekly_offs) then paid_units:=greatest(paid_units,1-(w->>'unpaid_leave_units')::numeric);end if;
  select * into agreement from public.salary_agreements where company_id=r.company_id and employee_id=e.id and d between effective_from and effective_to;
  if agreement.id is null then blockers:=blockers||jsonb_build_array(jsonb_build_object('code','MISSING_SALARY_AGREEMENT','date',d));days:=days||jsonb_build_array(w);continue;end if;
  if agreement.currency<>curr then blockers:=blockers||jsonb_build_array(jsonb_build_object('code','CURRENCY_CHANGED','date',d));end if;
  paid_hours:=coalesce((w->'attendance'->>'worked_minutes')::numeric,0)/60+greatest(0,paid_units-(w->>'work_units')::numeric)*p.daily_hours;
  if agreement.pay_basis='hourly' and (w->>'work_units')::numeric>0 and w->'attendance'->>'worked_minutes' is null then blockers:=blockers||jsonb_build_array(jsonb_build_object('code','MISSING_APPROVED_HOURS','date',d));end if;
  base:=case agreement.pay_basis when 'monthly' then agreement.base_rate*paid_units/divisor when 'daily' then agreement.base_rate*paid_units else agreement.base_rate*paid_hours end;
  raw_lines:=raw_lines||jsonb_build_array(jsonb_build_object('code','BASE','name','Base salary','kind','earning','amount',base));
  for c in select ac.*,sc.name,sc.kind from public.salary_agreement_components ac join public.salary_components sc on sc.id=ac.component_id where agreement_id=agreement.id order by ac.id loop
   amount:=case c.calculation when 'paid_prorated' then c.amount*paid_units/divisor when 'calendar_prorated' then c.amount/calendar_days else base*c.amount/100 end;
   raw_lines:=raw_lines||jsonb_build_array(jsonb_build_object('code',c.component_id,'name',c.name,'kind',c.kind,'amount',amount));
  end loop;
  days:=days||jsonb_build_array(w||jsonb_build_object('payable_units',paid_units::text,'paid_hours',paid_hours::text,'agreement_id',agreement.id,'base_unrounded',base::text,'weekly_off',off_day,'holiday',holiday));
 end loop;
 for ad in select * from public.payroll_adjustments x where period_id=r.id and employee_id=e.id and not exists(select 1 from public.payroll_adjustment_voids where adjustment_id=x.id) order by x.id loop
  raw_lines:=raw_lines||jsonb_build_array(jsonb_build_object('code',ad.id,'name',ad.category||': '||ad.reason,'kind',ad.kind,'amount',ad.quantity*ad.unit_rate));
 end loop;
 select coalesce(jsonb_agg(jsonb_build_object('code',code,'name',name,'kind',kind,'amount',value::text) order by code),'[]'),
 coalesce(sum(value) filter(where kind='earning'),0),coalesce(sum(value) filter(where kind='deduction'),0) into lines,gross,deductions
 from(select x->>'code' code,x->>'name' name,x->>'kind' kind,round(sum((x->>'amount')::numeric),p.currency_scale) value from jsonb_array_elements(raw_lines) x group by x->>'code',x->>'name',x->>'kind') totals;
 if gross-deductions<0 then blockers:=blockers||jsonb_build_array(jsonb_build_object('code','NEGATIVE_NET_PAY'));end if;
 snapshot:=jsonb_build_object('employee',jsonb_build_object('id',e.id,'name',e.full_name,'code',e.employee_code,'hire_date',e.hire_date,'end_date',e.end_date,'status',e.status),'company',(select jsonb_build_object('id',id,'name',name,'currency',currency_code,'timezone',timezone) from public.companies where id=r.company_id),
 'period_start',r.start_date,'period_end',r.end_date,'policy',to_jsonb(p),'calendar',to_jsonb(cal),'divisor',divisor::text,'rounding','Component totals rounded half up; net = rounded earnings minus rounded deductions.',
 'holidays',coalesce((select jsonb_agg(to_jsonb(h) order by holiday_date) from public.company_holidays h where company_id=r.company_id and holiday_date between r.start_date and r.end_date),'[]'),
 'agreements',coalesce((select jsonb_agg(to_jsonb(s) order by s.id) from public.salary_agreements s where company_id=r.company_id and employee_id=e.id and effective_from<=r.end_date and effective_to>=r.start_date),'[]'),
 'components',coalesce((select jsonb_agg(to_jsonb(ac)||jsonb_build_object('name',sc.name,'kind',sc.kind) order by ac.id) from public.salary_agreement_components ac join public.salary_agreements s on s.id=ac.agreement_id join public.salary_components sc on sc.id=ac.component_id where ac.company_id=r.company_id and ac.employee_id=e.id and s.effective_from<=r.end_date and s.effective_to>=r.start_date),'[]'),
 'adjustments',coalesce((select jsonb_agg(to_jsonb(x) order by x.id) from public.payroll_adjustments x where period_id=r.id and employee_id=e.id and not exists(select 1 from public.payroll_adjustment_voids where adjustment_id=x.id)),'[]'),'days',days,'blockers',blockers);
 return jsonb_build_object('gross',gross::text,'deductions',deductions::text,'net',(gross-deductions)::text,'currency',curr,'currency_scale',p.currency_scale,'lines',lines,'blockers',blockers,'snapshot',snapshot,'source_hash',md5(snapshot::text));
end $$;


ALTER FUNCTION "app_private"."calculate_payroll_employee"("p_period" "uuid", "p_employee" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."can_read_employee"("p_company_id" "uuid", "p_employee_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ select exists (
  select 1 from public.employees e join public.company_memberships m on m.company_id=e.company_id
  join public.companies c on c.id=e.company_id
  where e.company_id=p_company_id and e.id=p_employee_id and m.user_id=auth.uid() and m.status='active' and c.is_active
  and (m.role='admin' or e.membership_id=m.id or (m.role='manager' and exists (
    select 1 from public.manager_assignments a where a.company_id=e.company_id and a.employee_id=e.id and a.manager_membership_id=m.id and a.ended_at is null)))
) $$;


ALTER FUNCTION "app_private"."can_read_employee"("p_company_id" "uuid", "p_employee_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."can_read_private"("p_company_id" "uuid", "p_employee_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ select exists (select 1 from public.employees e join public.company_memberships m on m.company_id=e.company_id
  join public.companies c on c.id=e.company_id
  where e.company_id=p_company_id and e.id=p_employee_id and m.user_id=auth.uid() and m.status='active' and c.is_active
  and (m.role='admin' or e.membership_id=m.id)) $$;


ALTER FUNCTION "app_private"."can_read_private"("p_company_id" "uuid", "p_employee_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."company_today"("p_company" "uuid") RETURNS "date"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
 select (statement_timestamp() at time zone timezone)::date from public.companies where id=p_company and (app_private.membership(p_company)).id is not null
$$;


ALTER FUNCTION "app_private"."company_today"("p_company" "uuid") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."employees" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "membership_id" "uuid",
    "branch_id" "uuid",
    "employee_code" "text" NOT NULL,
    "full_name" "text" NOT NULL,
    "job_title" "text",
    "employment_type" "text" DEFAULT 'regular'::"text" NOT NULL,
    "hire_date" "date" NOT NULL,
    "end_date" "date",
    "status" "text" DEFAULT 'active'::"text" NOT NULL,
    "row_version" bigint DEFAULT 1 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "employees_check" CHECK ((("end_date" IS NULL) OR ("end_date" >= "hire_date"))),
    CONSTRAINT "employees_employee_code_check" CHECK (("employee_code" ~ '^[A-Z0-9_-]{1,30}$'::"text")),
    CONSTRAINT "employees_employment_type_check" CHECK (("employment_type" = ANY (ARRAY['regular'::"text", 'contract'::"text", 'temporary'::"text"]))),
    CONSTRAINT "employees_full_name_check" CHECK ((("length"("btrim"("full_name")) >= 2) AND ("length"("btrim"("full_name")) <= 120))),
    CONSTRAINT "employees_job_title_check" CHECK (("length"("job_title") <= 120)),
    CONSTRAINT "employees_status_check" CHECK (("status" = ANY (ARRAY['active'::"text", 'inactive'::"text"])))
);


ALTER TABLE "public"."employees" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."employee_json"("p_employee" "public"."employees") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ declare result jsonb;
begin
  if not app_private.can_read_employee(p_employee.company_id,p_employee.id) then raise exception using errcode='42501',message='FORBIDDEN'; end if;
  select to_jsonb(p_employee) || jsonb_build_object('branch_name',b.name,'manager_membership_id',a.manager_membership_id,'manager_name',m.display_name)
  into result from (select 1) dummy left join public.branches b on b.company_id=p_employee.company_id and b.id=p_employee.branch_id
  left join public.manager_assignments a on a.company_id=p_employee.company_id and a.employee_id=p_employee.id and a.ended_at is null
  left join public.company_memberships m on m.company_id=a.company_id and m.id=a.manager_membership_id;
  return result;
end $$;


ALTER FUNCTION "app_private"."employee_json"("p_employee" "public"."employees") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."finish_command"("p_company_id" "uuid", "p_actor_id" "uuid", "p_command" "text", "p_key" "uuid", "p_result" "jsonb") RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ update app_private.command_receipts set result=p_result where company_id=p_company_id and actor_membership_id=p_actor_id and command_name=p_command and command_key=p_key $$;


ALTER FUNCTION "app_private"."finish_command"("p_company_id" "uuid", "p_actor_id" "uuid", "p_command" "text", "p_key" "uuid", "p_result" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."is_admin"("p_company_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ select coalesce((app_private.membership(p_company_id)).role='admin',false) $$;


ALTER FUNCTION "app_private"."is_admin"("p_company_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."leave_attachment_ready"("p_attachment" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
 select exists(select 1 from public.leave_attachments d join storage.objects o on o.bucket_id='workforce-leave-documents' and o.name=d.object_name
 where d.id=p_attachment and app_private.can_read_employee(d.company_id,d.employee_id) and (o.metadata->>'size')::bigint=d.byte_size and o.metadata->>'mimetype'=d.content_type)
$$;


ALTER FUNCTION "app_private"."leave_attachment_ready"("p_attachment" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."leave_balance"("p_account" "uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE
    SET "search_path" TO ''
    AS $$
 select jsonb_build_object('balance',coalesce(sum(balance_delta),0),'reserved',coalesce(sum(reserved_delta),0),
 'available',coalesce(sum(balance_delta-reserved_delta),0),
 'used',coalesce(-sum(balance_delta) filter(where kind in ('consumption','reversal')),0)) from public.leave_ledger where account_id=p_account
$$;


ALTER FUNCTION "app_private"."leave_balance"("p_account" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."leave_object_access"("p_name" "text", "p_write" boolean) RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
 select exists(select 1 from public.leave_attachments d where d.object_name=p_name and
 case when p_write then (app_private.membership(d.company_id)).id=d.uploaded_by and exists(select 1 from public.employees e where e.id=d.employee_id and e.company_id=d.company_id and e.status='active' and e.membership_id=d.uploaded_by)
 else app_private.can_read_employee(d.company_id,d.employee_id) end)
$$;


ALTER FUNCTION "app_private"."leave_object_access"("p_name" "text", "p_write" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."membership"("p_company_id" "uuid") RETURNS "public"."company_memberships"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ select m from public.company_memberships m join public.companies c on c.id=m.company_id
  where m.company_id=p_company_id and m.user_id=auth.uid() and m.status='active' and c.is_active $$;


ALTER FUNCTION "app_private"."membership"("p_company_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."must_set_password"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ select coalesce((select must_set_password from app_private.user_onboarding where user_id=auth.uid()),false) $$;


ALTER FUNCTION "app_private"."must_set_password"() OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."payroll_items" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "period_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "revision" integer NOT NULL,
    "gross" numeric(20,4) NOT NULL,
    "deductions" numeric(20,4) NOT NULL,
    "net" numeric(20,4) NOT NULL,
    "currency" "text" NOT NULL,
    "currency_scale" integer NOT NULL,
    "snapshot" "jsonb" NOT NULL,
    "lines" "jsonb" NOT NULL,
    "blockers" "jsonb" NOT NULL,
    "source_hash" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."payroll_items" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."payroll_item_json"("i" "public"."payroll_items") RETURNS "jsonb"
    LANGUAGE "sql" STABLE
    SET "search_path" TO ''
    AS $$
 select (to_jsonb(i)-'snapshot')||jsonb_build_object('gross',i.gross::text,'deductions',i.deductions::text,'net',i.net::text,'employee_name',i.snapshot->'employee'->>'name','period_start',i.snapshot->>'period_start','period_end',i.snapshot->>'period_end',
 'paid',coalesce(sum(p.amount),0)::text,'outstanding',(i.net-coalesce(sum(p.amount),0))::text,'payment_status',case when coalesce(sum(p.amount),0)=i.net then 'paid' when coalesce(sum(p.amount),0)>0 then 'partially_paid' else 'unpaid' end) from public.payroll_payments p where p.item_id=i.id
$$;


ALTER FUNCTION "app_private"."payroll_item_json"("i" "public"."payroll_items") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."payroll_item_reader"("p_item" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
 select exists(select 1 from public.payroll_items i join public.payroll_periods p on p.id=i.period_id where i.id=p_item and app_private.salary_reader(i.company_id,i.employee_id) and (app_private.is_admin(i.company_id) or (p.status='finalized' and p.revision=i.revision)))
$$;


ALTER FUNCTION "app_private"."payroll_item_reader"("p_item" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."payslip_object_reader"("p_name" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ select exists(select 1 from public.payroll_payslips where object_name=p_name and app_private.payroll_item_reader(item_id)) $$;


ALTER FUNCTION "app_private"."payslip_object_reader"("p_name" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."prevent_audit_mutation"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$ begin raise exception using errcode='42501',message='AUDIT_IMMUTABLE'; end $$;


ALTER FUNCTION "app_private"."prevent_audit_mutation"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."protect_leave_day"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$ begin
 if tg_op='DELETE' then raise exception using errcode='42501',message='IMMUTABLE_LEAVE_EVIDENCE';end if;
 if (to_jsonb(new)-'state') is distinct from (to_jsonb(old)-'state') then raise exception using errcode='42501',message='IMMUTABLE_LEAVE_EVIDENCE';end if;
 return new;
end $$;


ALTER FUNCTION "app_private"."protect_leave_day"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."protect_leave_request"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$ begin
 if tg_op='DELETE' then raise exception using errcode='42501',message='IMMUTABLE_LEAVE_EVIDENCE';end if;
 if (to_jsonb(new)-array['status','current_step','row_version']) is distinct from (to_jsonb(old)-array['status','current_step','row_version']) then raise exception using errcode='42501',message='IMMUTABLE_LEAVE_EVIDENCE';end if;
 return new;
end $$;


ALTER FUNCTION "app_private"."protect_leave_request"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."protect_manual_session"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "app_private"."protect_manual_session"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."protect_payroll_period"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$ begin
 if tg_op='DELETE' or old.status='finalized' or (to_jsonb(new)-array['status','revision','row_version','reviewed_by','finalized_by','finalized_at']) is distinct from (to_jsonb(old)-array['status','revision','row_version','reviewed_by','finalized_by','finalized_at']) then raise exception using errcode='42501',message='IMMUTABLE_PAYROLL';end if;return new;end $$;


ALTER FUNCTION "app_private"."protect_payroll_period"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."protect_work_day"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare units numeric;begin
 -- The existing locked_at check belongs to commands: setting the lock itself
 -- remains possible. New payroll-period locks close even previously empty days.
 if exists(select 1 from public.workforce_period_locks where company_id=new.company_id and employee_id=new.employee_id and new.work_date between start_date and end_date) then raise exception using errcode='42501',message='PAYROLL_PERIOD_LOCKED';end if;
 select coalesce(sum(d.units),0) into units from public.leave_request_days d where company_id=new.company_id and employee_id=new.employee_id and work_date=new.work_date and state='approved';
 if (new.status='present' and units>0) or (new.status='half_day' and units>0.5) or (units=1 and new.effective_in is not null)
 or (units=0.5 and new.effective_out is not null and extract(epoch from(new.effective_out-new.effective_in))/60>new.expected_minutes/2.0) then raise exception using errcode='22023',message='LEAVE_ATTENDANCE_CONFLICT';end if;
 return new;
end $$;


ALTER FUNCTION "app_private"."protect_work_day"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."require_admin"("p_company_id" "uuid") RETURNS "public"."company_memberships"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ declare actor public.company_memberships;
begin
  -- A company row serializes access/employee mutations and last-admin checks.
  perform 1 from public.companies where id=p_company_id for update;
  actor:=app_private.membership(p_company_id);
  if actor.id is null or actor.role <> 'admin' then
    raise exception using errcode='42501',message='FORBIDDEN';
  end if;
  return actor;
end $$;


ALTER FUNCTION "app_private"."require_admin"("p_company_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."salary_reader"("p_company" "uuid", "p_employee" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
 select app_private.is_admin(p_company) or exists(select 1 from public.employees e join public.company_memberships m on m.id=e.membership_id and m.company_id=e.company_id
 where e.company_id=p_company and e.id=p_employee and m.id=(app_private.membership(p_company)).id and m.role='employee')
$$;


ALTER FUNCTION "app_private"."salary_reader"("p_company" "uuid", "p_employee" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "app_private"."validate_timezone"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$ begin
  if not exists(select 1 from pg_catalog.pg_timezone_names where name=new.timezone) then
    raise exception using errcode='22023',message='INVALID_TIMEZONE';
  end if;
  return new;
end $$;


ALTER FUNCTION "app_private"."validate_timezone"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."accept_my_invitations"() RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ declare verified_email text; current_user_id uuid; invite public.employee_invitations;
  employee public.employees; existing_member public.company_memberships; new_member public.company_memberships; accepted_count int:=0;
begin
  current_user_id:=auth.uid();
  if current_user_id is null then raise exception using errcode='42501',message='UNAUTHENTICATED'; end if;
  select lower(email) into verified_email from auth.users where id=current_user_id and email_confirmed_at is not null;
  if verified_email is null then raise exception using errcode='42501',message='EMAIL_NOT_VERIFIED'; end if;
  -- Company locks match all administrative mutations, eliminating activation vs.
  -- deactivation races. Stable company ordering avoids lock-order deadlocks.
  for invite in select i.* from public.employee_invitations i where i.email=verified_email and i.status in ('pending','sent') and i.expires_at>now() order by i.company_id,i.id loop
    perform 1 from public.companies where id=invite.company_id and is_active for update;
    if not found then continue; end if;
    select * into invite from public.employee_invitations where id=invite.id for update;
    if invite.status not in ('pending','sent') or invite.expires_at<=now() then continue; end if;
    -- A disabled former Admin must not leave outstanding privileged invitations.
    if not exists(select 1 from public.company_memberships where company_id=invite.company_id and id=invite.invited_by and role='admin' and status='active') then
      update public.employee_invitations set status='revoked' where id=invite.id; continue; end if;
    select * into existing_member from public.company_memberships where company_id=invite.company_id and user_id=current_user_id;
    if existing_member.id is not null then
      -- Never reactivate or change an existing membership through onboarding.
      update public.employee_invitations set status='revoked' where id=invite.id; continue;
    end if;
    if invite.employee_id is not null then
      select * into employee from public.employees where company_id=invite.company_id and id=invite.employee_id for update;
      if employee.id is null or employee.status<>'active' or employee.membership_id is not null then
        update public.employee_invitations set status='revoked' where id=invite.id; continue;
      end if;
    else employee:=null;
    end if;
    insert into public.company_memberships(company_id,user_id,display_name,role,status)
      values(invite.company_id,current_user_id,coalesce(employee.full_name,split_part(verified_email,'@',1)),invite.role,'active') returning * into new_member;
    if exists(select 1 from auth.users where id=current_user_id and coalesce(encrypted_password,'')='') then
      insert into app_private.user_onboarding(user_id,must_set_password) values(current_user_id,true)
        on conflict(user_id) do update set must_set_password=true,completed_at=null;
    end if;
    if employee.id is not null then
      update public.employees set membership_id=new_member.id,row_version=row_version+1,updated_at=now() where id=employee.id;
    end if;
    update public.employee_invitations set status='accepted',accepted_membership_id=new_member.id,accepted_at=now() where id=invite.id;
    insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details)
      values(invite.company_id,new_member.id,'invitation.accepted',invite.id,jsonb_build_object('employee_id',invite.employee_id,'invited_by',invite.invited_by));
    accepted_count:=accepted_count+1;
  end loop;
  return jsonb_build_object('accepted',accepted_count);
end $$;


ALTER FUNCTION "public"."accept_my_invitations"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."accrue_leave_account"("p_account_id" "uuid", "p_as_of" "date", "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;c public.leave_accounts;p public.leave_policy_versions;e public.employees;cached jsonb;result jsonb;stamp date;amount numeric;balance numeric;source text;i integer;begin
 select * into c from public.leave_accounts where id=p_account_id;a:=app_private.require_admin(c.company_id);
 cached:=app_private.begin_command(c.company_id,a.id,'leave.accrue',p_key,jsonb_build_array(p_account_id,p_as_of));if cached is not null then return cached;end if;
 select * into p from public.leave_policy_versions where id=c.policy_id;select * into e from public.employees where id=c.employee_id;
 if p_as_of is null or p_as_of>app_private.company_today(c.company_id) or p_as_of<c.cycle_start then raise exception using errcode='22023',message='INVALID_ACCRUAL_DATE';end if;
 for i in 1..(case when p.accrual_frequency='monthly' then 12 when p.accrual_frequency='annual' then 1 else 0 end) loop
  stamp:=case when p.accrual_frequency='annual' then c.cycle_start else (c.cycle_start+make_interval(months=>i)-interval '1 day')::date end;
  source:='accrual:'||stamp;
  if stamp<=least(p_as_of,c.cycle_end) and e.hire_date+p.minimum_service_days<=(case when p.accrual_frequency='annual' then stamp else (c.cycle_start+make_interval(months=>i-1))::date end) and (e.end_date is null or e.end_date>=stamp)
   and not exists(select 1 from public.leave_ledger where account_id=c.id and source_key=source) then
   amount:=case when p.accrual_frequency='annual' then p.annual_entitlement else round(p.annual_entitlement*i/12,2)-round(p.annual_entitlement*(i-1)/12,2) end;
   balance:=(app_private.leave_balance(c.id)->>'balance')::numeric;amount:=greatest(0,least(amount,p.maximum_balance-balance));
   insert into public.leave_ledger(company_id,employee_id,account_id,kind,balance_delta,reserved_delta,effective_date,source_key,reason,actor_id)
   values(c.company_id,c.employee_id,c.id,'accrual',amount,0,stamp,source,'Configured completed-period accrual',a.id);
  end if;
 end loop;
 if p.expiry_days is not null and p_as_of>c.cycle_end+p.expiry_days and not exists(select 1 from public.leave_ledger where account_id=c.id and source_key='expiration') then
  result:=app_private.leave_balance(c.id);
  if (result->>'reserved')::numeric<>0 then raise exception using errcode='22023',message='RESOLVE_LEAVE_BEFORE_EXPIRY';end if;
  insert into public.leave_ledger(company_id,employee_id,account_id,kind,balance_delta,reserved_delta,effective_date,source_key,reason,actor_id)
  values(c.company_id,c.employee_id,c.id,'expiration',-greatest(0,(result->>'balance')::numeric),0,c.cycle_end+p.expiry_days+1,'expiration','Configured leave expiration',a.id);
 end if;
 result:=app_private.leave_balance(c.id);
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(c.company_id,a.id,'leave.accrued',c.id,jsonb_build_object('as_of',p_as_of,'balance',result));
 perform app_private.finish_command(c.company_id,a.id,'leave.accrue',p_key,result);return result;
end $$;


ALTER FUNCTION "public"."accrue_leave_account"("p_account_id" "uuid", "p_as_of" "date", "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."add_payroll_adjustment"("p_period_id" "uuid", "p_employee_id" "uuid", "p_values" "jsonb", "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;p public.payroll_periods;v public.payroll_adjustments;cached jsonb;begin
 select * into p from public.payroll_periods where id=p_period_id;a:=app_private.require_admin(p.company_id);select * into p from public.payroll_periods where id=p_period_id;
 cached:=app_private.begin_command(p.company_id,a.id,'payroll.adjustment',p_key,jsonb_build_array(p_period_id,p_employee_id,p_values));if cached is not null then return cached;end if;
 if p.status='finalized' then raise exception using errcode='42501',message='IMMUTABLE_PAYROLL';end if;
 if (p_values->>'quantity')::numeric<>round((p_values->>'quantity')::numeric,4) or (p_values->>'unit_rate')::numeric<>round((p_values->>'unit_rate')::numeric,4) then raise exception using errcode='22023',message='FINANCIAL_PRECISION';end if;
 if p_values->>'source_item_id' is not null and not exists(select 1 from public.payroll_items i join public.payroll_periods old on old.id=i.period_id where i.id=(p_values->>'source_item_id')::uuid and i.company_id=p.company_id and i.employee_id=p_employee_id and old.status='finalized' and old.revision=i.revision and old.end_date<p.start_date) then raise exception using errcode='42501',message='INVALID_ADJUSTMENT_SOURCE';end if;
 insert into public.payroll_adjustments(company_id,period_id,employee_id,kind,category,quantity,unit_rate,reason,source_item_id,created_by)
 values(p.company_id,p.id,p_employee_id,p_values->>'kind',p_values->>'category',(p_values->>'quantity')::numeric,(p_values->>'unit_rate')::numeric,p_values->>'reason',(p_values->>'source_item_id')::uuid,a.id) returning * into v;
 update public.payroll_periods set status='draft',row_version=row_version+1,reviewed_by=null where id=p.id;
 cached:=to_jsonb(v);insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p.company_id,a.id,'payroll.adjustment_added',v.id,cached);perform app_private.finish_command(p.company_id,a.id,'payroll.adjustment',p_key,cached);return cached;
end $$;


ALTER FUNCTION "public"."add_payroll_adjustment"("p_period_id" "uuid", "p_employee_id" "uuid", "p_values" "jsonb", "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."adjust_leave_balance"("p_account_id" "uuid", "p_amount" numeric, "p_kind" "text", "p_reason" "text", "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;c public.leave_accounts;p public.leave_policy_versions;cached jsonb;result jsonb;b jsonb;begin
 select * into c from public.leave_accounts where id=p_account_id;a:=app_private.require_admin(c.company_id);
 cached:=app_private.begin_command(c.company_id,a.id,'leave.adjust',p_key,jsonb_build_array(p_account_id,p_amount,p_kind,p_reason));if cached is not null then return cached;end if;
 select * into p from public.leave_policy_versions where id=c.policy_id;b:=app_private.leave_balance(c.id);
 if p_kind is null or p_kind not in ('opening','adjustment','comp_off') or p_amount is null or p_amount=0 or p_amount not between -9999 and 9999 or round(p_amount,2)<>p_amount or p_reason is null or length(btrim(p_reason)) not between 5 and 1000 then raise exception using errcode='22023',message='INVALID_LEAVE_ADJUSTMENT';end if;
 if p_kind='opening' and exists(select 1 from public.leave_ledger where account_id=c.id and kind='opening') then raise exception using errcode='22023',message='OPENING_BALANCE_EXISTS';end if;
 if p_kind in ('opening','comp_off') and p_amount<0 then raise exception using errcode='22023',message='INVALID_LEAVE_ADJUSTMENT';end if;
 if (not p.allow_negative and p.balance_required and (b->>'available')::numeric+p_amount<0) or (b->>'balance')::numeric+p_amount>p.maximum_balance then raise exception using errcode='22023',message='LEAVE_BALANCE_LIMIT';end if;
 insert into public.leave_ledger(company_id,employee_id,account_id,kind,balance_delta,reserved_delta,effective_date,source_key,reason,actor_id)
 values(c.company_id,c.employee_id,c.id,p_kind,p_amount,0,app_private.company_today(c.company_id),p_kind||':'||p_key,p_reason,a.id);
 result:=app_private.leave_balance(c.id);
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(c.company_id,a.id,'leave.balance_adjusted',c.id,jsonb_build_object('kind',p_kind,'amount',p_amount,'reason',p_reason,'balance',result));
 perform app_private.finish_command(c.company_id,a.id,'leave.adjust',p_key,result);return result;
end $$;


ALTER FUNCTION "public"."adjust_leave_balance"("p_account_id" "uuid", "p_amount" numeric, "p_kind" "text", "p_reason" "text", "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."calculate_payroll_period"("p_period_id" "uuid", "p_expected_version" bigint, "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;p public.payroll_periods;e record;c jsonb;cached jsonb;begin
 select * into p from public.payroll_periods where id=p_period_id;a:=app_private.require_admin(p.company_id);select * into p from public.payroll_periods where id=p_period_id;
 cached:=app_private.begin_command(p.company_id,a.id,'payroll.calculate',p_key,jsonb_build_array(p_period_id,p_expected_version));if cached is not null then return cached;end if;
 if p.status='finalized' then raise exception using errcode='42501',message='IMMUTABLE_PAYROLL';end if;
 if p.row_version is distinct from p_expected_version then raise exception using errcode='40001',message='STALE_VERSION';end if;
 for e in select employee_id from public.payroll_period_employees where period_id=p.id order by employee_id loop
 c:=app_private.calculate_payroll_employee(p.id,e.employee_id);
 insert into public.payroll_items(company_id,period_id,employee_id,revision,gross,deductions,net,currency,currency_scale,snapshot,lines,blockers,source_hash)
 values(p.company_id,p.id,e.employee_id,p.revision+1,(c->>'gross')::numeric,(c->>'deductions')::numeric,(c->>'net')::numeric,c->>'currency',(c->>'currency_scale')::integer,c->'snapshot',c->'lines',c->'blockers',c->>'source_hash');
 end loop;
 update public.payroll_periods set status='calculated',revision=revision+1,row_version=row_version+1,reviewed_by=null where id=p.id returning * into p;
 cached:=to_jsonb(p);insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p.company_id,a.id,'payroll.calculated',p.id,cached);perform app_private.finish_command(p.company_id,a.id,'payroll.calculate',p_key,cached);return cached;
end $$;


ALTER FUNCTION "public"."calculate_payroll_period"("p_period_id" "uuid", "p_expected_version" bigint, "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."cancel_attendance_request"("p_request_id" "uuid", "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."cancel_attendance_request"("p_request_id" "uuid", "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."cancel_leave_request"("p_request_id" "uuid", "p_reason" "text", "p_expected_version" bigint, "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;r public.leave_requests;cached jsonb;result jsonb;was_approved boolean;begin
 select * into r from public.leave_requests where id=p_request_id;a:=app_private.attendance_actor(r.company_id);
 select * into r from public.leave_requests where id=p_request_id for update;
 if r.submitted_by<>a.id and (a.role<>'admin' or not (r.policy_snapshot->>'admin_override_allowed')::boolean) then raise exception using errcode='42501',message='LEAVE_CANCEL_FORBIDDEN';end if;
 cached:=app_private.begin_command(r.company_id,a.id,'leave.cancel',p_key,jsonb_build_array(p_request_id,p_reason,p_expected_version));if cached is not null then return cached;end if;
 if p_reason is null or length(btrim(p_reason)) not between 5 and 1000 then raise exception using errcode='22023',message='LEAVE_REASON_REQUIRED';end if;
 if r.status not in ('pending','approved') or r.row_version is distinct from p_expected_version then raise exception using errcode='40001',message='LEAVE_REQUEST_CHANGED';end if;
 if r.status='approved' and r.start_date<=app_private.company_today(r.company_id) and (a.role<>'admin' or not (r.policy_snapshot->>'admin_override_allowed')::boolean) then raise exception using errcode='42501',message='STARTED_LEAVE_NEEDS_AUTHORIZED_ADMIN';end if;
 perform app_private.assert_work_unlocked(r.company_id,r.employee_id,r.start_date,r.end_date);was_approved:=r.status='approved';
 update public.leave_requests set status='cancelled',row_version=row_version+1 where id=r.id returning * into r;
 update public.leave_request_days set state='released' where request_id=r.id;
 insert into public.leave_ledger(company_id,employee_id,account_id,request_id,kind,balance_delta,reserved_delta,effective_date,source_key,reason,actor_id)
 values(r.company_id,r.employee_id,r.account_id,r.id,case when was_approved then 'reversal' else 'release' end,case when was_approved then r.units else 0 end,case when was_approved then 0 else -r.units end,app_private.company_today(r.company_id),'cancel:'||r.id,p_reason,a.id);
 insert into public.leave_decisions(company_id,employee_id,request_id,step,decision,actor_id,reason) values(r.company_id,r.employee_id,r.id,r.current_step,'cancelled',a.id,p_reason);
 result:=to_jsonb(r);
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(r.company_id,a.id,'leave.cancelled',r.id,jsonb_build_object('request',result,'reason',p_reason));
 perform app_private.finish_command(r.company_id,a.id,'leave.cancel',p_key,result);return result;
end $$;


ALTER FUNCTION "public"."cancel_leave_request"("p_request_id" "uuid", "p_reason" "text", "p_expected_version" bigint, "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."cancel_manual_check_in"("p_company_id" "uuid", "p_reason" "text", "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."cancel_manual_check_in"("p_company_id" "uuid", "p_reason" "text", "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."carry_leave_balance"("p_from_account" "uuid", "p_to_account" "uuid", "p_reason" "text", "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;c public.leave_accounts;n public.leave_accounts;p public.leave_policy_versions;np public.leave_policy_versions;amount numeric;cached jsonb;result jsonb;begin
 select * into c from public.leave_accounts where id=p_from_account;a:=app_private.require_admin(c.company_id);
 cached:=app_private.begin_command(c.company_id,a.id,'leave.carry',p_key,jsonb_build_array(p_from_account,p_to_account,p_reason));if cached is not null then return cached;end if;
 select * into n from public.leave_accounts where id=p_to_account and company_id=c.company_id and employee_id=c.employee_id and type_id=c.type_id;
 select * into p from public.leave_policy_versions where id=c.policy_id;select * into np from public.leave_policy_versions where id=n.policy_id;
 if n.id is null or n.cycle_start<>c.cycle_end+1 or app_private.company_today(c.company_id)<n.cycle_start or p_reason is null or length(btrim(p_reason)) not between 5 and 1000 then raise exception using errcode='22023',message='INVALID_CARRY_FORWARD';end if;
 if p.expiry_days is not null and app_private.company_today(c.company_id)>c.cycle_end+p.expiry_days then raise exception using errcode='22023',message='LEAVE_BALANCE_EXPIRED';end if;
 if exists(select 1 from public.leave_ledger where account_id=c.id and kind='carry_out') or (app_private.leave_balance(c.id)->>'reserved')::numeric<>0 then raise exception using errcode='22023',message='CARRY_FORWARD_UNAVAILABLE';end if;
 amount:=greatest(0,least((app_private.leave_balance(c.id)->>'available')::numeric,p.carry_forward_limit,np.maximum_balance-(app_private.leave_balance(n.id)->>'balance')::numeric));
 insert into public.leave_ledger(company_id,employee_id,account_id,kind,balance_delta,reserved_delta,effective_date,source_key,reason,actor_id)
 values(c.company_id,c.employee_id,c.id,'carry_out',-amount,0,n.cycle_start,'carry_to:'||n.id,p_reason,a.id),(c.company_id,c.employee_id,n.id,'carry_in',amount,0,n.cycle_start,'carry_from:'||c.id,p_reason,a.id);
 result:=jsonb_build_object('amount',amount,'from',app_private.leave_balance(c.id),'to',app_private.leave_balance(n.id));
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(c.company_id,a.id,'leave.carried',c.id,result||jsonb_build_object('reason',p_reason));
 perform app_private.finish_command(c.company_id,a.id,'leave.carry',p_key,result);return result;
end $$;


ALTER FUNCTION "public"."carry_leave_balance"("p_from_account" "uuid", "p_to_account" "uuid", "p_reason" "text", "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."claim_invitation_delivery"("p_invitation_id" "uuid") RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ begin
  update public.employee_invitations set delivery_lease_until=now()+interval '5 minutes',delivery_attempts=delivery_attempts+1
    where id=p_invitation_id and status in ('pending','sent') and expires_at>now() and delivery_status in ('pending','failed')
    and (delivery_lease_until is null or delivery_lease_until<=now()) and delivery_attempts<10;
  return found;
end $$;


ALTER FUNCTION "public"."claim_invitation_delivery"("p_invitation_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."complete_invited_password_setup"() RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ declare current_user_id uuid:=auth.uid(); member public.company_memberships;
begin
  if current_user_id is null or not exists(select 1 from auth.users where id=current_user_id and email_confirmed_at is not null and coalesce(encrypted_password,'')<>'') then
    raise exception using errcode='42501',message='PASSWORD_SETUP_REQUIRED'; end if;
  update app_private.user_onboarding set must_set_password=false,completed_at=now() where user_id=current_user_id and must_set_password;
  if found then
    for member in select * from public.company_memberships where user_id=current_user_id and status='active' loop
      insert into public.audit_events(company_id,actor_membership_id,action,subject_id) values(member.company_id,member.id,'auth.password_setup_completed',member.id);
    end loop;
  end if;
end $$;


ALTER FUNCTION "public"."complete_invited_password_setup"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."create_leave_account"("p_company_id" "uuid", "p_employee_id" "uuid", "p_policy_id" "uuid", "p_cycle_start" "date", "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;p public.leave_policy_versions;cached jsonb;result jsonb;last_day date;begin
 a:=app_private.require_admin(p_company_id);cached:=app_private.begin_command(p_company_id,a.id,'leave.account',p_key,jsonb_build_array(p_employee_id,p_policy_id,p_cycle_start));if cached is not null then return cached;end if;
 select * into p from public.leave_policy_versions where company_id=p_company_id and id=p_policy_id;
 last_day:=(p_cycle_start+interval '1 year'-interval '1 day')::date;
 if p.id is null or p_cycle_start is null or p_cycle_start<p.effective_from or last_day>p.effective_to
 or not exists(select 1 from public.employees where company_id=p_company_id and id=p_employee_id and status='active') then raise exception using errcode='22023',message='INVALID_LEAVE_ASSIGNMENT';end if;
 if exists(select 1 from public.leave_accounts where company_id=p_company_id and employee_id=p_employee_id and type_id=p.type_id and daterange(cycle_start,cycle_end,'[]')&&daterange(p_cycle_start,last_day,'[]')) then raise exception using errcode='22023',message='LEAVE_ACCOUNT_OVERLAP';end if;
 insert into public.leave_accounts(company_id,employee_id,policy_id,type_id,cycle_start,cycle_end,created_by)
 values(p_company_id,p_employee_id,p.id,p.type_id,p_cycle_start,last_day,a.id) returning to_jsonb(leave_accounts.*) into result;
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p_company_id,a.id,'leave.account_created',(result->>'id')::uuid,result);
 perform app_private.finish_command(p_company_id,a.id,'leave.account',p_key,result);return result;
end $$;


ALTER FUNCTION "public"."create_leave_account"("p_company_id" "uuid", "p_employee_id" "uuid", "p_policy_id" "uuid", "p_cycle_start" "date", "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."create_leave_policy"("p_company_id" "uuid", "p_values" "jsonb", "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;t public.leave_types;p public.leave_policy_versions;cached jsonb;result jsonb;begin
 a:=app_private.require_admin(p_company_id);cached:=app_private.begin_command(p_company_id,a.id,'leave.policy',p_key,p_values);if cached is not null then return cached;end if;
 if p_values is null or jsonb_typeof(p_values)<>'object' or not p_values ?& array['code','name','effective_from','effective_to','paid','balance_required','allow_negative','annual_entitlement','accrual_frequency','carry_forward_limit','maximum_balance','minimum_service_days','minimum_notice_days','document_required','half_day_allowed','approval_route','admin_override_allowed','count_weekly_offs','count_holidays'] then
 raise exception using errcode='22023',message='INCOMPLETE_LEAVE_POLICY';end if;
 insert into public.leave_types(company_id,code,name) values(p_company_id,p_values->>'code',p_values->>'name') on conflict(company_id,code) do nothing;
 select * into t from public.leave_types where company_id=p_company_id and code=p_values->>'code';
 if t.name<>p_values->>'name' then raise exception using errcode='22023',message='LEAVE_TYPE_NAME_CONFLICT';end if;
 if exists(select 1 from public.leave_policy_versions where type_id=t.id and daterange(effective_from,effective_to,'[]')&&daterange((p_values->>'effective_from')::date,(p_values->>'effective_to')::date,'[]')) then raise exception using errcode='22023',message='LEAVE_POLICY_OVERLAP';end if;
 insert into public.leave_policy_versions(company_id,type_id,version,effective_from,effective_to,paid,balance_required,allow_negative,annual_entitlement,accrual_frequency,carry_forward_limit,maximum_balance,expiry_days,minimum_service_days,minimum_notice_days,document_required,half_day_allowed,approval_route,admin_override_allowed,count_weekly_offs,count_holidays,created_by)
 values(p_company_id,t.id,coalesce((select max(version)+1 from public.leave_policy_versions where type_id=t.id),1),(p_values->>'effective_from')::date,(p_values->>'effective_to')::date,
 (p_values->>'paid')::boolean,(p_values->>'balance_required')::boolean,(p_values->>'allow_negative')::boolean,(p_values->>'annual_entitlement')::numeric,p_values->>'accrual_frequency',(p_values->>'carry_forward_limit')::numeric,(p_values->>'maximum_balance')::numeric,(p_values->>'expiry_days')::integer,(p_values->>'minimum_service_days')::integer,(p_values->>'minimum_notice_days')::integer,(p_values->>'document_required')::boolean,(p_values->>'half_day_allowed')::boolean,p_values->>'approval_route',(p_values->>'admin_override_allowed')::boolean,(p_values->>'count_weekly_offs')::boolean,(p_values->>'count_holidays')::boolean,a.id) returning * into p;
 result:=to_jsonb(p)||jsonb_build_object('name',t.name,'code',t.code);
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p_company_id,a.id,'leave.policy_created',p.id,result);
 perform app_private.finish_command(p_company_id,a.id,'leave.policy',p_key,result);return result;
end $$;


ALTER FUNCTION "public"."create_leave_policy"("p_company_id" "uuid", "p_values" "jsonb", "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."create_payroll_period"("p_company_id" "uuid", "p_start" "date", "p_policy_id" "uuid", "p_employee_ids" "uuid"[], "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;p public.payroll_policies;r public.payroll_periods;cached jsonb;e uuid;finish date;begin
 a:=app_private.require_admin(p_company_id);cached:=app_private.begin_command(p_company_id,a.id,'payroll.period',p_key,jsonb_build_array(p_start,p_policy_id,p_employee_ids));if cached is not null then return cached;end if;
 finish:=(p_start+interval '1 month - 1 day')::date;
 select * into p from public.payroll_policies where company_id=p_company_id and id=p_policy_id and effective_from<=p_start and effective_to>=finish;
 if p_start is null or p_start<>date_trunc('month',p_start)::date or p.id is null or p_employee_ids is null or cardinality(p_employee_ids) not between 1 and 500 or not exists(select 1 from public.work_calendars where company_id=p_company_id) then raise exception using errcode='22023',message='PAYROLL_SETUP_REQUIRED';end if;
 insert into public.payroll_periods(company_id,start_date,end_date,policy_id,created_by) values(p_company_id,p_start,finish,p_policy_id,a.id) returning * into r;
 foreach e in array p_employee_ids loop
 if not exists(select 1 from public.employees where id=e and company_id=p_company_id and hire_date<=finish and (end_date is null or end_date>=p_start)) then raise exception using errcode='42501',message='EMPLOYEE_NOT_FOUND';end if;
 insert into public.payroll_period_employees(company_id,period_id,employee_id) values(p_company_id,r.id,e);
 end loop;
 cached:=to_jsonb(r);insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p_company_id,a.id,'payroll.draft_created',r.id,cached);perform app_private.finish_command(p_company_id,a.id,'payroll.period',p_key,cached);return cached;
end $$;


ALTER FUNCTION "public"."create_payroll_period"("p_company_id" "uuid", "p_start" "date", "p_policy_id" "uuid", "p_employee_ids" "uuid"[], "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."create_payroll_policy"("p_company_id" "uuid", "p_values" "jsonb", "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;p public.payroll_policies;cached jsonb;begin
 a:=app_private.require_admin(p_company_id);cached:=app_private.begin_command(p_company_id,a.id,'payroll.policy',p_key,p_values);if cached is not null then return cached;end if;
 if p_values is null or not p_values ?& array['effective_from','effective_to','monthly_divisor','paid_weekly_offs','paid_holidays','daily_hours','currency_scale','rounding','finalization_enabled','statutory_reviewed','separate_reviewer','rules_note'] then raise exception using errcode='22023',message='PAYROLL_POLICY_REQUIRED';end if;
 if exists(select 1 from public.payroll_policies where company_id=p_company_id and effective_from<=(p_values->>'effective_to')::date and effective_to>=(p_values->>'effective_from')::date) then raise exception using errcode='22023',message='PAYROLL_POLICY_OVERLAP';end if;
 insert into public.payroll_policies(company_id,version,effective_from,effective_to,monthly_divisor,paid_weekly_offs,paid_holidays,daily_hours,currency_scale,rounding,finalization_enabled,statutory_reviewed,separate_reviewer,rules_note,created_by)
 values(p_company_id,(select coalesce(max(version),0)+1 from public.payroll_policies where company_id=p_company_id),(p_values->>'effective_from')::date,(p_values->>'effective_to')::date,p_values->>'monthly_divisor',(p_values->>'paid_weekly_offs')::boolean,(p_values->>'paid_holidays')::boolean,(p_values->>'daily_hours')::numeric,(p_values->>'currency_scale')::int,p_values->>'rounding',(p_values->>'finalization_enabled')::boolean,(p_values->>'statutory_reviewed')::boolean,(p_values->>'separate_reviewer')::boolean,p_values->>'rules_note',a.id) returning * into p;
 cached:=to_jsonb(p);insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p_company_id,a.id,'payroll.policy_created',p.id,cached);perform app_private.finish_command(p_company_id,a.id,'payroll.policy',p_key,cached);return cached;
end $$;


ALTER FUNCTION "public"."create_payroll_policy"("p_company_id" "uuid", "p_values" "jsonb", "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."create_salary_agreement"("p_company_id" "uuid", "p_employee_id" "uuid", "p_values" "jsonb", "p_components" "jsonb", "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;s public.salary_agreements;c jsonb;cached jsonb;currency text;begin
 a:=app_private.require_admin(p_company_id);cached:=app_private.begin_command(p_company_id,a.id,'salary.agreement',p_key,jsonb_build_array(p_employee_id,p_values,p_components));if cached is not null then return cached;end if;
 if not exists(select 1 from public.employees where company_id=p_company_id and id=p_employee_id) then raise exception using errcode='42501',message='EMPLOYEE_NOT_FOUND';end if;
 if p_values is null or not p_values ?& array['effective_from','effective_to','pay_basis','base_rate','reason'] or p_components is null or jsonb_typeof(p_components)<>'array' or jsonb_array_length(p_components)>40 then raise exception using errcode='22023',message='INVALID_SALARY_AGREEMENT';end if;
 if (p_values->>'base_rate')::numeric<>round((p_values->>'base_rate')::numeric,4) then raise exception using errcode='22023',message='FINANCIAL_PRECISION';end if;
 if exists(select 1 from public.salary_agreements where company_id=p_company_id and employee_id=p_employee_id and effective_from<=(p_values->>'effective_to')::date and effective_to>=(p_values->>'effective_from')::date) then raise exception using errcode='22023',message='SALARY_AGREEMENT_OVERLAP';end if;
 perform app_private.assert_work_unlocked(p_company_id,p_employee_id,(p_values->>'effective_from')::date,(p_values->>'effective_to')::date);
 select currency_code into currency from public.companies where id=p_company_id;
 insert into public.salary_agreements(company_id,employee_id,effective_from,effective_to,pay_basis,base_rate,currency,reason,created_by)
 values(p_company_id,p_employee_id,(p_values->>'effective_from')::date,(p_values->>'effective_to')::date,p_values->>'pay_basis',(p_values->>'base_rate')::numeric,currency,p_values->>'reason',a.id) returning * into s;
 for c in select value from jsonb_array_elements(p_components) loop
 if not exists(select 1 from public.salary_components where company_id=p_company_id and id=(c->>'component_id')::uuid) then raise exception using errcode='42501',message='FORBIDDEN';end if;
 if (c->>'amount')::numeric<>round((c->>'amount')::numeric,4) then raise exception using errcode='22023',message='FINANCIAL_PRECISION';end if;
 insert into public.salary_agreement_components(company_id,employee_id,agreement_id,component_id,calculation,amount) values(p_company_id,p_employee_id,s.id,(c->>'component_id')::uuid,c->>'calculation',(c->>'amount')::numeric);
 end loop;
 cached:=to_jsonb(s)||jsonb_build_object('base_rate',s.base_rate::text,'components',p_components);
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p_company_id,a.id,'salary.agreement_created',s.id,cached);perform app_private.finish_command(p_company_id,a.id,'salary.agreement',p_key,cached);return cached;
end $$;


ALTER FUNCTION "public"."create_salary_agreement"("p_company_id" "uuid", "p_employee_id" "uuid", "p_values" "jsonb", "p_components" "jsonb", "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."create_salary_component"("p_company_id" "uuid", "p_code" "text", "p_name" "text", "p_kind" "text", "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;v public.salary_components;cached jsonb;begin
 a:=app_private.require_admin(p_company_id);cached:=app_private.begin_command(p_company_id,a.id,'salary.component',p_key,jsonb_build_array(p_code,p_name,p_kind));if cached is not null then return cached;end if;
 insert into public.salary_components(company_id,code,name,kind,created_by) values(p_company_id,p_code,btrim(p_name),p_kind,a.id) returning * into v;cached:=to_jsonb(v);
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p_company_id,a.id,'salary.component_created',v.id,cached);perform app_private.finish_command(p_company_id,a.id,'salary.component',p_key,cached);return cached;
end $$;


ALTER FUNCTION "public"."create_salary_component"("p_company_id" "uuid", "p_code" "text", "p_name" "text", "p_kind" "text", "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."deactivate_employee"("p_employee_id" "uuid", "p_expected_version" bigint, "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ declare employee public.employees; actor public.company_memberships; member public.company_memberships; saved jsonb; result jsonb;
begin
  select * into employee from public.employees where id=p_employee_id;
  if employee.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
  actor:=app_private.require_admin(employee.company_id);
  saved:=app_private.begin_command(employee.company_id,actor.id,'deactivate_employee',p_idempotency_key,jsonb_build_object('id',p_employee_id,'version',p_expected_version));
  if saved is not null then return saved; end if;
  select * into employee from public.employees where id=p_employee_id for update;
  if employee.row_version is distinct from p_expected_version then raise exception using errcode='40001',message='STALE_VERSION'; end if;
  if employee.membership_id=actor.id then raise exception using errcode='42501',message='CANNOT_DISABLE_SELF'; end if;
  select * into member from public.company_memberships where company_id=employee.company_id and id=employee.membership_id;
  if member.role='admin' and member.status='active' and (select count(*) from public.company_memberships where company_id=employee.company_id and role='admin' and status='active')<=1 then raise exception using errcode='42501',message='LAST_ADMIN_REQUIRED'; end if;
  update public.employees set status='inactive',end_date=greatest(hire_date,(now() at time zone (select timezone from public.companies where id=employee.company_id))::date),row_version=row_version+1,updated_at=now() where id=employee.id returning * into employee;
  update public.company_memberships set status='disabled',row_version=row_version+1,updated_at=now() where company_id=employee.company_id and id=employee.membership_id;
  update public.manager_assignments set ended_at=now() where company_id=employee.company_id and ended_at is null and (employee_id=employee.id or manager_membership_id=employee.membership_id);
  update public.employee_invitations set status='revoked' where company_id=employee.company_id and employee_id=employee.id and status in ('pending','sent');
  insert into public.audit_events(company_id,actor_membership_id,action,subject_id) values(employee.company_id,actor.id,'employee.deactivated',employee.id);
  result:=app_private.employee_json(employee);
  perform app_private.finish_command(employee.company_id,actor.id,'deactivate_employee',p_idempotency_key,result);
  return result;
end $$;


ALTER FUNCTION "public"."deactivate_employee"("p_employee_id" "uuid", "p_expected_version" bigint, "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."decide_attendance_request"("p_request_id" "uuid", "p_approve" boolean, "p_reason" "text", "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."decide_attendance_request"("p_request_id" "uuid", "p_approve" boolean, "p_reason" "text", "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."decide_leave_request"("p_request_id" "uuid", "p_approve" boolean, "p_reason" "text", "p_expected_version" bigint, "p_override" boolean, "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;r public.leave_requests;cached jsonb;result jsonb;route text;needs_manager boolean;terminal boolean;d record;begin
 select * into r from public.leave_requests where id=p_request_id;a:=app_private.attendance_actor(r.company_id);
 select * into r from public.leave_requests where id=p_request_id for update;
 if a.role not in ('admin','manager') or not app_private.can_read_employee(r.company_id,r.employee_id) or r.submitted_by=a.id or exists(select 1 from public.employees where id=r.employee_id and membership_id=a.id) then raise exception using errcode='42501',message='LEAVE_REVIEW_FORBIDDEN';end if;
 if p_override is null or (p_override and (a.role<>'admin' or not (r.policy_snapshot->>'admin_override_allowed')::boolean)) then raise exception using errcode='42501',message='LEAVE_OVERRIDE_FORBIDDEN';end if;
 cached:=app_private.begin_command(r.company_id,a.id,'leave.decide',p_key,jsonb_build_array(p_request_id,p_approve,p_reason,p_expected_version,p_override));if cached is not null then return cached;end if;
 route:=r.policy_snapshot->>'approval_route';needs_manager:=route in ('manager','manager_admin') and r.current_step=1;
 if not p_override and ((needs_manager and a.role<>'manager') or (not needs_manager and a.role<>'admin')) then raise exception using errcode='42501',message='LEAVE_APPROVAL_LEVEL_REQUIRED';end if;
 if p_approve is null or p_reason is null or length(btrim(p_reason)) not between 3 and 1000 then raise exception using errcode='22023',message='LEAVE_REASON_REQUIRED';end if;
 if r.status<>'pending' or r.row_version is distinct from p_expected_version then raise exception using errcode='40001',message='LEAVE_REQUEST_CHANGED';end if;
 perform app_private.assert_work_unlocked(r.company_id,r.employee_id,r.start_date,r.end_date);
 if p_approve and not exists(select 1 from public.employees where id=r.employee_id and company_id=r.company_id and status='active' and hire_date+(r.policy_snapshot->>'minimum_service_days')::int<=r.start_date and (end_date is null or end_date>=r.end_date)) then raise exception using errcode='42501',message='LEAVE_INELIGIBLE';end if;
 terminal:=not p_approve or p_override or route<>'manager_admin' or r.current_step=2;
 if p_approve and terminal then
  for d in select work_date,sum(units) units from public.leave_request_days where company_id=r.company_id and employee_id=r.employee_id and (request_id=r.id or state='approved') and work_date between r.start_date and r.end_date group by work_date loop
   perform app_private.assert_leave_attendance(r.company_id,r.employee_id,d.work_date,d.units);
  end loop;
 end if;
 insert into public.leave_decisions(company_id,employee_id,request_id,step,decision,actor_id,reason)
 values(r.company_id,r.employee_id,r.id,r.current_step,case when p_override then 'override_' else '' end||case when p_approve then 'approved' else 'rejected' end,a.id,btrim(p_reason));
 if terminal then
  update public.leave_requests set status=case when p_approve then 'approved' else 'rejected' end,row_version=row_version+1 where id=r.id returning * into r;
  update public.leave_request_days set state=case when p_approve then 'approved' else 'released' end where request_id=r.id;
  insert into public.leave_ledger(company_id,employee_id,account_id,request_id,kind,balance_delta,reserved_delta,effective_date,source_key,reason,actor_id)
  values(r.company_id,r.employee_id,r.account_id,r.id,case when p_approve then 'consumption' else 'release' end,case when p_approve then -r.units else 0 end,-r.units,app_private.company_today(r.company_id),'decision:'||r.id,p_reason,a.id);
 else update public.leave_requests set current_step=2,row_version=row_version+1 where id=r.id returning * into r;end if;
 result:=to_jsonb(r);
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(r.company_id,a.id,'leave.decided',r.id,jsonb_build_object('request',result,'reason',p_reason,'override',p_override));
 perform app_private.finish_command(r.company_id,a.id,'leave.decide',p_key,result);return result;
end $$;


ALTER FUNCTION "public"."decide_leave_request"("p_request_id" "uuid", "p_approve" boolean, "p_reason" "text", "p_expected_version" bigint, "p_override" boolean, "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_attendance_detail"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$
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
 return result||jsonb_build_object('effective',public.get_effective_work_day(p_company_id,p_employee_id,p_date));
end $$;


ALTER FUNCTION "public"."get_attendance_detail"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_attendance_history"("p_company_id" "uuid", "p_employee_id" "uuid", "p_from" "date", "p_to" "date") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."get_attendance_history"("p_company_id" "uuid", "p_employee_id" "uuid", "p_from" "date", "p_to" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_attendance_settings"("p_company_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."get_attendance_settings"("p_company_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_dashboard"("p_company_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$ declare result jsonb; recent jsonb;
begin
  if (app_private.membership(p_company_id)).id is null then raise exception using errcode='42501',message='FORBIDDEN'; end if;
  select jsonb_build_object('total_employees',count(*),'active_employees',count(*) filter(where status='active'),
    'inactive_employees',count(*) filter(where status='inactive'),'total_branches',count(distinct branch_id)) into result
    from public.employees where company_id=p_company_id;
  if app_private.is_admin(p_company_id) then result:=result||jsonb_build_object('total_branches',(select count(*) from public.branches where company_id=p_company_id and is_active)); end if;
  select coalesce(jsonb_agg(app_private.employee_json(q::public.employees) order by q.created_at desc),'[]'::jsonb) into recent from
    (select e.* from public.employees e where e.company_id=p_company_id order by e.created_at desc,e.id limit 5) q;
  return result||jsonb_build_object('recent_employees',recent);
end $$;


ALTER FUNCTION "public"."get_dashboard"("p_company_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_effective_work_day"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."get_effective_work_day"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_employee"("p_employee_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$ declare employee public.employees; result jsonb; contact public.employee_private;
begin
  select * into employee from public.employees where id=p_employee_id;
  if employee.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
  result:=app_private.employee_json(employee);
  select * into contact from public.employee_private where employee_id=employee.id;
  if contact.employee_id is not null then result:=result||jsonb_build_object('email',contact.email,'phone',contact.phone); end if;
  return result;
end $$;


ALTER FUNCTION "public"."get_employee"("p_employee_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_leave_ledger"("p_company_id" "uuid", "p_account_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$ begin
 if not exists(select 1 from public.leave_accounts where company_id=p_company_id and id=p_account_id) then raise exception using errcode='42501',message='FORBIDDEN';end if;
 return jsonb_build_object('balance',app_private.leave_balance(p_account_id),'entries',coalesce((select jsonb_agg(to_jsonb(l) order by created_at,id) from public.leave_ledger l where company_id=p_company_id and account_id=p_account_id),'[]'));
end $$;


ALTER FUNCTION "public"."get_leave_ledger"("p_company_id" "uuid", "p_account_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_leave_workspace"("p_company_id" "uuid", "p_from" "date", "p_to" "date", "p_status" "text" DEFAULT 'all'::"text", "p_employee_id" "uuid" DEFAULT NULL::"uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;result jsonb;begin
 a:=app_private.membership(p_company_id);if a.id is null then raise exception using errcode='42501',message='FORBIDDEN';end if;
 if p_from is null or p_to is null or p_to<p_from or p_to-p_from>366 or p_status is null or p_status not in ('all','pending','approved','rejected','cancelled') then raise exception using errcode='22023',message='INVALID_FILTER';end if;
 select jsonb_build_object('today',app_private.company_today(p_company_id),'calendar',(select to_jsonb(c) from public.work_calendars c where company_id=p_company_id),
 'holidays',coalesce((select jsonb_agg(to_jsonb(h) order by holiday_date) from public.company_holidays h where company_id=p_company_id and holiday_date between p_from and p_to),'[]'),
 'policies',coalesce((select jsonb_agg(to_jsonb(p)||jsonb_build_object('name',t.name,'code',t.code) order by t.name,p.version desc) from public.leave_policy_versions p join public.leave_types t on t.id=p.type_id where p.company_id=p_company_id),'[]'),
 'employees',coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'name',full_name,'code',employee_code,'hire_date',hire_date,'status',status) order by full_name) from public.employees e where company_id=p_company_id),'[]'),
 'accounts',coalesce((select jsonb_agg(to_jsonb(c)||jsonb_build_object('name',t.name,'employee_name',e.full_name,'balance',app_private.leave_balance(c.id),'policy',to_jsonb(p))) from public.leave_accounts c join public.leave_types t on t.id=c.type_id join public.leave_policy_versions p on p.id=c.policy_id join public.employees e on e.id=c.employee_id where c.company_id=p_company_id and (p_employee_id is null or c.employee_id=p_employee_id)),'[]'),
 'requests',coalesce((select jsonb_agg(x order by x->>'created_at' desc) from (select to_jsonb(r)||jsonb_build_object('employee_name',e.full_name,'type_name',t.name,
 'decisions',coalesce((select jsonb_agg(to_jsonb(d) order by created_at) from public.leave_decisions d where request_id=r.id),'[]'),
 'can_cancel',r.status in ('pending','approved') and (r.submitted_by=a.id or (a.role='admin' and (r.policy_snapshot->>'admin_override_allowed')::boolean)),
 'can_review',r.status='pending' and a.role in ('admin','manager') and r.submitted_by<>a.id and e.membership_id is distinct from a.id and
 ((a.role='manager' and r.current_step=1 and r.policy_snapshot->>'approval_route' in ('manager','manager_admin')) or (a.role='admin' and (r.policy_snapshot->>'approval_route'='admin' or r.current_step=2))),
 'can_override',r.status='pending' and a.role='admin' and r.submitted_by<>a.id and e.membership_id is distinct from a.id and (r.policy_snapshot->>'admin_override_allowed')::boolean) x
 from public.leave_requests r join public.employees e on e.id=r.employee_id join public.leave_accounts c on c.id=r.account_id join public.leave_types t on t.id=c.type_id
 where r.company_id=p_company_id and r.start_date<=p_to and r.end_date>=p_from and (p_status='all' or r.status=p_status) and (p_employee_id is null or r.employee_id=p_employee_id) order by r.created_at desc limit 500) q),'[]'),
 'days',coalesce((select jsonb_agg(to_jsonb(d) order by work_date) from public.leave_request_days d where company_id=p_company_id and work_date between p_from and p_to and state in ('reserved','approved') and (p_employee_id is null or employee_id=p_employee_id)),'[]'),
 'documents_ready',to_regprocedure('public.prepare_leave_attachment(uuid,text,text,bigint,uuid)') is not null) into result;
 return result;
end $$;


ALTER FUNCTION "public"."get_leave_workspace"("p_company_id" "uuid", "p_from" "date", "p_to" "date", "p_status" "text", "p_employee_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_my_attendance"("p_company_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."get_my_attendance"("p_company_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_my_memberships"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE
    SET "search_path" TO ''
    AS $$ select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'company_id',m.company_id,'company_name',c.name,
  'company_timezone',c.timezone,'role',m.role,'status',m.status,'display_name',m.display_name,'must_set_password',app_private.must_set_password(),'employee_id',
  (select e.id from public.employees e where e.company_id=m.company_id and e.membership_id=m.id and e.status='active' limit 1)) order by c.name),'[]'::jsonb)
  from public.company_memberships m join public.companies c on c.id=m.company_id
  where m.user_id=auth.uid() and m.status='active' and c.is_active $$;


ALTER FUNCTION "public"."get_my_memberships"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_payroll_item"("p_item_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$
declare i public.payroll_items;begin
 select * into i from public.payroll_items where id=p_item_id;if i.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN';end if;
 return app_private.payroll_item_json(i)||jsonb_build_object('snapshot',i.snapshot,'payments',coalesce((select jsonb_agg(to_jsonb(p)||jsonb_build_object('amount',p.amount::text,'reversed',exists(select 1 from public.payroll_payments x where x.reverses_id=p.id)) order by created_at) from public.payroll_payments p where item_id=i.id),'[]'),'payslip',(select to_jsonb(s) from public.payroll_payslips s where item_id=i.id));
end $$;


ALTER FUNCTION "public"."get_payroll_item"("p_item_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_payroll_workspace"("p_company_id" "uuid", "p_period_id" "uuid" DEFAULT NULL::"uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;begin
 a:=app_private.membership(p_company_id);if a.id is null or a.role='manager' then raise exception using errcode='42501',message='PAYROLL_ACCESS_DENIED';end if;
 return jsonb_build_object('today',app_private.company_today(p_company_id),'is_admin',a.role='admin','currency',(select currency_code from public.companies where id=p_company_id),
 'policies',coalesce((select jsonb_agg(to_jsonb(p) order by version desc) from public.payroll_policies p where company_id=p_company_id),'[]'),
 'components',coalesce((select jsonb_agg(to_jsonb(c) order by name) from public.salary_components c where company_id=p_company_id),'[]'),
 'employees',case when a.role='admin' then coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',full_name,'code',employee_code,'status',status) order by full_name) from public.employees where company_id=p_company_id),'[]') else '[]'::jsonb end,
 'agreements',coalesce((select jsonb_agg(to_jsonb(s)||jsonb_build_object('base_rate',s.base_rate::text,'employee_name',e.full_name,'components',coalesce((select jsonb_agg(to_jsonb(c)||jsonb_build_object('amount',c.amount::text,'name',sc.name,'kind',sc.kind)) from public.salary_agreement_components c join public.salary_components sc on sc.id=c.component_id where agreement_id=s.id),'[]')) order by s.effective_from desc) from public.salary_agreements s join public.employees e on e.id=s.employee_id where s.company_id=p_company_id),'[]'),
 'periods',coalesce((select jsonb_agg(to_jsonb(p)||jsonb_build_object('employees',coalesce((select jsonb_agg(employee_id) from public.payroll_period_employees where period_id=p.id),'[]')) order by start_date desc) from public.payroll_periods p where company_id=p_company_id),'[]'),
 'items',coalesce((select jsonb_agg(x order by x->>'period_start' desc,x->>'employee_name') from(select app_private.payroll_item_json(i) x from public.payroll_items i where company_id=p_company_id and (p_period_id is null or period_id=p_period_id) and (a.role<>'admin' or exists(select 1 from public.payroll_periods p where p.id=i.period_id and p.revision=i.revision)) order by i.created_at desc limit 500) q),'[]'),
 'adjustments',coalesce((select jsonb_agg(to_jsonb(x)||jsonb_build_object('quantity',x.quantity::text,'unit_rate',x.unit_rate::text,'voided',exists(select 1 from public.payroll_adjustment_voids where adjustment_id=x.id)) order by created_at) from public.payroll_adjustments x where company_id=p_company_id and (p_period_id is null or period_id=p_period_id)),'[]'));
end $$;


ALTER FUNCTION "public"."get_payroll_workspace"("p_company_id" "uuid", "p_period_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."list_attendance_day"("p_company_id" "uuid", "p_date" "date" DEFAULT NULL::"date", "p_search" "text" DEFAULT ''::"text", "p_branch_id" "uuid" DEFAULT NULL::"uuid", "p_status" "text" DEFAULT 'all'::"text", "p_offset" integer DEFAULT 0, "p_limit" integer DEFAULT 50) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."list_attendance_day"("p_company_id" "uuid", "p_date" "date", "p_search" "text", "p_branch_id" "uuid", "p_status" "text", "p_offset" integer, "p_limit" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."list_attendance_requests"("p_company_id" "uuid", "p_status" "text" DEFAULT 'pending'::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."list_attendance_requests"("p_company_id" "uuid", "p_status" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."list_branches"("p_company_id" "uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE
    SET "search_path" TO ''
    AS $$ select coalesce(jsonb_agg(to_jsonb(b) order by b.name),'[]'::jsonb) from public.branches b where b.company_id=p_company_id $$;


ALTER FUNCTION "public"."list_branches"("p_company_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."list_employees"("p_company_id" "uuid", "p_search" "text" DEFAULT ''::"text", "p_status" "text" DEFAULT 'all'::"text", "p_offset" integer DEFAULT 0, "p_limit" integer DEFAULT 25) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$ declare items jsonb; total bigint;
begin
  if (app_private.membership(p_company_id)).id is null then raise exception using errcode='42501',message='FORBIDDEN'; end if;
  if p_status is null or p_status not in ('all','active','inactive') or p_offset is null or p_offset < 0 or p_limit is null or p_limit not between 1 and 100 or p_search is null or length(p_search)>120 then raise exception using errcode='22023',message='INVALID_FILTER'; end if;
  -- strpos treats search as plain text, so %, _, and API filter syntax are not wildcards.
  select count(*) into total from public.employees e where e.company_id=p_company_id and (p_status='all' or e.status=p_status)
    and (p_search='' or strpos(lower(e.full_name||' '||e.employee_code||' '||coalesce(e.job_title,'')),lower(p_search))>0);
  select coalesce(jsonb_agg(app_private.employee_json(q::public.employees) order by q.full_name,q.id),'[]'::jsonb) into items from
    (select e.* from public.employees e where e.company_id=p_company_id and (p_status='all' or e.status=p_status)
    and (p_search='' or strpos(lower(e.full_name||' '||e.employee_code||' '||coalesce(e.job_title,'')),lower(p_search))>0)
    order by e.full_name,e.id limit p_limit offset p_offset) q;
  return jsonb_build_object('items',items,'total',total);
end $$;


ALTER FUNCTION "public"."list_employees"("p_company_id" "uuid", "p_search" "text", "p_status" "text", "p_offset" integer, "p_limit" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."list_managers"("p_company_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$ begin
  if not app_private.is_admin(p_company_id) then raise exception using errcode='42501',message='FORBIDDEN'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'display_name',m.display_name) order by m.display_name),'[]'::jsonb)
    from public.company_memberships m where m.company_id=p_company_id and m.role='manager' and m.status='active');
end $$;


ALTER FUNCTION "public"."list_managers"("p_company_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."list_memberships"("p_company_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$ begin
  if not app_private.is_admin(p_company_id) then raise exception using errcode='42501',message='FORBIDDEN'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'display_name',m.display_name,'role',m.role,'status',m.status,'row_version',m.row_version,
    'employee_id',(select e.id from public.employees e where e.company_id=m.company_id and e.membership_id=m.id and e.status='active' limit 1)) order by m.display_name),'[]'::jsonb)
    from public.company_memberships m where m.company_id=p_company_id);
end $$;


ALTER FUNCTION "public"."list_memberships"("p_company_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."manual_punch_attendance"("p_company_id" "uuid", "p_kind" "text", "p_reason" "text", "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."manual_punch_attendance"("p_company_id" "uuid", "p_kind" "text", "p_reason" "text", "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."mark_attendance"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date", "p_status" "text", "p_reason" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."mark_attendance"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date", "p_status" "text", "p_reason" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."prepare_employee_invitation"("p_company_id" "uuid", "p_employee_id" "uuid", "p_email" "text", "p_role" "text", "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $_$ declare actor public.company_memberships; employee public.employees; invite public.employee_invitations;
  normalized_email text; saved jsonb; result jsonb;
begin
  actor:=app_private.require_admin(p_company_id);
  normalized_email:=lower(btrim(p_email));
  if normalized_email is null or length(normalized_email)>254 or normalized_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or p_role is null or p_role not in ('admin','manager','employee') then
    raise exception using errcode='22023',message='INVALID_INVITATION'; end if;
  saved:=app_private.begin_command(p_company_id,actor.id,'prepare_employee_invitation',p_idempotency_key,
    jsonb_build_object('employee_id',p_employee_id,'email',normalized_email,'role',p_role));
  if saved is not null then return saved; end if;
  if p_employee_id is null and p_role='employee' then raise exception using errcode='22023',message='EMPLOYEE_PROFILE_REQUIRED'; end if;
  if p_employee_id is not null then
    select * into employee from public.employees where company_id=p_company_id and id=p_employee_id for update;
    if employee.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
    if employee.status<>'active' then raise exception using errcode='22023',message='EMPLOYEE_INACTIVE'; end if;
    if employee.membership_id is not null then raise exception using errcode='22023',message='EMPLOYEE_ALREADY_LINKED'; end if;
  end if;
  if exists(select 1 from public.company_memberships m join auth.users u on u.id=m.user_id where m.company_id=p_company_id and lower(u.email)=normalized_email) then
    raise exception using errcode='22023',message='ACCOUNT_ALREADY_MEMBER'; end if;
  -- Old Auth links can still authenticate, but cannot activate a revoked invite.
  update public.employee_invitations i set status='revoked'
    where i.company_id=p_company_id and i.status in ('pending','sent')
    and (i.expires_at<=now() or not exists(select 1 from public.company_memberships m
      where m.company_id=i.company_id and m.id=i.invited_by and m.role='admin' and m.status='active'));
  -- Reopening the dialog creates a new command key. Reuse an identical pending
  -- invitation so email failures remain retryable without changing its authority.
  select * into invite from public.employee_invitations where company_id=p_company_id
    and email=normalized_email and status in ('pending','sent') for update;
  if invite.id is not null then
    if invite.employee_id is distinct from p_employee_id or invite.role<>p_role then
      raise exception using errcode='22023',message='INVITATION_CONFLICT_REVOKE_FIRST';
    end if;
    result:=jsonb_build_object('invitation_id',invite.id,'email',invite.email,'role',invite.role,'status',invite.status,'delivery_status',invite.delivery_status);
    perform app_private.finish_command(p_company_id,actor.id,'prepare_employee_invitation',p_idempotency_key,result);
    return result;
  end if;
  insert into public.employee_invitations(company_id,employee_id,email,role,invited_by)
    values(p_company_id,p_employee_id,normalized_email,p_role,actor.id) returning * into invite;
  insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details)
    values(p_company_id,actor.id,'invitation.prepared',invite.id,jsonb_build_object('employee_id',p_employee_id,'role',p_role));
  result:=jsonb_build_object('invitation_id',invite.id,'email',invite.email,'role',invite.role,'status',invite.status,'delivery_status',invite.delivery_status);
  perform app_private.finish_command(p_company_id,actor.id,'prepare_employee_invitation',p_idempotency_key,result);
  return result;
end $_$;


ALTER FUNCTION "public"."prepare_employee_invitation"("p_company_id" "uuid", "p_employee_id" "uuid", "p_email" "text", "p_role" "text", "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."prepare_leave_attachment"("p_company_id" "uuid", "p_name" "text", "p_mime" "text", "p_size" bigint, "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;e public.employees;v public.leave_attachments;cached jsonb;begin
 a:=app_private.attendance_actor(p_company_id);
 cached:=app_private.begin_command(p_company_id,a.id,'leave.attachment',p_key,jsonb_build_array(p_name,p_mime,p_size));if cached is not null then return cached;end if;
 select * into e from public.employees where company_id=p_company_id and membership_id=a.id and status='active';
 if e.id is null then raise exception using errcode='42501',message='EMPLOYEE_PROFILE_REQUIRED';end if;
 if p_name is null or length(btrim(p_name)) not between 1 and 160 or p_name ~ '[\\/[:cntrl:]]' or p_mime is null or p_mime not in ('application/pdf','image/jpeg','image/png') or p_size is null or p_size not between 1 and 5242880 then raise exception using errcode='22023',message='INVALID_LEAVE_DOCUMENT';end if;
 v.id:=gen_random_uuid();
 insert into public.leave_attachments(id,company_id,employee_id,uploaded_by,object_name,original_name,content_type,byte_size)
 values(v.id,p_company_id,e.id,a.id,p_company_id||'/'||e.id||'/'||v.id||case p_mime when 'application/pdf' then '.pdf' when 'image/png' then '.png' else '.jpg' end,p_name,p_mime,p_size) returning * into v;
 cached:=to_jsonb(v);perform app_private.finish_command(p_company_id,a.id,'leave.attachment',p_key,cached);return cached;
end $$;


ALTER FUNCTION "public"."prepare_leave_attachment"("p_company_id" "uuid", "p_name" "text", "p_mime" "text", "p_size" bigint, "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."prepare_payroll_payslip"("p_item_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare i public.payroll_items;p public.payroll_periods;a public.company_memberships;s public.payroll_payslips;begin
 select * into i from public.payroll_items where id=p_item_id;a:=app_private.attendance_actor(i.company_id);
 if not app_private.payroll_item_reader(i.id) then raise exception using errcode='42501',message='FORBIDDEN';end if;
 select * into p from public.payroll_periods where id=i.period_id;
 if p.status<>'finalized' or p.revision<>i.revision then raise exception using errcode='22023',message='PAYROLL_NOT_FINALIZED';end if;
 insert into public.payroll_payslips(item_id,company_id,employee_id,object_name,snapshot_hash) values(i.id,i.company_id,i.employee_id,i.company_id||'/'||i.employee_id||'/'||i.id||'.pdf',i.source_hash) on conflict(item_id) do nothing;
 select * into s from public.payroll_payslips where item_id=i.id;return to_jsonb(s)||jsonb_build_object('finalized_at',p.finalized_at);
end $$;


ALTER FUNCTION "public"."prepare_payroll_payslip"("p_item_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."preview_leave_request"("p_company_id" "uuid", "p_account_id" "uuid", "p_start" "date", "p_end" "date", "p_day_part" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO ''
    AS $$
declare c public.leave_accounts;p public.leave_policy_versions;e public.employees;days jsonb;units numeric;cal public.work_calendars;begin
 if (app_private.membership(p_company_id)).id is null then raise exception using errcode='42501',message='FORBIDDEN';end if;
 select * into c from public.leave_accounts where company_id=p_company_id and id=p_account_id;
 if c.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN';end if;
 select * into p from public.leave_policy_versions where id=c.policy_id;select * into e from public.employees where id=c.employee_id;
 select * into cal from public.work_calendars where company_id=p_company_id;
 if cal.company_id is null then raise exception using errcode='22023',message='WORK_CALENDAR_REQUIRED';end if;
 if p_start is null or p_end is null or p_end<p_start or p_end-p_start>=366 or p_start<c.cycle_start or p_end>c.cycle_end or p_day_part is null or p_day_part not in ('full','am','pm') or (p_day_part<>'full' and (not p.half_day_allowed or p_start<>p_end)) then raise exception using errcode='22023',message='INVALID_LEAVE_DATES_OR_HALF_DAY';end if;
 if e.status<>'active' or p_start<e.hire_date+p.minimum_service_days or (e.end_date is not null and p_end>e.end_date) then raise exception using errcode='42501',message='LEAVE_INELIGIBLE';end if;
 if p_start<app_private.company_today(p_company_id)+p.minimum_notice_days then raise exception using errcode='22023',message='LEAVE_NOTICE_REQUIRED';end if;
 select coalesce(jsonb_agg(jsonb_build_object('date',d::date,'units',case when p_day_part='full' then 1 else 0.5 end) order by d),'[]'),
 coalesce(sum(case when p_day_part='full' then 1 else 0.5 end),0) into days,units
 from generate_series(p_start::timestamp,p_end::timestamp,interval '1 day') d
 where (p.count_weekly_offs or not extract(dow from d)::int=any(cal.weekly_offs))
 and (p.count_holidays or not exists(select 1 from public.company_holidays where company_id=p_company_id and holiday_date=d::date));
 if units=0 then raise exception using errcode='22023',message='NO_CHARGEABLE_LEAVE_DAYS';end if;
 if exists(select 1 from public.leave_request_days where company_id=p_company_id and employee_id=e.id and state in ('reserved','approved') and work_date in (select (x->>'date')::date from jsonb_array_elements(days) x) and (day_part='full' or p_day_part='full' or day_part=p_day_part)) then raise exception using errcode='22023',message='LEAVE_OVERLAP';end if;
 if p.balance_required and not p.allow_negative and (app_private.leave_balance(c.id)->>'available')::numeric<units then raise exception using errcode='22023',message='INSUFFICIENT_LEAVE_BALANCE';end if;
 return jsonb_build_object('units',units,'days',days,'policy',to_jsonb(p),'balance',app_private.leave_balance(c.id));
end $$;


ALTER FUNCTION "public"."preview_leave_request"("p_company_id" "uuid", "p_account_id" "uuid", "p_start" "date", "p_end" "date", "p_day_part" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."punch_attendance"("p_company_id" "uuid", "p_kind" "text", "p_latitude" double precision, "p_longitude" double precision, "p_accuracy_m" numeric, "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."punch_attendance"("p_company_id" "uuid", "p_kind" "text", "p_latitude" double precision, "p_longitude" double precision, "p_accuracy_m" numeric, "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."record_invitation_delivery"("p_invitation_id" "uuid", "p_delivery_status" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ begin
  if p_delivery_status is null or p_delivery_status not in ('sent','existing_account','failed') then
    raise exception using errcode='22023',message='INVALID_DELIVERY_STATUS'; end if;
  update public.employee_invitations set delivery_status=p_delivery_status,delivery_lease_until=null,
    status=case when p_delivery_status='sent' then 'sent' else 'pending' end
    where id=p_invitation_id and status in ('pending','sent') and expires_at>now();
end $$;


ALTER FUNCTION "public"."record_invitation_delivery"("p_invitation_id" "uuid", "p_delivery_status" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."record_payroll_payment"("p_item_id" "uuid", "p_amount" numeric, "p_method" "text", "p_reference" "text", "p_paid_on" "date", "p_reason" "text", "p_reverse_id" "uuid", "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;i public.payroll_items;p public.payroll_periods;prior public.payroll_payments;v public.payroll_payments;cached jsonb;paid numeric;amount numeric;begin
 select * into i from public.payroll_items where id=p_item_id;a:=app_private.require_admin(i.company_id);select * into p from public.payroll_periods where id=i.period_id;
 cached:=app_private.begin_command(i.company_id,a.id,'payroll.payment',p_key,jsonb_build_array(p_item_id,p_amount,p_method,p_reference,p_paid_on,p_reason,p_reverse_id));if cached is not null then return cached;end if;
 if p.status<>'finalized' or p.revision<>i.revision then raise exception using errcode='22023',message='PAYROLL_NOT_FINALIZED';end if;
 if p_paid_on is null or p_paid_on>app_private.company_today(i.company_id) or p_paid_on<p.start_date then raise exception using errcode='22023',message='INVALID_PAYMENT_DATE';end if;
 select coalesce(sum(x.amount),0) into paid from public.payroll_payments x where item_id=i.id;
 if p_reverse_id is not null then
  select * into prior from public.payroll_payments where id=p_reverse_id and item_id=i.id and company_id=i.company_id and reverses_id is null;
  if prior.id is null or exists(select 1 from public.payroll_payments where reverses_id=prior.id) then raise exception using errcode='22023',message='INVALID_PAYMENT_REVERSAL';end if;
  amount:=-prior.amount;
 else
  if p_amount is null or p_amount<=0 or p_amount<>round(p_amount,i.currency_scale) or p_amount>i.net-paid then raise exception using errcode='22023',message='INVALID_PAYMENT_AMOUNT';end if;
  amount:=p_amount;
 end if;
 insert into public.payroll_payments(company_id,employee_id,item_id,amount,method,reference,paid_on,reverses_id,reason,recorded_by)
 values(i.company_id,i.employee_id,i.id,amount,p_method,p_reference,p_paid_on,p_reverse_id,p_reason,a.id) returning * into v;
 cached:=to_jsonb(v)||jsonb_build_object('amount',v.amount::text,'outstanding',(i.net-paid-amount)::text);
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(i.company_id,a.id,case when p_reverse_id is null then 'payroll.payment_recorded' else 'payroll.payment_reversed' end,v.id,cached);
 perform app_private.finish_command(i.company_id,a.id,'payroll.payment',p_key,cached);return cached;
end $$;


ALTER FUNCTION "public"."record_payroll_payment"("p_item_id" "uuid", "p_amount" numeric, "p_method" "text", "p_reference" "text", "p_paid_on" "date", "p_reason" "text", "p_reverse_id" "uuid", "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."request_attendance_correction"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date", "p_status" "text", "p_in_local" "text", "p_out_local" "text", "p_reason" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $_$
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
end $_$;


ALTER FUNCTION "public"."request_attendance_correction"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date", "p_status" "text", "p_in_local" "text", "p_out_local" "text", "p_reason" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."review_payroll_period"("p_period_id" "uuid", "p_expected_version" bigint, "p_reason" "text", "p_finalize" boolean, "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;p public.payroll_periods;policy public.payroll_policies;i public.payroll_items;cached jsonb;fresh jsonb;begin
 select * into p from public.payroll_periods where id=p_period_id;a:=app_private.require_admin(p.company_id);select * into p from public.payroll_periods where id=p_period_id;
 cached:=app_private.begin_command(p.company_id,a.id,'payroll.review',p_key,jsonb_build_array(p_period_id,p_expected_version,p_reason,p_finalize));if cached is not null then return cached;end if;
 if p.status='finalized' then raise exception using errcode='42501',message='IMMUTABLE_PAYROLL';end if;
 if p.row_version is distinct from p_expected_version then raise exception using errcode='40001',message='STALE_VERSION';end if;
 if p_finalize is null or (p_finalize and p.status<>'review') or (not p_finalize and p.status<>'calculated') then raise exception using errcode='22023',message='PAYROLL_REVIEW_REQUIRED';end if;
 select * into policy from public.payroll_policies where id=p.policy_id;
 if p_finalize and (not policy.finalization_enabled or not policy.statutory_reviewed or app_private.company_today(p.company_id)<=p.end_date) then raise exception using errcode='22023',message='PAYROLL_FINALIZATION_NOT_READY';end if;
 if p_finalize and policy.separate_reviewer and p.reviewed_by=a.id then raise exception using errcode='42501',message='SEPARATE_PAYROLL_REVIEWER_REQUIRED';end if;
 if not exists(select 1 from public.payroll_items where period_id=p.id and revision=p.revision) then raise exception using errcode='22023',message='PAYROLL_CALCULATION_REQUIRED';end if;
 for i in select * from public.payroll_items where period_id=p.id and revision=p.revision order by employee_id loop
  if jsonb_array_length(i.blockers)>0 then raise exception using errcode='22023',message='PAYROLL_UNRESOLVED_INPUTS';end if;
  fresh:=app_private.calculate_payroll_employee(p.id,i.employee_id);
  if fresh->>'source_hash'<>i.source_hash then raise exception using errcode='40001',message='PAYROLL_INPUTS_CHANGED';end if;
 end loop;
 if p_finalize then
  update public.attendance_records set locked_at=statement_timestamp() where company_id=p.company_id and work_date between p.start_date and p.end_date and employee_id in (select employee_id from public.payroll_period_employees where period_id=p.id);
  insert into public.workforce_period_locks(company_id,employee_id,start_date,end_date,source_id,created_by) select p.company_id,employee_id,p.start_date,p.end_date,p.id,a.id from public.payroll_period_employees where period_id=p.id;
 end if;
 update public.payroll_periods set status=case when p_finalize then 'finalized' else 'review' end,row_version=row_version+1,reviewed_by=case when p_finalize then reviewed_by else a.id end,finalized_by=case when p_finalize then a.id else null end,finalized_at=case when p_finalize then statement_timestamp() else null end where id=p.id returning * into p;
 insert into public.payroll_reviews(company_id,period_id,revision,kind,actor_id,reason) values(p.company_id,p.id,p.revision,case when p_finalize then 'finalize' else 'review' end,a.id,p_reason);
 cached:=to_jsonb(p);insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p.company_id,a.id,case when p_finalize then 'payroll.finalized' else 'payroll.reviewed' end,p.id,cached||jsonb_build_object('reason',p_reason));perform app_private.finish_command(p.company_id,a.id,'payroll.review',p_key,cached);return cached;
end $$;


ALTER FUNCTION "public"."review_payroll_period"("p_period_id" "uuid", "p_expected_version" bigint, "p_reason" "text", "p_finalize" boolean, "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."revoke_employee_invitation"("p_invitation_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ declare invite public.employee_invitations; actor public.company_memberships;
begin
  select * into invite from public.employee_invitations where id=p_invitation_id;
  if invite.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
  actor:=app_private.require_admin(invite.company_id);
  update public.employee_invitations set status='revoked' where id=invite.id and status in ('pending','sent');
  if found then insert into public.audit_events(company_id,actor_membership_id,action,subject_id) values(invite.company_id,actor.id,'invitation.revoked',invite.id); end if;
end $$;


ALTER FUNCTION "public"."revoke_employee_invitation"("p_invitation_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."rls_auto_enable"() RETURNS "event_trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
DECLARE
  cmd record;
  tbl name;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        SELECT c.relname INTO tbl FROM pg_catalog.pg_class c WHERE c.oid = cmd.objid;
        EXECUTE format('alter table if exists %I.%I enable row level security', cmd.schema_name, tbl);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$$;


ALTER FUNCTION "public"."rls_auto_enable"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."save_attendance_policy"("p_company_id" "uuid", "p_expected_minutes" integer, "p_max_session_minutes" integer, "p_gps_enabled" boolean, "p_max_accuracy_m" numeric, "p_expected_version" bigint, "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."save_attendance_policy"("p_company_id" "uuid", "p_expected_minutes" integer, "p_max_session_minutes" integer, "p_gps_enabled" boolean, "p_max_accuracy_m" numeric, "p_expected_version" bigint, "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."save_attendance_workplace"("p_company_id" "uuid", "p_branch_id" "uuid", "p_latitude" double precision, "p_longitude" double precision, "p_radius_m" numeric, "p_is_active" boolean, "p_expected_version" bigint, "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."save_attendance_workplace"("p_company_id" "uuid", "p_branch_id" "uuid", "p_latitude" double precision, "p_longitude" double precision, "p_radius_m" numeric, "p_is_active" boolean, "p_expected_version" bigint, "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."save_branch"("p_company_id" "uuid", "p_branch" "jsonb", "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ declare actor public.company_memberships; branch public.branches; saved jsonb; result jsonb; target_id uuid;
begin
  actor:=app_private.require_admin(p_company_id);
  if jsonb_typeof(p_branch) is distinct from 'object' or exists(select 1 from jsonb_object_keys(p_branch) k where k not in ('id','row_version','code','name','timezone','address','is_active')) then raise exception using errcode='22023',message='INVALID_BRANCH_FIELDS'; end if;
  saved:=app_private.begin_command(p_company_id,actor.id,'save_branch',p_idempotency_key,p_branch); if saved is not null then return saved; end if;
  target_id:=nullif(p_branch->>'id','')::uuid;
  if target_id is null then
    insert into public.branches(company_id,code,name,timezone,address,is_active) values(p_company_id,upper(btrim(p_branch->>'code')),btrim(p_branch->>'name'),p_branch->>'timezone',nullif(btrim(p_branch->>'address'),''),coalesce((p_branch->>'is_active')::boolean,true)) returning * into branch;
  else
    select * into branch from public.branches where company_id=p_company_id and id=target_id for update;
    if branch.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
    if branch.row_version is distinct from (p_branch->>'row_version')::bigint then raise exception using errcode='40001',message='STALE_VERSION'; end if;
    if not coalesce((p_branch->>'is_active')::boolean,true) and exists(select 1 from public.employees where company_id=p_company_id and branch_id=branch.id and status='active') then raise exception using errcode='22023',message='BRANCH_HAS_ACTIVE_EMPLOYEES'; end if;
    update public.branches set code=upper(btrim(p_branch->>'code')),name=btrim(p_branch->>'name'),timezone=p_branch->>'timezone',address=nullif(btrim(p_branch->>'address'),''),is_active=coalesce((p_branch->>'is_active')::boolean,true),updated_at=now(),row_version=row_version+1 where id=branch.id returning * into branch;
  end if;
  insert into public.audit_events(company_id,actor_membership_id,action,subject_id) values(p_company_id,actor.id,case when target_id is null then 'branch.created' else 'branch.updated' end,branch.id);
  result:=to_jsonb(branch); perform app_private.finish_command(p_company_id,actor.id,'save_branch',p_idempotency_key,result); return result;
end $$;


ALTER FUNCTION "public"."save_branch"("p_company_id" "uuid", "p_branch" "jsonb", "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."save_company_holiday"("p_company_id" "uuid", "p_date" "date", "p_name" "text", "p_expected_version" bigint, "p_remove" boolean, "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;h public.company_holidays;cached jsonb;result jsonb;begin
 a:=app_private.require_admin(p_company_id);cached:=app_private.begin_command(p_company_id,a.id,'leave.holiday',p_key,jsonb_build_array(p_date,p_name,p_expected_version,p_remove));if cached is not null then return cached;end if;
 if p_date is null or p_remove is null or p_name is null or length(btrim(p_name)) not between 2 and 120 then raise exception using errcode='22023',message='INVALID_HOLIDAY';end if;
 select * into h from public.company_holidays where company_id=p_company_id and holiday_date=p_date;
 if coalesce(h.row_version,0) is distinct from p_expected_version then raise exception using errcode='40001',message='STALE_VERSION';end if;
 if p_remove then delete from public.company_holidays where id=h.id;result:=jsonb_build_object('removed',h.id);
 else insert into public.company_holidays(company_id,holiday_date,name,created_by) values(p_company_id,p_date,btrim(p_name),a.id)
 on conflict(company_id,holiday_date) do update set name=excluded.name,row_version=company_holidays.row_version+1 returning to_jsonb(company_holidays.*) into result;end if;
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p_company_id,a.id,'leave.holiday_saved',coalesce(h.id,p_company_id),jsonb_build_object('before',to_jsonb(h),'after',result));
 perform app_private.finish_command(p_company_id,a.id,'leave.holiday',p_key,result);return result;
end $$;


ALTER FUNCTION "public"."save_company_holiday"("p_company_id" "uuid", "p_date" "date", "p_name" "text", "p_expected_version" bigint, "p_remove" boolean, "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."save_employee"("p_company_id" "uuid", "p_employee" "jsonb", "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ declare actor public.company_memberships; employee public.employees; result jsonb; saved jsonb; target_id uuid;
  branch uuid; manager uuid; current_manager uuid; email_value text; phone_value text;
begin
  actor:=app_private.require_admin(p_company_id);
  if jsonb_typeof(p_employee) is distinct from 'object' or exists(select 1 from jsonb_object_keys(p_employee) k where k not in ('id','row_version','employee_code','full_name','job_title','employment_type','hire_date','branch_id','manager_membership_id','email','phone')) then
    raise exception using errcode='22023',message='INVALID_EMPLOYEE_FIELDS'; end if;
  saved:=app_private.begin_command(p_company_id,actor.id,'save_employee',p_idempotency_key,p_employee);
  if saved is not null then return saved; end if;
  target_id:=nullif(p_employee->>'id','')::uuid;
  branch:=nullif(p_employee->>'branch_id','')::uuid;
  manager:=nullif(p_employee->>'manager_membership_id','')::uuid;
  email_value:=nullif(lower(btrim(p_employee->>'email')),''); phone_value:=nullif(btrim(p_employee->>'phone'),'');
  if branch is not null and not exists(select 1 from public.branches where company_id=p_company_id and id=branch and is_active) then raise exception using errcode='22023',message='INVALID_BRANCH'; end if;
  if manager is not null and not exists(select 1 from public.company_memberships where company_id=p_company_id and id=manager and role='manager' and status='active') then raise exception using errcode='22023',message='INVALID_MANAGER'; end if;
  if target_id is null then
    insert into public.employees(company_id,employee_code,full_name,job_title,employment_type,hire_date,branch_id)
      values(p_company_id,upper(btrim(p_employee->>'employee_code')),btrim(p_employee->>'full_name'),nullif(btrim(p_employee->>'job_title'),''),p_employee->>'employment_type',(p_employee->>'hire_date')::date,branch)
      returning * into employee;
  else
    select * into employee from public.employees where company_id=p_company_id and id=target_id for update;
    if employee.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
    if employee.row_version is distinct from (p_employee->>'row_version')::bigint then raise exception using errcode='40001',message='STALE_VERSION'; end if;
    if employee.status<>'active' then raise exception using errcode='22023',message='EMPLOYEE_INACTIVE'; end if;
    update public.employees set employee_code=upper(btrim(p_employee->>'employee_code')),full_name=btrim(p_employee->>'full_name'),job_title=nullif(btrim(p_employee->>'job_title'),''),
      employment_type=p_employee->>'employment_type',hire_date=(p_employee->>'hire_date')::date,branch_id=branch,row_version=row_version+1,updated_at=now()
      where id=employee.id returning * into employee;
  end if;
  if manager is not null and manager=employee.membership_id then raise exception using errcode='22023',message='SELF_MANAGER_NOT_ALLOWED'; end if;
  insert into public.employee_private(company_id,employee_id,email,phone) values(p_company_id,employee.id,email_value,phone_value)
    on conflict(employee_id) do update set email=excluded.email,phone=excluded.phone,updated_at=now();
  select manager_membership_id into current_manager from public.manager_assignments where company_id=p_company_id and employee_id=employee.id and ended_at is null;
  if current_manager is distinct from manager then
    update public.manager_assignments set ended_at=now() where company_id=p_company_id and employee_id=employee.id and ended_at is null;
    if manager is not null then insert into public.manager_assignments(company_id,employee_id,manager_membership_id,assigned_by) values(p_company_id,employee.id,manager,actor.id); end if;
  end if;
  if employee.membership_id is not null then update public.company_memberships set display_name=employee.full_name,updated_at=now(),row_version=row_version+1 where company_id=p_company_id and id=employee.membership_id; end if;
  insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p_company_id,actor.id,case when target_id is null then 'employee.created' else 'employee.updated' end,employee.id,jsonb_build_object('row_version',employee.row_version,'branch_id',branch,'manager_membership_id',manager));
  result:=app_private.employee_json(employee)||jsonb_build_object('email',email_value,'phone',phone_value);
  perform app_private.finish_command(p_company_id,actor.id,'save_employee',p_idempotency_key,result);
  return result;
end $$;


ALTER FUNCTION "public"."save_employee"("p_company_id" "uuid", "p_employee" "jsonb", "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."save_manual_attendance_policy"("p_company_id" "uuid", "p_enabled" boolean, "p_expected_version" bigint, "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."save_manual_attendance_policy"("p_company_id" "uuid", "p_enabled" boolean, "p_expected_version" bigint, "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."save_work_calendar"("p_company_id" "uuid", "p_weekly_offs" integer[], "p_expected_version" bigint, "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;c public.work_calendars;cached jsonb;result jsonb;begin
 a:=app_private.require_admin(p_company_id);
 cached:=app_private.begin_command(p_company_id,a.id,'leave.calendar',p_key,jsonb_build_array(p_weekly_offs,p_expected_version));if cached is not null then return cached;end if;
 if p_weekly_offs is null or array_position(p_weekly_offs,null) is not null or not p_weekly_offs<@array[0,1,2,3,4,5,6] or cardinality(p_weekly_offs)>6
 or cardinality(p_weekly_offs)<>(select count(distinct x) from unnest(p_weekly_offs) x) then raise exception using errcode='22023',message='INVALID_WORK_CALENDAR';end if;
 select * into c from public.work_calendars where company_id=p_company_id;
 if coalesce(c.row_version,0) is distinct from p_expected_version then raise exception using errcode='40001',message='STALE_VERSION';end if;
 insert into public.work_calendars(company_id,weekly_offs,updated_by) values(p_company_id,p_weekly_offs,a.id)
 on conflict(company_id) do update set weekly_offs=excluded.weekly_offs,row_version=work_calendars.row_version+1,updated_by=a.id,updated_at=now() returning to_jsonb(work_calendars.*) into result;
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p_company_id,a.id,'leave.calendar_saved',p_company_id,result);
 perform app_private.finish_command(p_company_id,a.id,'leave.calendar',p_key,result);return result;
end $$;


ALTER FUNCTION "public"."save_work_calendar"("p_company_id" "uuid", "p_weekly_offs" integer[], "p_expected_version" bigint, "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_membership_access"("p_membership_id" "uuid", "p_role" "text", "p_status" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$ declare member public.company_memberships; actor public.company_memberships; saved jsonb; result jsonb;
begin
  select * into member from public.company_memberships where id=p_membership_id;
  if member.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
  actor:=app_private.require_admin(member.company_id);
  saved:=app_private.begin_command(member.company_id,actor.id,'set_membership_access',p_idempotency_key,jsonb_build_object('id',p_membership_id,'role',p_role,'status',p_status,'version',p_expected_version));
  if saved is not null then return saved; end if;
  select * into member from public.company_memberships where id=p_membership_id for update;
  if member.id=actor.id then raise exception using errcode='42501',message='CANNOT_CHANGE_OWN_ACCESS'; end if;
  if member.row_version is distinct from p_expected_version then raise exception using errcode='40001',message='STALE_VERSION'; end if;
  if member.role='admin' and member.status='active' and (p_role<>'admin' or p_status<>'active') and (select count(*) from public.company_memberships where company_id=member.company_id and role='admin' and status='active')<=1 then raise exception using errcode='42501',message='LAST_ADMIN_REQUIRED'; end if;
  if p_status='active' and exists(select 1 from public.employees where company_id=member.company_id and membership_id=member.id) and not exists(select 1 from public.employees where company_id=member.company_id and membership_id=member.id and status='active') then raise exception using errcode='22023',message='EMPLOYEE_INACTIVE'; end if;
  if p_role='employee' and not exists(select 1 from public.employees where company_id=member.company_id and membership_id=member.id and status='active') then raise exception using errcode='22023',message='EMPLOYEE_PROFILE_REQUIRED'; end if;
  update public.company_memberships set role=p_role,status=p_status,row_version=row_version+1,updated_at=now() where id=member.id returning * into member;
  if p_role<>'manager' or p_status<>'active' then update public.manager_assignments set ended_at=now() where company_id=member.company_id and manager_membership_id=member.id and ended_at is null; end if;
  insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(member.company_id,actor.id,'membership.access_changed',member.id,jsonb_build_object('role',p_role,'status',p_status));
  result:=jsonb_build_object('id',member.id,'display_name',member.display_name,'role',member.role,'status',member.status,'row_version',member.row_version,'employee_id',(select id from public.employees where company_id=member.company_id and membership_id=member.id and status='active' limit 1));
  perform app_private.finish_command(member.company_id,actor.id,'set_membership_access',p_idempotency_key,result); return result;
end $$;


ALTER FUNCTION "public"."set_membership_access"("p_membership_id" "uuid", "p_role" "text", "p_status" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."submit_leave_request"("p_company_id" "uuid", "p_account_id" "uuid", "p_start" "date", "p_end" "date", "p_day_part" "text", "p_reason" "text", "p_attachment_id" "uuid", "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;c public.leave_accounts;e public.employees;preview jsonb;p public.leave_policy_versions;r public.leave_requests;cached jsonb;result jsonb;begin
 a:=app_private.attendance_actor(p_company_id);
 select * into c from public.leave_accounts where company_id=p_company_id and id=p_account_id;
 select * into e from public.employees where company_id=p_company_id and id=c.employee_id;
 if e.id is null or e.membership_id is distinct from a.id then raise exception using errcode='42501',message='LEAVE_SELF_ONLY';end if;
 cached:=app_private.begin_command(p_company_id,a.id,'leave.submit',p_key,jsonb_build_array(p_account_id,p_start,p_end,p_day_part,p_reason,p_attachment_id));if cached is not null then return cached;end if;
 if p_reason is null or length(btrim(p_reason)) not between 5 and 1000 then raise exception using errcode='22023',message='LEAVE_REASON_REQUIRED';end if;
 preview:=public.preview_leave_request(p_company_id,p_account_id,p_start,p_end,p_day_part);
 select * into p from public.leave_policy_versions where id=c.policy_id;perform app_private.assert_work_unlocked(p_company_id,e.id,p_start,p_end);
 if p.document_required and p_attachment_id is null then raise exception using errcode='22023',message='LEAVE_DOCUMENT_REQUIRED';end if;
 if p_attachment_id is not null and (not exists(select 1 from public.leave_attachments where company_id=p_company_id and employee_id=e.id and id=p_attachment_id and uploaded_by=a.id) or not app_private.leave_attachment_ready(p_attachment_id)) then raise exception using errcode='22023',message='LEAVE_DOCUMENT_NOT_READY';end if;
 if p.approval_route in ('manager','manager_admin') and not exists(select 1 from public.manager_assignments ma join public.company_memberships m on m.id=ma.manager_membership_id where ma.company_id=p_company_id and ma.employee_id=e.id and ma.ended_at is null and m.role='manager' and m.status='active' and m.id<>a.id) and not p.admin_override_allowed then raise exception using errcode='22023',message='LEAVE_APPROVER_UNAVAILABLE';end if;
 insert into public.leave_requests(company_id,employee_id,account_id,start_date,end_date,day_part,units,reason,attachment_id,policy_snapshot,submitted_by)
 values(p_company_id,e.id,c.id,p_start,p_end,p_day_part,(preview->>'units')::numeric,btrim(p_reason),p_attachment_id,to_jsonb(p),a.id) returning * into r;
 insert into public.leave_request_days(company_id,employee_id,request_id,work_date,day_part,units,paid,state)
 select p_company_id,e.id,r.id,(x->>'date')::date,p_day_part,(x->>'units')::numeric,p.paid,'reserved' from jsonb_array_elements(preview->'days') x;
 insert into public.leave_ledger(company_id,employee_id,account_id,request_id,kind,balance_delta,reserved_delta,effective_date,source_key,reason,actor_id)
 values(p_company_id,e.id,c.id,r.id,'reservation',0,r.units,app_private.company_today(p_company_id),'reserve:'||r.id,r.reason,a.id);
 result:=to_jsonb(r);insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p_company_id,a.id,'leave.requested',r.id,result);
 perform app_private.finish_command(p_company_id,a.id,'leave.submit',p_key,result);return result;
end $$;


ALTER FUNCTION "public"."submit_leave_request"("p_company_id" "uuid", "p_account_id" "uuid", "p_start" "date", "p_end" "date", "p_day_part" "text", "p_reason" "text", "p_attachment_id" "uuid", "p_key" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."void_payroll_adjustment"("p_adjustment_id" "uuid", "p_reason" "text", "p_key" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare a public.company_memberships;v public.payroll_adjustments;p public.payroll_periods;cached jsonb;begin
 select * into v from public.payroll_adjustments where id=p_adjustment_id;a:=app_private.require_admin(v.company_id);select * into p from public.payroll_periods where id=v.period_id;
 cached:=app_private.begin_command(p.company_id,a.id,'payroll.void_adjustment',p_key,jsonb_build_array(p_adjustment_id,p_reason));if cached is not null then return cached;end if;
 if p.status='finalized' then raise exception using errcode='42501',message='IMMUTABLE_PAYROLL';end if;
 insert into public.payroll_adjustment_voids(adjustment_id,company_id,employee_id,reason,created_by) values(v.id,v.company_id,v.employee_id,p_reason,a.id);
 update public.payroll_periods set status='draft',row_version=row_version+1,reviewed_by=null where id=p.id;
 cached:=jsonb_build_object('voided',v.id);insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p.company_id,a.id,'payroll.adjustment_voided',v.id,jsonb_build_object('reason',p_reason));perform app_private.finish_command(p.company_id,a.id,'payroll.void_adjustment',p_key,cached);return cached;
end $$;


ALTER FUNCTION "public"."void_payroll_adjustment"("p_adjustment_id" "uuid", "p_reason" "text", "p_key" "uuid") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "app_private"."command_receipts" (
    "company_id" "uuid" NOT NULL,
    "actor_membership_id" "uuid" NOT NULL,
    "command_name" "text" NOT NULL,
    "command_key" "uuid" NOT NULL,
    "payload" "jsonb" NOT NULL,
    "result" "jsonb",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "app_private"."command_receipts" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "app_private"."user_onboarding" (
    "user_id" "uuid" NOT NULL,
    "must_set_password" boolean DEFAULT true NOT NULL,
    "completed_at" timestamp with time zone
);


ALTER TABLE "app_private"."user_onboarding" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."attendance_approvals" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "request_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "decided_by" "uuid" NOT NULL,
    "decision" "text" NOT NULL,
    "reason" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "attendance_approvals_decision_check" CHECK (("decision" = ANY (ARRAY['approved'::"text", 'rejected'::"text"]))),
    CONSTRAINT "attendance_approvals_reason_check" CHECK ((("length"("btrim"("reason")) >= 3) AND ("length"("btrim"("reason")) <= 500)))
);


ALTER TABLE "public"."attendance_approvals" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."attendance_gps_events" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "record_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "actor_id" "uuid" NOT NULL,
    "kind" "text" NOT NULL,
    "occurred_at" timestamp with time zone NOT NULL,
    "latitude" double precision NOT NULL,
    "longitude" double precision NOT NULL,
    "accuracy_m" numeric NOT NULL,
    "workplace_branch_id" "uuid" NOT NULL,
    "workplace_latitude" double precision NOT NULL,
    "workplace_longitude" double precision NOT NULL,
    "workplace_radius_m" numeric NOT NULL,
    "distance_m" numeric NOT NULL,
    "exception_reason" "text",
    CONSTRAINT "attendance_gps_events_accuracy_m_check" CHECK ((("accuracy_m" >= (0)::numeric) AND ("accuracy_m" <= (100000)::numeric))),
    CONSTRAINT "attendance_gps_events_kind_check" CHECK (("kind" = ANY (ARRAY['in'::"text", 'out'::"text"]))),
    CONSTRAINT "attendance_gps_events_latitude_check" CHECK ((("latitude" >= ('-90'::integer)::double precision) AND ("latitude" <= (90)::double precision))),
    CONSTRAINT "attendance_gps_events_longitude_check" CHECK ((("longitude" >= ('-180'::integer)::double precision) AND ("longitude" <= (180)::double precision)))
);


ALTER TABLE "public"."attendance_gps_events" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."attendance_manual_sessions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "record_id" "uuid" NOT NULL,
    "submitted_by" "uuid" NOT NULL,
    "punch_in_at" timestamp with time zone NOT NULL,
    "punch_out_at" timestamp with time zone,
    "closed_at" timestamp with time zone,
    "reason" "text" NOT NULL,
    "request_id" "uuid",
    CONSTRAINT "attendance_manual_sessions_check" CHECK ((("punch_out_at" IS NULL) OR (("punch_out_at" > "punch_in_at") AND ("closed_at" IS NOT NULL) AND ("request_id" IS NOT NULL)))),
    CONSTRAINT "attendance_manual_sessions_check1" CHECK ((("closed_at" IS NULL) OR ("closed_at" >= "punch_in_at"))),
    CONSTRAINT "attendance_manual_sessions_reason_check" CHECK ((("length"("btrim"("reason")) >= 5) AND ("length"("btrim"("reason")) <= 500)))
);


ALTER TABLE "public"."attendance_manual_sessions" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."attendance_policies" (
    "company_id" "uuid" NOT NULL,
    "shift_id" "uuid" NOT NULL,
    "gps_enabled" boolean DEFAULT false NOT NULL,
    "max_accuracy_m" numeric DEFAULT 100 NOT NULL,
    "row_version" bigint DEFAULT 1 NOT NULL,
    "updated_by" "uuid" NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "manual_enabled" boolean DEFAULT false NOT NULL,
    CONSTRAINT "attendance_policies_max_accuracy_m_check" CHECK ((("max_accuracy_m" >= (5)::numeric) AND ("max_accuracy_m" <= (500)::numeric)))
);


ALTER TABLE "public"."attendance_policies" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."attendance_requests" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "record_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "kind" "text" NOT NULL,
    "status" "text" DEFAULT 'pending'::"text" NOT NULL,
    "proposed_status" "text",
    "proposed_in" timestamp with time zone,
    "proposed_out" timestamp with time zone,
    "gps_event_id" "uuid",
    "expected_version" bigint NOT NULL,
    "reason" "text" NOT NULL,
    "submitted_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "decided_at" timestamp with time zone,
    CONSTRAINT "attendance_requests_check" CHECK (((("kind" = 'correction'::"text") AND ("proposed_status" IS NOT NULL) AND ("gps_event_id" IS NULL)) OR (("kind" = 'location_exception'::"text") AND ("proposed_status" IS NULL) AND ("gps_event_id" IS NOT NULL)) OR (("kind" = 'manual_session'::"text") AND ("proposed_status" = 'present'::"text") AND ("proposed_in" IS NOT NULL) AND ("proposed_out" IS NOT NULL) AND ("gps_event_id" IS NULL)))),
    CONSTRAINT "attendance_requests_kind_check" CHECK (("kind" = ANY (ARRAY['correction'::"text", 'location_exception'::"text", 'manual_session'::"text"]))),
    CONSTRAINT "attendance_requests_proposed_status_check" CHECK (("proposed_status" = ANY (ARRAY['present'::"text", 'half_day'::"text", 'absent'::"text"]))),
    CONSTRAINT "attendance_requests_reason_check" CHECK ((("length"("btrim"("reason")) >= 5) AND ("length"("btrim"("reason")) <= 500))),
    CONSTRAINT "attendance_requests_status_check" CHECK (("status" = ANY (ARRAY['pending'::"text", 'approved'::"text", 'rejected'::"text", 'cancelled'::"text"])))
);


ALTER TABLE "public"."attendance_requests" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."attendance_sessions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "record_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "punch_in_at" timestamp with time zone NOT NULL,
    "punch_out_at" timestamp with time zone,
    "closed_at" timestamp with time zone,
    "in_event_id" "uuid" NOT NULL,
    "out_event_id" "uuid",
    CONSTRAINT "attendance_sessions_check" CHECK ((("punch_out_at" IS NULL) OR ("punch_out_at" >= "punch_in_at")))
);


ALTER TABLE "public"."attendance_sessions" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."attendance_shifts" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "name" "text" NOT NULL,
    "expected_minutes" integer NOT NULL,
    "max_session_minutes" integer NOT NULL,
    CONSTRAINT "attendance_shifts_check" CHECK ((("max_session_minutes" >= "expected_minutes") AND ("max_session_minutes" <= 2160))),
    CONSTRAINT "attendance_shifts_expected_minutes_check" CHECK ((("expected_minutes" >= 1) AND ("expected_minutes" <= 1440))),
    CONSTRAINT "attendance_shifts_name_check" CHECK ((("length"("btrim"("name")) >= 2) AND ("length"("btrim"("name")) <= 80)))
);


ALTER TABLE "public"."attendance_shifts" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."attendance_workplaces" (
    "company_id" "uuid" NOT NULL,
    "branch_id" "uuid" NOT NULL,
    "latitude" double precision NOT NULL,
    "longitude" double precision NOT NULL,
    "radius_m" numeric NOT NULL,
    "is_active" boolean DEFAULT true NOT NULL,
    "row_version" bigint DEFAULT 1 NOT NULL,
    "updated_by" "uuid" NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "attendance_workplaces_latitude_check" CHECK ((("latitude" >= ('-90'::integer)::double precision) AND ("latitude" <= (90)::double precision))),
    CONSTRAINT "attendance_workplaces_longitude_check" CHECK ((("longitude" >= ('-180'::integer)::double precision) AND ("longitude" <= (180)::double precision))),
    CONSTRAINT "attendance_workplaces_radius_m_check" CHECK ((("radius_m" >= (20)::numeric) AND ("radius_m" <= (10000)::numeric)))
);


ALTER TABLE "public"."attendance_workplaces" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."audit_events" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "actor_membership_id" "uuid",
    "action" "text" NOT NULL,
    "subject_id" "uuid",
    "details" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."audit_events" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."branches" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "code" "text" NOT NULL,
    "name" "text" NOT NULL,
    "timezone" "text" NOT NULL,
    "address" "text",
    "is_active" boolean DEFAULT true NOT NULL,
    "row_version" bigint DEFAULT 1 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "branches_address_check" CHECK (("length"("address") <= 500)),
    CONSTRAINT "branches_code_check" CHECK (("code" ~ '^[A-Z0-9_-]{1,30}$'::"text")),
    CONSTRAINT "branches_name_check" CHECK ((("length"("btrim"("name")) >= 2) AND ("length"("btrim"("name")) <= 120)))
);


ALTER TABLE "public"."branches" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."companies" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "name" "text" NOT NULL,
    "timezone" "text" NOT NULL,
    "currency_code" "text" NOT NULL,
    "country_code" "text" NOT NULL,
    "is_active" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "companies_country_code_check" CHECK (("country_code" ~ '^[A-Z]{2}$'::"text")),
    CONSTRAINT "companies_currency_code_check" CHECK (("currency_code" ~ '^[A-Z]{3}$'::"text")),
    CONSTRAINT "companies_name_check" CHECK ((("length"("btrim"("name")) >= 2) AND ("length"("btrim"("name")) <= 120)))
);


ALTER TABLE "public"."companies" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."company_holidays" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "holiday_date" "date" NOT NULL,
    "name" "text" NOT NULL,
    "row_version" bigint DEFAULT 1 NOT NULL,
    "created_by" "uuid" NOT NULL,
    CONSTRAINT "company_holidays_name_check" CHECK ((("length"("btrim"("name")) >= 2) AND ("length"("btrim"("name")) <= 120)))
);


ALTER TABLE "public"."company_holidays" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."employee_invitations" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid",
    "email" "text" NOT NULL,
    "role" "text" NOT NULL,
    "status" "text" DEFAULT 'pending'::"text" NOT NULL,
    "delivery_status" "text" DEFAULT 'pending'::"text" NOT NULL,
    "invited_by" "uuid" NOT NULL,
    "accepted_membership_id" "uuid",
    "expires_at" timestamp with time zone DEFAULT ("now"() + '7 days'::interval) NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "accepted_at" timestamp with time zone,
    "delivery_lease_until" timestamp with time zone,
    "delivery_attempts" integer DEFAULT 0 NOT NULL,
    CONSTRAINT "employee_invitations_check" CHECK ((("role" <> 'employee'::"text") OR ("employee_id" IS NOT NULL))),
    CONSTRAINT "employee_invitations_delivery_status_check" CHECK (("delivery_status" = ANY (ARRAY['pending'::"text", 'sent'::"text", 'existing_account'::"text", 'failed'::"text"]))),
    CONSTRAINT "employee_invitations_email_check" CHECK ((("email" = "lower"("btrim"("email"))) AND ("length"("email") <= 254) AND ("email" ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'::"text"))),
    CONSTRAINT "employee_invitations_role_check" CHECK (("role" = ANY (ARRAY['admin'::"text", 'manager'::"text", 'employee'::"text"]))),
    CONSTRAINT "employee_invitations_status_check" CHECK (("status" = ANY (ARRAY['pending'::"text", 'sent'::"text", 'accepted'::"text", 'revoked'::"text", 'failed'::"text"])))
);


ALTER TABLE "public"."employee_invitations" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."employee_private" (
    "employee_id" "uuid" NOT NULL,
    "company_id" "uuid" NOT NULL,
    "email" "text",
    "phone" "text",
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "employee_private_email_check" CHECK ((("email" IS NULL) OR (("length"("email") <= 254) AND ("email" ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'::"text")))),
    CONSTRAINT "employee_private_phone_check" CHECK ((("phone" IS NULL) OR ((("length"("phone") >= 5) AND ("length"("phone") <= 30)) AND ("phone" ~ '^[+0-9 ()-]+$'::"text"))))
);


ALTER TABLE "public"."employee_private" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."leave_accounts" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "policy_id" "uuid" NOT NULL,
    "type_id" "uuid" NOT NULL,
    "cycle_start" "date" NOT NULL,
    "cycle_end" "date" NOT NULL,
    "created_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "leave_accounts_check" CHECK (((EXTRACT("day" FROM "cycle_start") = (1)::numeric) AND ("cycle_end" = ((("cycle_start" + '1 year'::interval) - '1 day'::interval))::"date")))
);


ALTER TABLE "public"."leave_accounts" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."leave_attachments" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "uploaded_by" "uuid" NOT NULL,
    "object_name" "text" NOT NULL,
    "original_name" "text" NOT NULL,
    "content_type" "text" NOT NULL,
    "byte_size" integer NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "leave_attachments_byte_size_check" CHECK ((("byte_size" >= 1) AND ("byte_size" <= 5242880))),
    CONSTRAINT "leave_attachments_content_type_check" CHECK (("content_type" = ANY (ARRAY['application/pdf'::"text", 'image/jpeg'::"text", 'image/png'::"text"]))),
    CONSTRAINT "leave_attachments_original_name_check" CHECK ((("length"("original_name") >= 1) AND ("length"("original_name") <= 160)))
);


ALTER TABLE "public"."leave_attachments" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."leave_decisions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "request_id" "uuid" NOT NULL,
    "step" integer NOT NULL,
    "decision" "text" NOT NULL,
    "actor_id" "uuid" NOT NULL,
    "reason" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "leave_decisions_decision_check" CHECK (("decision" = ANY (ARRAY['approved'::"text", 'rejected'::"text", 'cancelled'::"text", 'override_approved'::"text", 'override_rejected'::"text"]))),
    CONSTRAINT "leave_decisions_reason_check" CHECK ((("length"("btrim"("reason")) >= 3) AND ("length"("btrim"("reason")) <= 1000)))
);


ALTER TABLE "public"."leave_decisions" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."leave_ledger" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "account_id" "uuid" NOT NULL,
    "request_id" "uuid",
    "kind" "text" NOT NULL,
    "balance_delta" numeric(10,2) NOT NULL,
    "reserved_delta" numeric(10,2) NOT NULL,
    "effective_date" "date" NOT NULL,
    "source_key" "text" NOT NULL,
    "reason" "text" NOT NULL,
    "actor_id" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "leave_ledger_kind_check" CHECK (("kind" = ANY (ARRAY['opening'::"text", 'accrual'::"text", 'reservation'::"text", 'consumption'::"text", 'release'::"text", 'reversal'::"text", 'carry_in'::"text", 'carry_out'::"text", 'expiration'::"text", 'adjustment'::"text", 'comp_off'::"text"]))),
    CONSTRAINT "leave_ledger_reason_check" CHECK ((("length"("btrim"("reason")) >= 5) AND ("length"("btrim"("reason")) <= 1000))),
    CONSTRAINT "leave_ledger_source_key_check" CHECK ((("length"("source_key") >= 1) AND ("length"("source_key") <= 160)))
);


ALTER TABLE "public"."leave_ledger" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."leave_policy_versions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "type_id" "uuid" NOT NULL,
    "version" bigint NOT NULL,
    "effective_from" "date" NOT NULL,
    "effective_to" "date" NOT NULL,
    "paid" boolean NOT NULL,
    "balance_required" boolean NOT NULL,
    "allow_negative" boolean NOT NULL,
    "annual_entitlement" numeric(9,2) NOT NULL,
    "accrual_frequency" "text" NOT NULL,
    "carry_forward_limit" numeric(9,2) NOT NULL,
    "maximum_balance" numeric(9,2) NOT NULL,
    "expiry_days" integer,
    "minimum_service_days" integer NOT NULL,
    "minimum_notice_days" integer NOT NULL,
    "document_required" boolean NOT NULL,
    "half_day_allowed" boolean NOT NULL,
    "approval_route" "text" NOT NULL,
    "admin_override_allowed" boolean NOT NULL,
    "count_weekly_offs" boolean NOT NULL,
    "count_holidays" boolean NOT NULL,
    "created_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "leave_policy_versions_accrual_frequency_check" CHECK (("accrual_frequency" = ANY (ARRAY['none'::"text", 'annual'::"text", 'monthly'::"text"]))),
    CONSTRAINT "leave_policy_versions_annual_entitlement_check" CHECK ((("annual_entitlement" >= (0)::numeric) AND ("annual_entitlement" <= (9999)::numeric))),
    CONSTRAINT "leave_policy_versions_approval_route_check" CHECK (("approval_route" = ANY (ARRAY['admin'::"text", 'manager'::"text", 'manager_admin'::"text"]))),
    CONSTRAINT "leave_policy_versions_carry_forward_limit_check" CHECK ((("carry_forward_limit" >= (0)::numeric) AND ("carry_forward_limit" <= (9999)::numeric))),
    CONSTRAINT "leave_policy_versions_check" CHECK (("effective_to" >= "effective_from")),
    CONSTRAINT "leave_policy_versions_check1" CHECK (("balance_required" OR "allow_negative")),
    CONSTRAINT "leave_policy_versions_expiry_days_check" CHECK ((("expiry_days" >= 0) AND ("expiry_days" <= 366))),
    CONSTRAINT "leave_policy_versions_maximum_balance_check" CHECK ((("maximum_balance" >= (0)::numeric) AND ("maximum_balance" <= (9999)::numeric))),
    CONSTRAINT "leave_policy_versions_minimum_notice_days_check" CHECK ((("minimum_notice_days" >= 0) AND ("minimum_notice_days" <= 365))),
    CONSTRAINT "leave_policy_versions_minimum_service_days_check" CHECK ((("minimum_service_days" >= 0) AND ("minimum_service_days" <= 3650)))
);


ALTER TABLE "public"."leave_policy_versions" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."leave_request_days" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "request_id" "uuid" NOT NULL,
    "work_date" "date" NOT NULL,
    "day_part" "text" NOT NULL,
    "units" numeric(3,2) NOT NULL,
    "paid" boolean NOT NULL,
    "state" "text" NOT NULL,
    CONSTRAINT "leave_request_days_day_part_check" CHECK (("day_part" = ANY (ARRAY['full'::"text", 'am'::"text", 'pm'::"text"]))),
    CONSTRAINT "leave_request_days_state_check" CHECK (("state" = ANY (ARRAY['reserved'::"text", 'approved'::"text", 'released'::"text"]))),
    CONSTRAINT "leave_request_days_units_check" CHECK (("units" = ANY (ARRAY[0.5, (1)::numeric])))
);


ALTER TABLE "public"."leave_request_days" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."leave_requests" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "account_id" "uuid" NOT NULL,
    "start_date" "date" NOT NULL,
    "end_date" "date" NOT NULL,
    "day_part" "text" NOT NULL,
    "units" numeric(9,2) NOT NULL,
    "status" "text" DEFAULT 'pending'::"text" NOT NULL,
    "current_step" integer DEFAULT 1 NOT NULL,
    "reason" "text" NOT NULL,
    "attachment_id" "uuid",
    "policy_snapshot" "jsonb" NOT NULL,
    "submitted_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "row_version" bigint DEFAULT 1 NOT NULL,
    CONSTRAINT "leave_requests_check" CHECK ((("end_date" >= "start_date") AND (("end_date" - "start_date") < 366))),
    CONSTRAINT "leave_requests_current_step_check" CHECK (("current_step" = ANY (ARRAY[1, 2]))),
    CONSTRAINT "leave_requests_day_part_check" CHECK (("day_part" = ANY (ARRAY['full'::"text", 'am'::"text", 'pm'::"text"]))),
    CONSTRAINT "leave_requests_reason_check" CHECK ((("length"("btrim"("reason")) >= 5) AND ("length"("btrim"("reason")) <= 1000))),
    CONSTRAINT "leave_requests_status_check" CHECK (("status" = ANY (ARRAY['pending'::"text", 'approved'::"text", 'rejected'::"text", 'cancelled'::"text"]))),
    CONSTRAINT "leave_requests_units_check" CHECK ((("units" > (0)::numeric) AND ("units" <= (366)::numeric)))
);


ALTER TABLE "public"."leave_requests" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."leave_types" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "code" "text" NOT NULL,
    "name" "text" NOT NULL,
    CONSTRAINT "leave_types_code_check" CHECK (("code" ~ '^[A-Z0-9_-]{1,30}$'::"text")),
    CONSTRAINT "leave_types_name_check" CHECK ((("length"("btrim"("name")) >= 2) AND ("length"("btrim"("name")) <= 80)))
);


ALTER TABLE "public"."leave_types" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."manager_assignments" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "manager_membership_id" "uuid" NOT NULL,
    "assigned_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "ended_at" timestamp with time zone,
    "assigned_by" "uuid" NOT NULL,
    CONSTRAINT "manager_assignments_check" CHECK ((("ended_at" IS NULL) OR ("ended_at" >= "assigned_at")))
);


ALTER TABLE "public"."manager_assignments" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."payroll_adjustment_voids" (
    "adjustment_id" "uuid" NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "reason" "text" NOT NULL,
    "created_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "payroll_adjustment_voids_reason_check" CHECK ((("length"("btrim"("reason")) >= 5) AND ("length"("btrim"("reason")) <= 1000)))
);


ALTER TABLE "public"."payroll_adjustment_voids" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."payroll_adjustments" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "period_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "kind" "text" NOT NULL,
    "category" "text" NOT NULL,
    "quantity" numeric(14,4) NOT NULL,
    "unit_rate" numeric(18,4) NOT NULL,
    "reason" "text" NOT NULL,
    "source_item_id" "uuid",
    "created_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "payroll_adjustments_category_check" CHECK (("category" = ANY (ARRAY['bonus'::"text", 'overtime'::"text", 'advance_recovery'::"text", 'expense'::"text", 'fine'::"text", 'adjustment'::"text"]))),
    CONSTRAINT "payroll_adjustments_kind_check" CHECK (("kind" = ANY (ARRAY['earning'::"text", 'deduction'::"text"]))),
    CONSTRAINT "payroll_adjustments_quantity_check" CHECK ((("quantity" > (0)::numeric) AND ("quantity" < (10000000)::numeric))),
    CONSTRAINT "payroll_adjustments_reason_check" CHECK ((("length"("btrim"("reason")) >= 5) AND ("length"("btrim"("reason")) <= 1000))),
    CONSTRAINT "payroll_adjustments_unit_rate_check" CHECK ((("unit_rate" >= (0)::numeric) AND ("unit_rate" < (1000000000)::numeric)))
);


ALTER TABLE "public"."payroll_adjustments" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."payroll_payments" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "item_id" "uuid" NOT NULL,
    "amount" numeric(20,4) NOT NULL,
    "method" "text" NOT NULL,
    "reference" "text" NOT NULL,
    "paid_on" "date" NOT NULL,
    "reverses_id" "uuid",
    "reason" "text" NOT NULL,
    "recorded_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "payroll_payments_amount_check" CHECK (("amount" <> (0)::numeric)),
    CONSTRAINT "payroll_payments_check" CHECK (((("amount" > (0)::numeric) AND ("reverses_id" IS NULL)) OR (("amount" < (0)::numeric) AND ("reverses_id" IS NOT NULL)))),
    CONSTRAINT "payroll_payments_method_check" CHECK (("method" = ANY (ARRAY['bank'::"text", 'cash'::"text", 'cheque'::"text", 'other'::"text"]))),
    CONSTRAINT "payroll_payments_reason_check" CHECK ((("length"("btrim"("reason")) >= 5) AND ("length"("btrim"("reason")) <= 1000))),
    CONSTRAINT "payroll_payments_reference_check" CHECK ((("length"("btrim"("reference")) >= 3) AND ("length"("btrim"("reference")) <= 160)))
);


ALTER TABLE "public"."payroll_payments" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."payroll_payslips" (
    "item_id" "uuid" NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "object_name" "text" NOT NULL,
    "snapshot_hash" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."payroll_payslips" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."payroll_period_employees" (
    "company_id" "uuid" NOT NULL,
    "period_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL
);


ALTER TABLE "public"."payroll_period_employees" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."payroll_periods" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "start_date" "date" NOT NULL,
    "end_date" "date" NOT NULL,
    "policy_id" "uuid" NOT NULL,
    "status" "text" DEFAULT 'draft'::"text" NOT NULL,
    "revision" integer DEFAULT 0 NOT NULL,
    "row_version" bigint DEFAULT 1 NOT NULL,
    "reviewed_by" "uuid",
    "finalized_by" "uuid",
    "finalized_at" timestamp with time zone,
    "created_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "payroll_periods_check" CHECK ((("start_date" = ("date_trunc"('month'::"text", ("start_date")::timestamp with time zone))::"date") AND ("end_date" = (("start_date" + '1 mon -1 days'::interval))::"date"))),
    CONSTRAINT "payroll_periods_status_check" CHECK (("status" = ANY (ARRAY['draft'::"text", 'calculated'::"text", 'review'::"text", 'finalized'::"text"])))
);


ALTER TABLE "public"."payroll_periods" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."payroll_policies" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "version" integer NOT NULL,
    "effective_from" "date" NOT NULL,
    "effective_to" "date" NOT NULL,
    "monthly_divisor" "text" NOT NULL,
    "paid_weekly_offs" boolean NOT NULL,
    "paid_holidays" boolean NOT NULL,
    "daily_hours" numeric(6,4) NOT NULL,
    "currency_scale" integer NOT NULL,
    "rounding" "text" NOT NULL,
    "finalization_enabled" boolean DEFAULT false NOT NULL,
    "statutory_reviewed" boolean DEFAULT false NOT NULL,
    "separate_reviewer" boolean NOT NULL,
    "rules_note" "text" NOT NULL,
    "created_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "payroll_policies_check" CHECK (("effective_to" >= "effective_from")),
    CONSTRAINT "payroll_policies_check1" CHECK ((("monthly_divisor" <> 'working_days'::"text") OR ((NOT "paid_weekly_offs") AND (NOT "paid_holidays")))),
    CONSTRAINT "payroll_policies_check2" CHECK (((NOT "finalization_enabled") OR "statutory_reviewed")),
    CONSTRAINT "payroll_policies_currency_scale_check" CHECK ((("currency_scale" >= 0) AND ("currency_scale" <= 4))),
    CONSTRAINT "payroll_policies_daily_hours_check" CHECK ((("daily_hours" > (0)::numeric) AND ("daily_hours" <= (24)::numeric))),
    CONSTRAINT "payroll_policies_monthly_divisor_check" CHECK (("monthly_divisor" = ANY (ARRAY['calendar_days'::"text", 'working_days'::"text"]))),
    CONSTRAINT "payroll_policies_rounding_check" CHECK (("rounding" = 'half_up'::"text")),
    CONSTRAINT "payroll_policies_rules_note_check" CHECK ((("length"("btrim"("rules_note")) >= 20) AND ("length"("btrim"("rules_note")) <= 2000)))
);


ALTER TABLE "public"."payroll_policies" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."payroll_reviews" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "period_id" "uuid" NOT NULL,
    "revision" integer NOT NULL,
    "kind" "text" NOT NULL,
    "actor_id" "uuid" NOT NULL,
    "reason" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "payroll_reviews_kind_check" CHECK (("kind" = ANY (ARRAY['review'::"text", 'finalize'::"text"]))),
    CONSTRAINT "payroll_reviews_reason_check" CHECK ((("length"("btrim"("reason")) >= 5) AND ("length"("btrim"("reason")) <= 1000)))
);


ALTER TABLE "public"."payroll_reviews" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."salary_agreement_components" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "agreement_id" "uuid" NOT NULL,
    "component_id" "uuid" NOT NULL,
    "calculation" "text" NOT NULL,
    "amount" numeric(18,4) NOT NULL,
    CONSTRAINT "salary_agreement_components_amount_check" CHECK ((("amount" >= (0)::numeric) AND ("amount" < (1000000000)::numeric))),
    CONSTRAINT "salary_agreement_components_calculation_check" CHECK (("calculation" = ANY (ARRAY['paid_prorated'::"text", 'calendar_prorated'::"text", 'percent_base'::"text"])))
);


ALTER TABLE "public"."salary_agreement_components" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."salary_agreements" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "effective_from" "date" NOT NULL,
    "effective_to" "date" NOT NULL,
    "pay_basis" "text" NOT NULL,
    "base_rate" numeric(18,4) NOT NULL,
    "currency" "text" NOT NULL,
    "reason" "text" NOT NULL,
    "created_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "salary_agreements_base_rate_check" CHECK ((("base_rate" >= (0)::numeric) AND ("base_rate" < (1000000000)::numeric))),
    CONSTRAINT "salary_agreements_check" CHECK (("effective_to" >= "effective_from")),
    CONSTRAINT "salary_agreements_pay_basis_check" CHECK (("pay_basis" = ANY (ARRAY['monthly'::"text", 'daily'::"text", 'hourly'::"text"]))),
    CONSTRAINT "salary_agreements_reason_check" CHECK ((("length"("btrim"("reason")) >= 5) AND ("length"("btrim"("reason")) <= 1000)))
);


ALTER TABLE "public"."salary_agreements" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."salary_components" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "code" "text" NOT NULL,
    "name" "text" NOT NULL,
    "kind" "text" NOT NULL,
    "created_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "salary_components_code_check" CHECK (("code" ~ '^[A-Z0-9_]{2,40}$'::"text")),
    CONSTRAINT "salary_components_kind_check" CHECK (("kind" = ANY (ARRAY['earning'::"text", 'deduction'::"text"]))),
    CONSTRAINT "salary_components_name_check" CHECK ((("length"("btrim"("name")) >= 2) AND ("length"("btrim"("name")) <= 100)))
);


ALTER TABLE "public"."salary_components" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."work_calendars" (
    "company_id" "uuid" NOT NULL,
    "weekly_offs" integer[] NOT NULL,
    "row_version" bigint DEFAULT 1 NOT NULL,
    "updated_by" "uuid" NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "work_calendars_weekly_offs_check" CHECK ((("weekly_offs" <@ ARRAY[0, 1, 2, 3, 4, 5, 6]) AND ("cardinality"("weekly_offs") < 7)))
);


ALTER TABLE "public"."work_calendars" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."workforce_period_locks" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "company_id" "uuid" NOT NULL,
    "employee_id" "uuid" NOT NULL,
    "start_date" "date" NOT NULL,
    "end_date" "date" NOT NULL,
    "source_id" "uuid" NOT NULL,
    "created_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "workforce_period_locks_check" CHECK (("end_date" >= "start_date"))
);


ALTER TABLE "public"."workforce_period_locks" OWNER TO "postgres";


ALTER TABLE ONLY "app_private"."command_receipts"
    ADD CONSTRAINT "command_receipts_pkey" PRIMARY KEY ("company_id", "actor_membership_id", "command_name", "command_key");



ALTER TABLE ONLY "app_private"."user_onboarding"
    ADD CONSTRAINT "user_onboarding_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."attendance_approvals"
    ADD CONSTRAINT "attendance_approvals_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."attendance_approvals"
    ADD CONSTRAINT "attendance_approvals_request_id_key" UNIQUE ("request_id");



ALTER TABLE ONLY "public"."attendance_gps_events"
    ADD CONSTRAINT "attendance_gps_events_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."attendance_gps_events"
    ADD CONSTRAINT "attendance_gps_events_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."attendance_manual_sessions"
    ADD CONSTRAINT "attendance_manual_sessions_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."attendance_manual_sessions"
    ADD CONSTRAINT "attendance_manual_sessions_record_id_key" UNIQUE ("record_id");



ALTER TABLE ONLY "public"."attendance_manual_sessions"
    ADD CONSTRAINT "attendance_manual_sessions_request_id_key" UNIQUE ("request_id");



ALTER TABLE ONLY "public"."attendance_policies"
    ADD CONSTRAINT "attendance_policies_pkey" PRIMARY KEY ("company_id");



ALTER TABLE ONLY "public"."attendance_records"
    ADD CONSTRAINT "attendance_records_company_id_employee_id_work_date_key" UNIQUE ("company_id", "employee_id", "work_date");



ALTER TABLE ONLY "public"."attendance_records"
    ADD CONSTRAINT "attendance_records_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."attendance_records"
    ADD CONSTRAINT "attendance_records_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."attendance_requests"
    ADD CONSTRAINT "attendance_requests_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."attendance_requests"
    ADD CONSTRAINT "attendance_requests_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."attendance_sessions"
    ADD CONSTRAINT "attendance_sessions_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."attendance_sessions"
    ADD CONSTRAINT "attendance_sessions_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."attendance_sessions"
    ADD CONSTRAINT "attendance_sessions_record_id_key" UNIQUE ("record_id");



ALTER TABLE ONLY "public"."attendance_shifts"
    ADD CONSTRAINT "attendance_shifts_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."attendance_shifts"
    ADD CONSTRAINT "attendance_shifts_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."attendance_workplaces"
    ADD CONSTRAINT "attendance_workplaces_pkey" PRIMARY KEY ("company_id", "branch_id");



ALTER TABLE ONLY "public"."audit_events"
    ADD CONSTRAINT "audit_events_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."branches"
    ADD CONSTRAINT "branches_company_id_code_key" UNIQUE ("company_id", "code");



ALTER TABLE ONLY "public"."branches"
    ADD CONSTRAINT "branches_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."branches"
    ADD CONSTRAINT "branches_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."companies"
    ADD CONSTRAINT "companies_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."company_holidays"
    ADD CONSTRAINT "company_holidays_company_id_holiday_date_key" UNIQUE ("company_id", "holiday_date");



ALTER TABLE ONLY "public"."company_holidays"
    ADD CONSTRAINT "company_holidays_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."company_holidays"
    ADD CONSTRAINT "company_holidays_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."company_memberships"
    ADD CONSTRAINT "company_memberships_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."company_memberships"
    ADD CONSTRAINT "company_memberships_company_id_user_id_key" UNIQUE ("company_id", "user_id");



ALTER TABLE ONLY "public"."company_memberships"
    ADD CONSTRAINT "company_memberships_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."employee_invitations"
    ADD CONSTRAINT "employee_invitations_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."employee_private"
    ADD CONSTRAINT "employee_private_pkey" PRIMARY KEY ("employee_id");



ALTER TABLE ONLY "public"."employees"
    ADD CONSTRAINT "employees_company_id_employee_code_key" UNIQUE ("company_id", "employee_code");



ALTER TABLE ONLY "public"."employees"
    ADD CONSTRAINT "employees_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."employees"
    ADD CONSTRAINT "employees_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."leave_accounts"
    ADD CONSTRAINT "leave_accounts_company_id_employee_id_type_id_cycle_start_key" UNIQUE ("company_id", "employee_id", "type_id", "cycle_start");



ALTER TABLE ONLY "public"."leave_accounts"
    ADD CONSTRAINT "leave_accounts_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."leave_accounts"
    ADD CONSTRAINT "leave_accounts_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."leave_attachments"
    ADD CONSTRAINT "leave_attachments_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."leave_attachments"
    ADD CONSTRAINT "leave_attachments_object_name_key" UNIQUE ("object_name");



ALTER TABLE ONLY "public"."leave_attachments"
    ADD CONSTRAINT "leave_attachments_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."leave_decisions"
    ADD CONSTRAINT "leave_decisions_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."leave_ledger"
    ADD CONSTRAINT "leave_ledger_account_id_source_key_key" UNIQUE ("account_id", "source_key");



ALTER TABLE ONLY "public"."leave_ledger"
    ADD CONSTRAINT "leave_ledger_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."leave_policy_versions"
    ADD CONSTRAINT "leave_policy_versions_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."leave_policy_versions"
    ADD CONSTRAINT "leave_policy_versions_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."leave_policy_versions"
    ADD CONSTRAINT "leave_policy_versions_type_id_version_key" UNIQUE ("type_id", "version");



ALTER TABLE ONLY "public"."leave_request_days"
    ADD CONSTRAINT "leave_request_days_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."leave_request_days"
    ADD CONSTRAINT "leave_request_days_request_id_work_date_key" UNIQUE ("request_id", "work_date");



ALTER TABLE ONLY "public"."leave_requests"
    ADD CONSTRAINT "leave_requests_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."leave_requests"
    ADD CONSTRAINT "leave_requests_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."leave_types"
    ADD CONSTRAINT "leave_types_company_id_code_key" UNIQUE ("company_id", "code");



ALTER TABLE ONLY "public"."leave_types"
    ADD CONSTRAINT "leave_types_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."leave_types"
    ADD CONSTRAINT "leave_types_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."manager_assignments"
    ADD CONSTRAINT "manager_assignments_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."payroll_adjustment_voids"
    ADD CONSTRAINT "payroll_adjustment_voids_pkey" PRIMARY KEY ("adjustment_id");



ALTER TABLE ONLY "public"."payroll_adjustments"
    ADD CONSTRAINT "payroll_adjustments_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."payroll_adjustments"
    ADD CONSTRAINT "payroll_adjustments_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."payroll_items"
    ADD CONSTRAINT "payroll_items_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."payroll_items"
    ADD CONSTRAINT "payroll_items_period_id_employee_id_revision_key" UNIQUE ("period_id", "employee_id", "revision");



ALTER TABLE ONLY "public"."payroll_items"
    ADD CONSTRAINT "payroll_items_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."payroll_payments"
    ADD CONSTRAINT "payroll_payments_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."payroll_payments"
    ADD CONSTRAINT "payroll_payments_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."payroll_payments"
    ADD CONSTRAINT "payroll_payments_reverses_id_key" UNIQUE ("reverses_id");



ALTER TABLE ONLY "public"."payroll_payslips"
    ADD CONSTRAINT "payroll_payslips_object_name_key" UNIQUE ("object_name");



ALTER TABLE ONLY "public"."payroll_payslips"
    ADD CONSTRAINT "payroll_payslips_pkey" PRIMARY KEY ("item_id");



ALTER TABLE ONLY "public"."payroll_period_employees"
    ADD CONSTRAINT "payroll_period_employees_pkey" PRIMARY KEY ("period_id", "employee_id");



ALTER TABLE ONLY "public"."payroll_periods"
    ADD CONSTRAINT "payroll_periods_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."payroll_periods"
    ADD CONSTRAINT "payroll_periods_company_id_start_date_key" UNIQUE ("company_id", "start_date");



ALTER TABLE ONLY "public"."payroll_periods"
    ADD CONSTRAINT "payroll_periods_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."payroll_policies"
    ADD CONSTRAINT "payroll_policies_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."payroll_policies"
    ADD CONSTRAINT "payroll_policies_company_id_version_key" UNIQUE ("company_id", "version");



ALTER TABLE ONLY "public"."payroll_policies"
    ADD CONSTRAINT "payroll_policies_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."payroll_reviews"
    ADD CONSTRAINT "payroll_reviews_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."salary_agreement_components"
    ADD CONSTRAINT "salary_agreement_components_agreement_id_component_id_key" UNIQUE ("agreement_id", "component_id");



ALTER TABLE ONLY "public"."salary_agreement_components"
    ADD CONSTRAINT "salary_agreement_components_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."salary_agreements"
    ADD CONSTRAINT "salary_agreements_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."salary_agreements"
    ADD CONSTRAINT "salary_agreements_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."salary_components"
    ADD CONSTRAINT "salary_components_company_id_code_key" UNIQUE ("company_id", "code");



ALTER TABLE ONLY "public"."salary_components"
    ADD CONSTRAINT "salary_components_company_id_id_key" UNIQUE ("company_id", "id");



ALTER TABLE ONLY "public"."salary_components"
    ADD CONSTRAINT "salary_components_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."work_calendars"
    ADD CONSTRAINT "work_calendars_pkey" PRIMARY KEY ("company_id");



ALTER TABLE ONLY "public"."workforce_period_locks"
    ADD CONSTRAINT "workforce_period_locks_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."workforce_period_locks"
    ADD CONSTRAINT "workforce_period_locks_source_id_employee_id_key" UNIQUE ("source_id", "employee_id");



CREATE INDEX "attendance_company_day" ON "public"."attendance_records" USING "btree" ("company_id", "work_date", "employee_id");



CREATE UNIQUE INDEX "attendance_one_open_manual_session" ON "public"."attendance_manual_sessions" USING "btree" ("company_id", "employee_id") WHERE ("closed_at" IS NULL);



CREATE UNIQUE INDEX "attendance_one_open_session" ON "public"."attendance_sessions" USING "btree" ("company_id", "employee_id") WHERE ("closed_at" IS NULL);



CREATE UNIQUE INDEX "attendance_one_pending_request" ON "public"."attendance_requests" USING "btree" ("record_id") WHERE ("status" = 'pending'::"text");



CREATE INDEX "attendance_request_queue" ON "public"."attendance_requests" USING "btree" ("company_id", "status", "created_at");



CREATE INDEX "audit_company_created" ON "public"."audit_events" USING "btree" ("company_id", "created_at" DESC);



CREATE UNIQUE INDEX "employee_active_membership" ON "public"."employees" USING "btree" ("company_id", "membership_id") WHERE (("status" = 'active'::"text") AND ("membership_id" IS NOT NULL));



CREATE INDEX "employee_company_name" ON "public"."employees" USING "btree" ("company_id", "full_name", "id");



CREATE INDEX "employee_company_status" ON "public"."employees" USING "btree" ("company_id", "status", "branch_id");



CREATE INDEX "employee_membership" ON "public"."employees" USING "btree" ("company_id", "membership_id");



CREATE UNIQUE INDEX "invitation_pending_email" ON "public"."employee_invitations" USING "btree" ("company_id", "email") WHERE ("status" = ANY (ARRAY['pending'::"text", 'sent'::"text"]));



CREATE UNIQUE INDEX "invitation_pending_employee" ON "public"."employee_invitations" USING "btree" ("company_id", "employee_id") WHERE (("status" = ANY (ARRAY['pending'::"text", 'sent'::"text"])) AND ("employee_id" IS NOT NULL));



CREATE INDEX "invitation_verified_email" ON "public"."employee_invitations" USING "btree" ("email", "status", "expires_at");



CREATE INDEX "leave_balance_account" ON "public"."leave_ledger" USING "btree" ("account_id", "effective_date");



CREATE INDEX "leave_day_scope" ON "public"."leave_request_days" USING "btree" ("company_id", "employee_id", "work_date", "state");



CREATE UNIQUE INDEX "leave_document_once" ON "public"."leave_requests" USING "btree" ("attachment_id") WHERE ("attachment_id" IS NOT NULL);



CREATE UNIQUE INDEX "leave_one_segment" ON "public"."leave_request_days" USING "btree" ("company_id", "employee_id", "work_date", "day_part") WHERE ("state" = ANY (ARRAY['reserved'::"text", 'approved'::"text"]));



CREATE INDEX "leave_request_scope" ON "public"."leave_requests" USING "btree" ("company_id", "employee_id", "status", "start_date");



CREATE INDEX "manager_scope_lookup" ON "public"."manager_assignments" USING "btree" ("company_id", "manager_membership_id", "employee_id") WHERE ("ended_at" IS NULL);



CREATE INDEX "membership_identity" ON "public"."company_memberships" USING "btree" ("user_id", "company_id", "status");



CREATE UNIQUE INDEX "one_current_manager" ON "public"."manager_assignments" USING "btree" ("company_id", "employee_id") WHERE ("ended_at" IS NULL);



CREATE UNIQUE INDEX "payroll_unique_payment_reference" ON "public"."payroll_payments" USING "btree" ("company_id", "item_id", "reference") WHERE ("reverses_id" IS NULL);



CREATE OR REPLACE TRIGGER "attendance_decision_immutable" BEFORE DELETE OR UPDATE ON "public"."attendance_approvals" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "attendance_evidence_immutable" BEFORE DELETE OR UPDATE ON "public"."attendance_gps_events" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "audit_immutable" BEFORE DELETE OR UPDATE ON "public"."audit_events" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "branch_timezone" BEFORE INSERT OR UPDATE ON "public"."branches" FOR EACH ROW EXECUTE FUNCTION "app_private"."validate_timezone"();



CREATE OR REPLACE TRIGGER "company_timezone" BEFORE INSERT OR UPDATE ON "public"."companies" FOR EACH ROW EXECUTE FUNCTION "app_private"."validate_timezone"();



CREATE OR REPLACE TRIGGER "leave_day_evidence" BEFORE DELETE OR UPDATE ON "public"."leave_request_days" FOR EACH ROW EXECUTE FUNCTION "app_private"."protect_leave_day"();



CREATE OR REPLACE TRIGGER "leave_request_evidence" BEFORE DELETE OR UPDATE ON "public"."leave_requests" FOR EACH ROW EXECUTE FUNCTION "app_private"."protect_leave_request"();



CREATE OR REPLACE TRIGGER "manual_evidence_preserved" BEFORE DELETE OR UPDATE ON "public"."attendance_manual_sessions" FOR EACH ROW EXECUTE FUNCTION "app_private"."protect_manual_session"();



CREATE OR REPLACE TRIGGER "payroll_retained" BEFORE DELETE OR UPDATE ON "public"."payroll_periods" FOR EACH ROW EXECUTE FUNCTION "app_private"."protect_payroll_period"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."leave_accounts" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."leave_attachments" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."leave_decisions" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."leave_ledger" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."leave_policy_versions" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."payroll_adjustment_voids" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."payroll_adjustments" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."payroll_items" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."payroll_payments" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."payroll_payslips" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."payroll_period_employees" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."payroll_policies" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."payroll_reviews" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."salary_agreement_components" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."salary_agreements" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."salary_components" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "retained_history" BEFORE DELETE OR UPDATE ON "public"."workforce_period_locks" FOR EACH ROW EXECUTE FUNCTION "app_private"."prevent_audit_mutation"();



CREATE OR REPLACE TRIGGER "workforce_effective_attendance_guard" BEFORE INSERT OR UPDATE ON "public"."attendance_records" FOR EACH ROW EXECUTE FUNCTION "app_private"."protect_work_day"();



ALTER TABLE ONLY "app_private"."command_receipts"
    ADD CONSTRAINT "command_receipts_company_id_actor_membership_id_fkey" FOREIGN KEY ("company_id", "actor_membership_id") REFERENCES "public"."company_memberships"("company_id", "id") ON DELETE RESTRICT;



ALTER TABLE ONLY "app_private"."command_receipts"
    ADD CONSTRAINT "command_receipts_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "app_private"."user_onboarding"
    ADD CONSTRAINT "user_onboarding_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."attendance_approvals"
    ADD CONSTRAINT "attendance_approvals_company_id_decided_by_fkey" FOREIGN KEY ("company_id", "decided_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_approvals"
    ADD CONSTRAINT "attendance_approvals_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_approvals"
    ADD CONSTRAINT "attendance_approvals_company_id_request_id_fkey" FOREIGN KEY ("company_id", "request_id") REFERENCES "public"."attendance_requests"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_gps_events"
    ADD CONSTRAINT "attendance_gps_events_company_id_actor_id_fkey" FOREIGN KEY ("company_id", "actor_id") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_gps_events"
    ADD CONSTRAINT "attendance_gps_events_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_gps_events"
    ADD CONSTRAINT "attendance_gps_events_company_id_record_id_fkey" FOREIGN KEY ("company_id", "record_id") REFERENCES "public"."attendance_records"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_gps_events"
    ADD CONSTRAINT "attendance_gps_events_company_id_workplace_branch_id_fkey" FOREIGN KEY ("company_id", "workplace_branch_id") REFERENCES "public"."branches"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_manual_sessions"
    ADD CONSTRAINT "attendance_manual_sessions_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_manual_sessions"
    ADD CONSTRAINT "attendance_manual_sessions_company_id_record_id_fkey" FOREIGN KEY ("company_id", "record_id") REFERENCES "public"."attendance_records"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_manual_sessions"
    ADD CONSTRAINT "attendance_manual_sessions_company_id_request_id_fkey" FOREIGN KEY ("company_id", "request_id") REFERENCES "public"."attendance_requests"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_manual_sessions"
    ADD CONSTRAINT "attendance_manual_sessions_company_id_submitted_by_fkey" FOREIGN KEY ("company_id", "submitted_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_policies"
    ADD CONSTRAINT "attendance_policies_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."attendance_policies"
    ADD CONSTRAINT "attendance_policies_company_id_shift_id_fkey" FOREIGN KEY ("company_id", "shift_id") REFERENCES "public"."attendance_shifts"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_policies"
    ADD CONSTRAINT "attendance_policies_company_id_updated_by_fkey" FOREIGN KEY ("company_id", "updated_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_records"
    ADD CONSTRAINT "attendance_records_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_records"
    ADD CONSTRAINT "attendance_records_company_id_updated_by_fkey" FOREIGN KEY ("company_id", "updated_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_requests"
    ADD CONSTRAINT "attendance_requests_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_requests"
    ADD CONSTRAINT "attendance_requests_company_id_gps_event_id_fkey" FOREIGN KEY ("company_id", "gps_event_id") REFERENCES "public"."attendance_gps_events"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_requests"
    ADD CONSTRAINT "attendance_requests_company_id_record_id_fkey" FOREIGN KEY ("company_id", "record_id") REFERENCES "public"."attendance_records"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_requests"
    ADD CONSTRAINT "attendance_requests_company_id_submitted_by_fkey" FOREIGN KEY ("company_id", "submitted_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_sessions"
    ADD CONSTRAINT "attendance_sessions_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_sessions"
    ADD CONSTRAINT "attendance_sessions_company_id_in_event_id_fkey" FOREIGN KEY ("company_id", "in_event_id") REFERENCES "public"."attendance_gps_events"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_sessions"
    ADD CONSTRAINT "attendance_sessions_company_id_out_event_id_fkey" FOREIGN KEY ("company_id", "out_event_id") REFERENCES "public"."attendance_gps_events"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_sessions"
    ADD CONSTRAINT "attendance_sessions_company_id_record_id_fkey" FOREIGN KEY ("company_id", "record_id") REFERENCES "public"."attendance_records"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_shifts"
    ADD CONSTRAINT "attendance_shifts_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."attendance_workplaces"
    ADD CONSTRAINT "attendance_workplaces_company_id_branch_id_fkey" FOREIGN KEY ("company_id", "branch_id") REFERENCES "public"."branches"("company_id", "id");



ALTER TABLE ONLY "public"."attendance_workplaces"
    ADD CONSTRAINT "attendance_workplaces_company_id_updated_by_fkey" FOREIGN KEY ("company_id", "updated_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."audit_events"
    ADD CONSTRAINT "audit_events_company_id_actor_membership_id_fkey" FOREIGN KEY ("company_id", "actor_membership_id") REFERENCES "public"."company_memberships"("company_id", "id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."audit_events"
    ADD CONSTRAINT "audit_events_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."branches"
    ADD CONSTRAINT "branches_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."company_holidays"
    ADD CONSTRAINT "company_holidays_company_id_created_by_fkey" FOREIGN KEY ("company_id", "created_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."company_holidays"
    ADD CONSTRAINT "company_holidays_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id");



ALTER TABLE ONLY "public"."company_memberships"
    ADD CONSTRAINT "company_memberships_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."company_memberships"
    ADD CONSTRAINT "company_memberships_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."employee_invitations"
    ADD CONSTRAINT "employee_invitations_company_id_accepted_membership_id_fkey" FOREIGN KEY ("company_id", "accepted_membership_id") REFERENCES "public"."company_memberships"("company_id", "id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."employee_invitations"
    ADD CONSTRAINT "employee_invitations_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."employee_invitations"
    ADD CONSTRAINT "employee_invitations_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."employee_invitations"
    ADD CONSTRAINT "employee_invitations_company_id_invited_by_fkey" FOREIGN KEY ("company_id", "invited_by") REFERENCES "public"."company_memberships"("company_id", "id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."employee_private"
    ADD CONSTRAINT "employee_private_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."employees"
    ADD CONSTRAINT "employees_company_id_branch_id_fkey" FOREIGN KEY ("company_id", "branch_id") REFERENCES "public"."branches"("company_id", "id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."employees"
    ADD CONSTRAINT "employees_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."employees"
    ADD CONSTRAINT "employees_company_id_membership_id_fkey" FOREIGN KEY ("company_id", "membership_id") REFERENCES "public"."company_memberships"("company_id", "id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."leave_accounts"
    ADD CONSTRAINT "leave_accounts_company_id_created_by_fkey" FOREIGN KEY ("company_id", "created_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."leave_accounts"
    ADD CONSTRAINT "leave_accounts_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."leave_accounts"
    ADD CONSTRAINT "leave_accounts_company_id_policy_id_fkey" FOREIGN KEY ("company_id", "policy_id") REFERENCES "public"."leave_policy_versions"("company_id", "id");



ALTER TABLE ONLY "public"."leave_accounts"
    ADD CONSTRAINT "leave_accounts_company_id_type_id_fkey" FOREIGN KEY ("company_id", "type_id") REFERENCES "public"."leave_types"("company_id", "id");



ALTER TABLE ONLY "public"."leave_attachments"
    ADD CONSTRAINT "leave_attachments_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."leave_attachments"
    ADD CONSTRAINT "leave_attachments_company_id_uploaded_by_fkey" FOREIGN KEY ("company_id", "uploaded_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."leave_decisions"
    ADD CONSTRAINT "leave_decisions_company_id_actor_id_fkey" FOREIGN KEY ("company_id", "actor_id") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."leave_decisions"
    ADD CONSTRAINT "leave_decisions_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."leave_decisions"
    ADD CONSTRAINT "leave_decisions_company_id_request_id_fkey" FOREIGN KEY ("company_id", "request_id") REFERENCES "public"."leave_requests"("company_id", "id");



ALTER TABLE ONLY "public"."leave_ledger"
    ADD CONSTRAINT "leave_ledger_company_id_account_id_fkey" FOREIGN KEY ("company_id", "account_id") REFERENCES "public"."leave_accounts"("company_id", "id");



ALTER TABLE ONLY "public"."leave_ledger"
    ADD CONSTRAINT "leave_ledger_company_id_actor_id_fkey" FOREIGN KEY ("company_id", "actor_id") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."leave_ledger"
    ADD CONSTRAINT "leave_ledger_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."leave_ledger"
    ADD CONSTRAINT "leave_ledger_company_id_request_id_fkey" FOREIGN KEY ("company_id", "request_id") REFERENCES "public"."leave_requests"("company_id", "id");



ALTER TABLE ONLY "public"."leave_policy_versions"
    ADD CONSTRAINT "leave_policy_versions_company_id_created_by_fkey" FOREIGN KEY ("company_id", "created_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."leave_policy_versions"
    ADD CONSTRAINT "leave_policy_versions_company_id_type_id_fkey" FOREIGN KEY ("company_id", "type_id") REFERENCES "public"."leave_types"("company_id", "id");



ALTER TABLE ONLY "public"."leave_request_days"
    ADD CONSTRAINT "leave_request_days_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."leave_request_days"
    ADD CONSTRAINT "leave_request_days_company_id_request_id_fkey" FOREIGN KEY ("company_id", "request_id") REFERENCES "public"."leave_requests"("company_id", "id");



ALTER TABLE ONLY "public"."leave_requests"
    ADD CONSTRAINT "leave_requests_company_id_account_id_fkey" FOREIGN KEY ("company_id", "account_id") REFERENCES "public"."leave_accounts"("company_id", "id");



ALTER TABLE ONLY "public"."leave_requests"
    ADD CONSTRAINT "leave_requests_company_id_attachment_id_fkey" FOREIGN KEY ("company_id", "attachment_id") REFERENCES "public"."leave_attachments"("company_id", "id");



ALTER TABLE ONLY "public"."leave_requests"
    ADD CONSTRAINT "leave_requests_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."leave_requests"
    ADD CONSTRAINT "leave_requests_company_id_submitted_by_fkey" FOREIGN KEY ("company_id", "submitted_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."leave_types"
    ADD CONSTRAINT "leave_types_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id");



ALTER TABLE ONLY "public"."manager_assignments"
    ADD CONSTRAINT "manager_assignments_company_id_assigned_by_fkey" FOREIGN KEY ("company_id", "assigned_by") REFERENCES "public"."company_memberships"("company_id", "id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."manager_assignments"
    ADD CONSTRAINT "manager_assignments_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."manager_assignments"
    ADD CONSTRAINT "manager_assignments_company_id_manager_membership_id_fkey" FOREIGN KEY ("company_id", "manager_membership_id") REFERENCES "public"."company_memberships"("company_id", "id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."payroll_adjustment_voids"
    ADD CONSTRAINT "payroll_adjustment_voids_company_id_adjustment_id_fkey" FOREIGN KEY ("company_id", "adjustment_id") REFERENCES "public"."payroll_adjustments"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_adjustment_voids"
    ADD CONSTRAINT "payroll_adjustment_voids_company_id_created_by_fkey" FOREIGN KEY ("company_id", "created_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_adjustment_voids"
    ADD CONSTRAINT "payroll_adjustment_voids_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_adjustments"
    ADD CONSTRAINT "payroll_adjustments_company_id_created_by_fkey" FOREIGN KEY ("company_id", "created_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_adjustments"
    ADD CONSTRAINT "payroll_adjustments_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_adjustments"
    ADD CONSTRAINT "payroll_adjustments_company_id_period_id_fkey" FOREIGN KEY ("company_id", "period_id") REFERENCES "public"."payroll_periods"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_adjustments"
    ADD CONSTRAINT "payroll_adjustments_company_id_source_item_id_fkey" FOREIGN KEY ("company_id", "source_item_id") REFERENCES "public"."payroll_items"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_adjustments"
    ADD CONSTRAINT "payroll_adjustments_period_id_employee_id_fkey" FOREIGN KEY ("period_id", "employee_id") REFERENCES "public"."payroll_period_employees"("period_id", "employee_id");



ALTER TABLE ONLY "public"."payroll_items"
    ADD CONSTRAINT "payroll_items_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_items"
    ADD CONSTRAINT "payroll_items_company_id_period_id_fkey" FOREIGN KEY ("company_id", "period_id") REFERENCES "public"."payroll_periods"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_payments"
    ADD CONSTRAINT "payroll_payments_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_payments"
    ADD CONSTRAINT "payroll_payments_company_id_item_id_fkey" FOREIGN KEY ("company_id", "item_id") REFERENCES "public"."payroll_items"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_payments"
    ADD CONSTRAINT "payroll_payments_company_id_recorded_by_fkey" FOREIGN KEY ("company_id", "recorded_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_payments"
    ADD CONSTRAINT "payroll_payments_company_id_reverses_id_fkey" FOREIGN KEY ("company_id", "reverses_id") REFERENCES "public"."payroll_payments"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_payslips"
    ADD CONSTRAINT "payroll_payslips_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_payslips"
    ADD CONSTRAINT "payroll_payslips_company_id_item_id_fkey" FOREIGN KEY ("company_id", "item_id") REFERENCES "public"."payroll_items"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_period_employees"
    ADD CONSTRAINT "payroll_period_employees_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_period_employees"
    ADD CONSTRAINT "payroll_period_employees_company_id_period_id_fkey" FOREIGN KEY ("company_id", "period_id") REFERENCES "public"."payroll_periods"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_periods"
    ADD CONSTRAINT "payroll_periods_company_id_created_by_fkey" FOREIGN KEY ("company_id", "created_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_periods"
    ADD CONSTRAINT "payroll_periods_company_id_finalized_by_fkey" FOREIGN KEY ("company_id", "finalized_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_periods"
    ADD CONSTRAINT "payroll_periods_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id");



ALTER TABLE ONLY "public"."payroll_periods"
    ADD CONSTRAINT "payroll_periods_company_id_policy_id_fkey" FOREIGN KEY ("company_id", "policy_id") REFERENCES "public"."payroll_policies"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_periods"
    ADD CONSTRAINT "payroll_periods_company_id_reviewed_by_fkey" FOREIGN KEY ("company_id", "reviewed_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_policies"
    ADD CONSTRAINT "payroll_policies_company_id_created_by_fkey" FOREIGN KEY ("company_id", "created_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_policies"
    ADD CONSTRAINT "payroll_policies_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id");



ALTER TABLE ONLY "public"."payroll_reviews"
    ADD CONSTRAINT "payroll_reviews_company_id_actor_id_fkey" FOREIGN KEY ("company_id", "actor_id") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."payroll_reviews"
    ADD CONSTRAINT "payroll_reviews_company_id_period_id_fkey" FOREIGN KEY ("company_id", "period_id") REFERENCES "public"."payroll_periods"("company_id", "id");



ALTER TABLE ONLY "public"."salary_agreement_components"
    ADD CONSTRAINT "salary_agreement_components_company_id_agreement_id_fkey" FOREIGN KEY ("company_id", "agreement_id") REFERENCES "public"."salary_agreements"("company_id", "id");



ALTER TABLE ONLY "public"."salary_agreement_components"
    ADD CONSTRAINT "salary_agreement_components_company_id_component_id_fkey" FOREIGN KEY ("company_id", "component_id") REFERENCES "public"."salary_components"("company_id", "id");



ALTER TABLE ONLY "public"."salary_agreement_components"
    ADD CONSTRAINT "salary_agreement_components_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."salary_agreements"
    ADD CONSTRAINT "salary_agreements_company_id_created_by_fkey" FOREIGN KEY ("company_id", "created_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."salary_agreements"
    ADD CONSTRAINT "salary_agreements_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE ONLY "public"."salary_components"
    ADD CONSTRAINT "salary_components_company_id_created_by_fkey" FOREIGN KEY ("company_id", "created_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."salary_components"
    ADD CONSTRAINT "salary_components_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id");



ALTER TABLE ONLY "public"."work_calendars"
    ADD CONSTRAINT "work_calendars_company_id_fkey" FOREIGN KEY ("company_id") REFERENCES "public"."companies"("id");



ALTER TABLE ONLY "public"."work_calendars"
    ADD CONSTRAINT "work_calendars_company_id_updated_by_fkey" FOREIGN KEY ("company_id", "updated_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."workforce_period_locks"
    ADD CONSTRAINT "workforce_period_locks_company_id_created_by_fkey" FOREIGN KEY ("company_id", "created_by") REFERENCES "public"."company_memberships"("company_id", "id");



ALTER TABLE ONLY "public"."workforce_period_locks"
    ADD CONSTRAINT "workforce_period_locks_company_id_employee_id_fkey" FOREIGN KEY ("company_id", "employee_id") REFERENCES "public"."employees"("company_id", "id");



ALTER TABLE "app_private"."command_receipts" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "app_private"."user_onboarding" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "admin_read" ON "public"."payroll_adjustment_voids" FOR SELECT TO "authenticated" USING ("app_private"."is_admin"("company_id"));



CREATE POLICY "admin_read" ON "public"."payroll_adjustments" FOR SELECT TO "authenticated" USING ("app_private"."is_admin"("company_id"));



CREATE POLICY "admin_read" ON "public"."payroll_period_employees" FOR SELECT TO "authenticated" USING ("app_private"."is_admin"("company_id"));



CREATE POLICY "admin_read" ON "public"."payroll_periods" FOR SELECT TO "authenticated" USING ("app_private"."is_admin"("company_id"));



CREATE POLICY "admin_read" ON "public"."payroll_policies" FOR SELECT TO "authenticated" USING ("app_private"."is_admin"("company_id"));



CREATE POLICY "admin_read" ON "public"."payroll_reviews" FOR SELECT TO "authenticated" USING ("app_private"."is_admin"("company_id"));



CREATE POLICY "admin_read" ON "public"."salary_components" FOR SELECT TO "authenticated" USING ("app_private"."is_admin"("company_id"));



ALTER TABLE "public"."attendance_approvals" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."attendance_gps_events" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."attendance_manual_sessions" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."attendance_policies" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "attendance_read" ON "public"."attendance_approvals" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



CREATE POLICY "attendance_read" ON "public"."attendance_gps_events" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



CREATE POLICY "attendance_read" ON "public"."attendance_manual_sessions" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



CREATE POLICY "attendance_read" ON "public"."attendance_policies" FOR SELECT TO "authenticated" USING ((("app_private"."membership"("company_id"))."id" IS NOT NULL));



CREATE POLICY "attendance_read" ON "public"."attendance_records" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



CREATE POLICY "attendance_read" ON "public"."attendance_requests" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



CREATE POLICY "attendance_read" ON "public"."attendance_sessions" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



CREATE POLICY "attendance_read" ON "public"."attendance_shifts" FOR SELECT TO "authenticated" USING ((("app_private"."membership"("company_id"))."id" IS NOT NULL));



CREATE POLICY "attendance_read" ON "public"."attendance_workplaces" FOR SELECT TO "authenticated" USING ((("app_private"."membership"("company_id"))."id" IS NOT NULL));



ALTER TABLE "public"."attendance_records" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."attendance_requests" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."attendance_sessions" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."attendance_shifts" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."attendance_workplaces" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."audit_events" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "audit_read" ON "public"."audit_events" FOR SELECT TO "authenticated" USING ("app_private"."is_admin"("company_id"));



CREATE POLICY "branch_read" ON "public"."branches" FOR SELECT TO "authenticated" USING ((("app_private"."membership"("company_id"))."id" IS NOT NULL));



ALTER TABLE "public"."branches" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."companies" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."company_holidays" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."company_memberships" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "company_read" ON "public"."companies" FOR SELECT TO "authenticated" USING ((("app_private"."membership"("id"))."id" IS NOT NULL));



ALTER TABLE "public"."employee_invitations" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."employee_private" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "employee_private_read" ON "public"."employee_private" FOR SELECT TO "authenticated" USING ("app_private"."can_read_private"("company_id", "employee_id"));



CREATE POLICY "employee_read" ON "public"."employees" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "id"));



ALTER TABLE "public"."employees" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "invitation_read" ON "public"."employee_invitations" FOR SELECT TO "authenticated" USING ("app_private"."is_admin"("company_id"));



ALTER TABLE "public"."leave_accounts" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."leave_attachments" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."leave_decisions" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."leave_ledger" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."leave_policy_versions" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."leave_request_days" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."leave_requests" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."leave_types" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "manager_assignment_read" ON "public"."manager_assignments" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



ALTER TABLE "public"."manager_assignments" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "membership_read" ON "public"."company_memberships" FOR SELECT TO "authenticated" USING (((("app_private"."membership"("company_id"))."id" IS NOT NULL) AND (("user_id" = "auth"."uid"()) OR "app_private"."is_admin"("company_id"))));



CREATE POLICY "own_component_names" ON "public"."salary_components" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."salary_agreement_components" "ac"
  WHERE (("ac"."component_id" = "salary_components"."id") AND "app_private"."salary_reader"("ac"."company_id", "ac"."employee_id")))));



ALTER TABLE "public"."payroll_adjustment_voids" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."payroll_adjustments" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."payroll_items" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."payroll_payments" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."payroll_payslips" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."payroll_period_employees" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."payroll_periods" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."payroll_policies" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."payroll_reviews" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."salary_agreement_components" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."salary_agreements" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."salary_components" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "salary_read" ON "public"."payroll_items" FOR SELECT TO "authenticated" USING ("app_private"."payroll_item_reader"("id"));



CREATE POLICY "salary_read" ON "public"."payroll_payments" FOR SELECT TO "authenticated" USING ("app_private"."payroll_item_reader"("item_id"));



CREATE POLICY "salary_read" ON "public"."payroll_payslips" FOR SELECT TO "authenticated" USING ("app_private"."payroll_item_reader"("item_id"));



CREATE POLICY "salary_read" ON "public"."salary_agreement_components" FOR SELECT TO "authenticated" USING ("app_private"."salary_reader"("company_id", "employee_id"));



CREATE POLICY "salary_read" ON "public"."salary_agreements" FOR SELECT TO "authenticated" USING ("app_private"."salary_reader"("company_id", "employee_id"));



CREATE POLICY "scoped_read" ON "public"."company_holidays" FOR SELECT TO "authenticated" USING ((("app_private"."membership"("company_id"))."id" IS NOT NULL));



CREATE POLICY "scoped_read" ON "public"."leave_accounts" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



CREATE POLICY "scoped_read" ON "public"."leave_attachments" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



CREATE POLICY "scoped_read" ON "public"."leave_decisions" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



CREATE POLICY "scoped_read" ON "public"."leave_ledger" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



CREATE POLICY "scoped_read" ON "public"."leave_policy_versions" FOR SELECT TO "authenticated" USING ((("app_private"."membership"("company_id"))."id" IS NOT NULL));



CREATE POLICY "scoped_read" ON "public"."leave_request_days" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



CREATE POLICY "scoped_read" ON "public"."leave_requests" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



CREATE POLICY "scoped_read" ON "public"."leave_types" FOR SELECT TO "authenticated" USING ((("app_private"."membership"("company_id"))."id" IS NOT NULL));



CREATE POLICY "scoped_read" ON "public"."work_calendars" FOR SELECT TO "authenticated" USING ((("app_private"."membership"("company_id"))."id" IS NOT NULL));



CREATE POLICY "scoped_read" ON "public"."workforce_period_locks" FOR SELECT TO "authenticated" USING ("app_private"."can_read_employee"("company_id", "employee_id"));



ALTER TABLE "public"."work_calendars" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."workforce_period_locks" ENABLE ROW LEVEL SECURITY;




ALTER PUBLICATION "supabase_realtime" OWNER TO "postgres";


GRANT USAGE ON SCHEMA "app_private" TO "authenticated";



GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";



REVOKE ALL ON FUNCTION "app_private"."apply_attendance_gps"("p_event" "uuid", "p_actor" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."assert_leave_attendance"("p_company" "uuid", "p_employee" "uuid", "p_date" "date", "p_units" numeric) FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."assert_work_unlocked"("p_company" "uuid", "p_employee" "uuid", "p_from" "date", "p_to" "date") FROM PUBLIC;



GRANT ALL ON TABLE "public"."company_memberships" TO "service_role";
GRANT SELECT ON TABLE "public"."company_memberships" TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."attendance_actor"("p_company" "uuid") FROM PUBLIC;



GRANT ALL ON TABLE "public"."attendance_records" TO "service_role";
GRANT SELECT ON TABLE "public"."attendance_records" TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."attendance_day"("p_company" "uuid", "p_employee" "uuid", "p_day" "date", "p_actor" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."attendance_json"("d" "public"."attendance_records") FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."attendance_json"("d" "public"."attendance_records") TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."attendance_validate_times"("p_day" "date", "p_zone" "text", "p_status" "text", "p_in" timestamp with time zone, "p_out" timestamp with time zone, "p_max" integer) FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."begin_command"("p_company_id" "uuid", "p_actor_id" "uuid", "p_command" "text", "p_key" "uuid", "p_payload" "jsonb") FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."calculate_payroll_employee"("p_period" "uuid", "p_employee" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."can_read_employee"("p_company_id" "uuid", "p_employee_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."can_read_employee"("p_company_id" "uuid", "p_employee_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."can_read_private"("p_company_id" "uuid", "p_employee_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."can_read_private"("p_company_id" "uuid", "p_employee_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."company_today"("p_company" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."company_today"("p_company" "uuid") TO "authenticated";



GRANT ALL ON TABLE "public"."employees" TO "service_role";
GRANT SELECT ON TABLE "public"."employees" TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."employee_json"("p_employee" "public"."employees") FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."employee_json"("p_employee" "public"."employees") TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."finish_command"("p_company_id" "uuid", "p_actor_id" "uuid", "p_command" "text", "p_key" "uuid", "p_result" "jsonb") FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."is_admin"("p_company_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."is_admin"("p_company_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."leave_attachment_ready"("p_attachment" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."leave_balance"("p_account" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."leave_balance"("p_account" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."leave_object_access"("p_name" "text", "p_write" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."leave_object_access"("p_name" "text", "p_write" boolean) TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."membership"("p_company_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."membership"("p_company_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."must_set_password"() FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."must_set_password"() TO "authenticated";



GRANT ALL ON TABLE "public"."payroll_items" TO "service_role";
GRANT SELECT ON TABLE "public"."payroll_items" TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."payroll_item_json"("i" "public"."payroll_items") FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."payroll_item_json"("i" "public"."payroll_items") TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."payroll_item_reader"("p_item" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."payroll_item_reader"("p_item" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."payslip_object_reader"("p_name" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."payslip_object_reader"("p_name" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."prevent_audit_mutation"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."protect_leave_day"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."protect_leave_request"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."protect_manual_session"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."protect_payroll_period"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."protect_work_day"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."require_admin"("p_company_id" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "app_private"."salary_reader"("p_company" "uuid", "p_employee" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "app_private"."salary_reader"("p_company" "uuid", "p_employee" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "app_private"."validate_timezone"() FROM PUBLIC;






















































































































































REVOKE ALL ON FUNCTION "public"."accept_my_invitations"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."accept_my_invitations"() TO "service_role";
GRANT ALL ON FUNCTION "public"."accept_my_invitations"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."accrue_leave_account"("p_account_id" "uuid", "p_as_of" "date", "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."accrue_leave_account"("p_account_id" "uuid", "p_as_of" "date", "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."accrue_leave_account"("p_account_id" "uuid", "p_as_of" "date", "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."add_payroll_adjustment"("p_period_id" "uuid", "p_employee_id" "uuid", "p_values" "jsonb", "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."add_payroll_adjustment"("p_period_id" "uuid", "p_employee_id" "uuid", "p_values" "jsonb", "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."add_payroll_adjustment"("p_period_id" "uuid", "p_employee_id" "uuid", "p_values" "jsonb", "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."adjust_leave_balance"("p_account_id" "uuid", "p_amount" numeric, "p_kind" "text", "p_reason" "text", "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."adjust_leave_balance"("p_account_id" "uuid", "p_amount" numeric, "p_kind" "text", "p_reason" "text", "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."adjust_leave_balance"("p_account_id" "uuid", "p_amount" numeric, "p_kind" "text", "p_reason" "text", "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."calculate_payroll_period"("p_period_id" "uuid", "p_expected_version" bigint, "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."calculate_payroll_period"("p_period_id" "uuid", "p_expected_version" bigint, "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."calculate_payroll_period"("p_period_id" "uuid", "p_expected_version" bigint, "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."cancel_attendance_request"("p_request_id" "uuid", "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."cancel_attendance_request"("p_request_id" "uuid", "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."cancel_attendance_request"("p_request_id" "uuid", "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."cancel_leave_request"("p_request_id" "uuid", "p_reason" "text", "p_expected_version" bigint, "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."cancel_leave_request"("p_request_id" "uuid", "p_reason" "text", "p_expected_version" bigint, "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."cancel_leave_request"("p_request_id" "uuid", "p_reason" "text", "p_expected_version" bigint, "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."cancel_manual_check_in"("p_company_id" "uuid", "p_reason" "text", "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."cancel_manual_check_in"("p_company_id" "uuid", "p_reason" "text", "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."cancel_manual_check_in"("p_company_id" "uuid", "p_reason" "text", "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."carry_leave_balance"("p_from_account" "uuid", "p_to_account" "uuid", "p_reason" "text", "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."carry_leave_balance"("p_from_account" "uuid", "p_to_account" "uuid", "p_reason" "text", "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."carry_leave_balance"("p_from_account" "uuid", "p_to_account" "uuid", "p_reason" "text", "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."claim_invitation_delivery"("p_invitation_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."claim_invitation_delivery"("p_invitation_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."complete_invited_password_setup"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."complete_invited_password_setup"() TO "service_role";
GRANT ALL ON FUNCTION "public"."complete_invited_password_setup"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."create_leave_account"("p_company_id" "uuid", "p_employee_id" "uuid", "p_policy_id" "uuid", "p_cycle_start" "date", "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."create_leave_account"("p_company_id" "uuid", "p_employee_id" "uuid", "p_policy_id" "uuid", "p_cycle_start" "date", "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."create_leave_account"("p_company_id" "uuid", "p_employee_id" "uuid", "p_policy_id" "uuid", "p_cycle_start" "date", "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."create_leave_policy"("p_company_id" "uuid", "p_values" "jsonb", "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."create_leave_policy"("p_company_id" "uuid", "p_values" "jsonb", "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."create_leave_policy"("p_company_id" "uuid", "p_values" "jsonb", "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."create_payroll_period"("p_company_id" "uuid", "p_start" "date", "p_policy_id" "uuid", "p_employee_ids" "uuid"[], "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."create_payroll_period"("p_company_id" "uuid", "p_start" "date", "p_policy_id" "uuid", "p_employee_ids" "uuid"[], "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."create_payroll_period"("p_company_id" "uuid", "p_start" "date", "p_policy_id" "uuid", "p_employee_ids" "uuid"[], "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."create_payroll_policy"("p_company_id" "uuid", "p_values" "jsonb", "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."create_payroll_policy"("p_company_id" "uuid", "p_values" "jsonb", "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."create_payroll_policy"("p_company_id" "uuid", "p_values" "jsonb", "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."create_salary_agreement"("p_company_id" "uuid", "p_employee_id" "uuid", "p_values" "jsonb", "p_components" "jsonb", "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."create_salary_agreement"("p_company_id" "uuid", "p_employee_id" "uuid", "p_values" "jsonb", "p_components" "jsonb", "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."create_salary_agreement"("p_company_id" "uuid", "p_employee_id" "uuid", "p_values" "jsonb", "p_components" "jsonb", "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."create_salary_component"("p_company_id" "uuid", "p_code" "text", "p_name" "text", "p_kind" "text", "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."create_salary_component"("p_company_id" "uuid", "p_code" "text", "p_name" "text", "p_kind" "text", "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."create_salary_component"("p_company_id" "uuid", "p_code" "text", "p_name" "text", "p_kind" "text", "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."deactivate_employee"("p_employee_id" "uuid", "p_expected_version" bigint, "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."deactivate_employee"("p_employee_id" "uuid", "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."deactivate_employee"("p_employee_id" "uuid", "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."decide_attendance_request"("p_request_id" "uuid", "p_approve" boolean, "p_reason" "text", "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."decide_attendance_request"("p_request_id" "uuid", "p_approve" boolean, "p_reason" "text", "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."decide_attendance_request"("p_request_id" "uuid", "p_approve" boolean, "p_reason" "text", "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."decide_leave_request"("p_request_id" "uuid", "p_approve" boolean, "p_reason" "text", "p_expected_version" bigint, "p_override" boolean, "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."decide_leave_request"("p_request_id" "uuid", "p_approve" boolean, "p_reason" "text", "p_expected_version" bigint, "p_override" boolean, "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."decide_leave_request"("p_request_id" "uuid", "p_approve" boolean, "p_reason" "text", "p_expected_version" bigint, "p_override" boolean, "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_attendance_detail"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_attendance_detail"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_attendance_detail"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_attendance_history"("p_company_id" "uuid", "p_employee_id" "uuid", "p_from" "date", "p_to" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_attendance_history"("p_company_id" "uuid", "p_employee_id" "uuid", "p_from" "date", "p_to" "date") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_attendance_history"("p_company_id" "uuid", "p_employee_id" "uuid", "p_from" "date", "p_to" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_attendance_settings"("p_company_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_attendance_settings"("p_company_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_attendance_settings"("p_company_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_dashboard"("p_company_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_dashboard"("p_company_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_dashboard"("p_company_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_effective_work_day"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_effective_work_day"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_effective_work_day"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_employee"("p_employee_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_employee"("p_employee_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_employee"("p_employee_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_leave_ledger"("p_company_id" "uuid", "p_account_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_leave_ledger"("p_company_id" "uuid", "p_account_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_leave_ledger"("p_company_id" "uuid", "p_account_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_leave_workspace"("p_company_id" "uuid", "p_from" "date", "p_to" "date", "p_status" "text", "p_employee_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_leave_workspace"("p_company_id" "uuid", "p_from" "date", "p_to" "date", "p_status" "text", "p_employee_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_leave_workspace"("p_company_id" "uuid", "p_from" "date", "p_to" "date", "p_status" "text", "p_employee_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_my_attendance"("p_company_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_my_attendance"("p_company_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_my_attendance"("p_company_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_my_memberships"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_my_memberships"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_my_memberships"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_payroll_item"("p_item_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_payroll_item"("p_item_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_payroll_item"("p_item_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_payroll_workspace"("p_company_id" "uuid", "p_period_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_payroll_workspace"("p_company_id" "uuid", "p_period_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."get_payroll_workspace"("p_company_id" "uuid", "p_period_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."list_attendance_day"("p_company_id" "uuid", "p_date" "date", "p_search" "text", "p_branch_id" "uuid", "p_status" "text", "p_offset" integer, "p_limit" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."list_attendance_day"("p_company_id" "uuid", "p_date" "date", "p_search" "text", "p_branch_id" "uuid", "p_status" "text", "p_offset" integer, "p_limit" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."list_attendance_day"("p_company_id" "uuid", "p_date" "date", "p_search" "text", "p_branch_id" "uuid", "p_status" "text", "p_offset" integer, "p_limit" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."list_attendance_requests"("p_company_id" "uuid", "p_status" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."list_attendance_requests"("p_company_id" "uuid", "p_status" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."list_attendance_requests"("p_company_id" "uuid", "p_status" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."list_branches"("p_company_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."list_branches"("p_company_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."list_branches"("p_company_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."list_employees"("p_company_id" "uuid", "p_search" "text", "p_status" "text", "p_offset" integer, "p_limit" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."list_employees"("p_company_id" "uuid", "p_search" "text", "p_status" "text", "p_offset" integer, "p_limit" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."list_employees"("p_company_id" "uuid", "p_search" "text", "p_status" "text", "p_offset" integer, "p_limit" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."list_managers"("p_company_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."list_managers"("p_company_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."list_managers"("p_company_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."list_memberships"("p_company_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."list_memberships"("p_company_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."list_memberships"("p_company_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."manual_punch_attendance"("p_company_id" "uuid", "p_kind" "text", "p_reason" "text", "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."manual_punch_attendance"("p_company_id" "uuid", "p_kind" "text", "p_reason" "text", "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."manual_punch_attendance"("p_company_id" "uuid", "p_kind" "text", "p_reason" "text", "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."mark_attendance"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date", "p_status" "text", "p_reason" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."mark_attendance"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date", "p_status" "text", "p_reason" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."mark_attendance"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date", "p_status" "text", "p_reason" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."prepare_employee_invitation"("p_company_id" "uuid", "p_employee_id" "uuid", "p_email" "text", "p_role" "text", "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."prepare_employee_invitation"("p_company_id" "uuid", "p_employee_id" "uuid", "p_email" "text", "p_role" "text", "p_idempotency_key" "uuid") TO "service_role";
GRANT ALL ON FUNCTION "public"."prepare_employee_invitation"("p_company_id" "uuid", "p_employee_id" "uuid", "p_email" "text", "p_role" "text", "p_idempotency_key" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."prepare_leave_attachment"("p_company_id" "uuid", "p_name" "text", "p_mime" "text", "p_size" bigint, "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."prepare_leave_attachment"("p_company_id" "uuid", "p_name" "text", "p_mime" "text", "p_size" bigint, "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."prepare_leave_attachment"("p_company_id" "uuid", "p_name" "text", "p_mime" "text", "p_size" bigint, "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."prepare_payroll_payslip"("p_item_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."prepare_payroll_payslip"("p_item_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."prepare_payroll_payslip"("p_item_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."preview_leave_request"("p_company_id" "uuid", "p_account_id" "uuid", "p_start" "date", "p_end" "date", "p_day_part" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."preview_leave_request"("p_company_id" "uuid", "p_account_id" "uuid", "p_start" "date", "p_end" "date", "p_day_part" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."preview_leave_request"("p_company_id" "uuid", "p_account_id" "uuid", "p_start" "date", "p_end" "date", "p_day_part" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."punch_attendance"("p_company_id" "uuid", "p_kind" "text", "p_latitude" double precision, "p_longitude" double precision, "p_accuracy_m" numeric, "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."punch_attendance"("p_company_id" "uuid", "p_kind" "text", "p_latitude" double precision, "p_longitude" double precision, "p_accuracy_m" numeric, "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."punch_attendance"("p_company_id" "uuid", "p_kind" "text", "p_latitude" double precision, "p_longitude" double precision, "p_accuracy_m" numeric, "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."record_invitation_delivery"("p_invitation_id" "uuid", "p_delivery_status" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."record_invitation_delivery"("p_invitation_id" "uuid", "p_delivery_status" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."record_payroll_payment"("p_item_id" "uuid", "p_amount" numeric, "p_method" "text", "p_reference" "text", "p_paid_on" "date", "p_reason" "text", "p_reverse_id" "uuid", "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."record_payroll_payment"("p_item_id" "uuid", "p_amount" numeric, "p_method" "text", "p_reference" "text", "p_paid_on" "date", "p_reason" "text", "p_reverse_id" "uuid", "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."record_payroll_payment"("p_item_id" "uuid", "p_amount" numeric, "p_method" "text", "p_reference" "text", "p_paid_on" "date", "p_reason" "text", "p_reverse_id" "uuid", "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."request_attendance_correction"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date", "p_status" "text", "p_in_local" "text", "p_out_local" "text", "p_reason" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."request_attendance_correction"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date", "p_status" "text", "p_in_local" "text", "p_out_local" "text", "p_reason" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."request_attendance_correction"("p_company_id" "uuid", "p_employee_id" "uuid", "p_date" "date", "p_status" "text", "p_in_local" "text", "p_out_local" "text", "p_reason" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."review_payroll_period"("p_period_id" "uuid", "p_expected_version" bigint, "p_reason" "text", "p_finalize" boolean, "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."review_payroll_period"("p_period_id" "uuid", "p_expected_version" bigint, "p_reason" "text", "p_finalize" boolean, "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."review_payroll_period"("p_period_id" "uuid", "p_expected_version" bigint, "p_reason" "text", "p_finalize" boolean, "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."revoke_employee_invitation"("p_invitation_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."revoke_employee_invitation"("p_invitation_id" "uuid") TO "service_role";
GRANT ALL ON FUNCTION "public"."revoke_employee_invitation"("p_invitation_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."rls_auto_enable"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."rls_auto_enable"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."rls_auto_enable"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."save_attendance_policy"("p_company_id" "uuid", "p_expected_minutes" integer, "p_max_session_minutes" integer, "p_gps_enabled" boolean, "p_max_accuracy_m" numeric, "p_expected_version" bigint, "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."save_attendance_policy"("p_company_id" "uuid", "p_expected_minutes" integer, "p_max_session_minutes" integer, "p_gps_enabled" boolean, "p_max_accuracy_m" numeric, "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."save_attendance_policy"("p_company_id" "uuid", "p_expected_minutes" integer, "p_max_session_minutes" integer, "p_gps_enabled" boolean, "p_max_accuracy_m" numeric, "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."save_attendance_workplace"("p_company_id" "uuid", "p_branch_id" "uuid", "p_latitude" double precision, "p_longitude" double precision, "p_radius_m" numeric, "p_is_active" boolean, "p_expected_version" bigint, "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."save_attendance_workplace"("p_company_id" "uuid", "p_branch_id" "uuid", "p_latitude" double precision, "p_longitude" double precision, "p_radius_m" numeric, "p_is_active" boolean, "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."save_attendance_workplace"("p_company_id" "uuid", "p_branch_id" "uuid", "p_latitude" double precision, "p_longitude" double precision, "p_radius_m" numeric, "p_is_active" boolean, "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."save_branch"("p_company_id" "uuid", "p_branch" "jsonb", "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."save_branch"("p_company_id" "uuid", "p_branch" "jsonb", "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."save_branch"("p_company_id" "uuid", "p_branch" "jsonb", "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."save_company_holiday"("p_company_id" "uuid", "p_date" "date", "p_name" "text", "p_expected_version" bigint, "p_remove" boolean, "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."save_company_holiday"("p_company_id" "uuid", "p_date" "date", "p_name" "text", "p_expected_version" bigint, "p_remove" boolean, "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."save_company_holiday"("p_company_id" "uuid", "p_date" "date", "p_name" "text", "p_expected_version" bigint, "p_remove" boolean, "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."save_employee"("p_company_id" "uuid", "p_employee" "jsonb", "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."save_employee"("p_company_id" "uuid", "p_employee" "jsonb", "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."save_employee"("p_company_id" "uuid", "p_employee" "jsonb", "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."save_manual_attendance_policy"("p_company_id" "uuid", "p_enabled" boolean, "p_expected_version" bigint, "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."save_manual_attendance_policy"("p_company_id" "uuid", "p_enabled" boolean, "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."save_manual_attendance_policy"("p_company_id" "uuid", "p_enabled" boolean, "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."save_work_calendar"("p_company_id" "uuid", "p_weekly_offs" integer[], "p_expected_version" bigint, "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."save_work_calendar"("p_company_id" "uuid", "p_weekly_offs" integer[], "p_expected_version" bigint, "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."save_work_calendar"("p_company_id" "uuid", "p_weekly_offs" integer[], "p_expected_version" bigint, "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."set_membership_access"("p_membership_id" "uuid", "p_role" "text", "p_status" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."set_membership_access"("p_membership_id" "uuid", "p_role" "text", "p_status" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."set_membership_access"("p_membership_id" "uuid", "p_role" "text", "p_status" "text", "p_expected_version" bigint, "p_idempotency_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."submit_leave_request"("p_company_id" "uuid", "p_account_id" "uuid", "p_start" "date", "p_end" "date", "p_day_part" "text", "p_reason" "text", "p_attachment_id" "uuid", "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."submit_leave_request"("p_company_id" "uuid", "p_account_id" "uuid", "p_start" "date", "p_end" "date", "p_day_part" "text", "p_reason" "text", "p_attachment_id" "uuid", "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."submit_leave_request"("p_company_id" "uuid", "p_account_id" "uuid", "p_start" "date", "p_end" "date", "p_day_part" "text", "p_reason" "text", "p_attachment_id" "uuid", "p_key" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."void_payroll_adjustment"("p_adjustment_id" "uuid", "p_reason" "text", "p_key" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."void_payroll_adjustment"("p_adjustment_id" "uuid", "p_reason" "text", "p_key" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."void_payroll_adjustment"("p_adjustment_id" "uuid", "p_reason" "text", "p_key" "uuid") TO "service_role";


















GRANT ALL ON TABLE "public"."attendance_approvals" TO "service_role";
GRANT SELECT ON TABLE "public"."attendance_approvals" TO "authenticated";



GRANT ALL ON TABLE "public"."attendance_gps_events" TO "service_role";
GRANT SELECT ON TABLE "public"."attendance_gps_events" TO "authenticated";



GRANT ALL ON TABLE "public"."attendance_manual_sessions" TO "service_role";
GRANT SELECT ON TABLE "public"."attendance_manual_sessions" TO "authenticated";



GRANT ALL ON TABLE "public"."attendance_policies" TO "service_role";
GRANT SELECT ON TABLE "public"."attendance_policies" TO "authenticated";



GRANT ALL ON TABLE "public"."attendance_requests" TO "service_role";
GRANT SELECT ON TABLE "public"."attendance_requests" TO "authenticated";



GRANT ALL ON TABLE "public"."attendance_sessions" TO "service_role";
GRANT SELECT ON TABLE "public"."attendance_sessions" TO "authenticated";



GRANT ALL ON TABLE "public"."attendance_shifts" TO "service_role";
GRANT SELECT ON TABLE "public"."attendance_shifts" TO "authenticated";



GRANT ALL ON TABLE "public"."attendance_workplaces" TO "service_role";
GRANT SELECT ON TABLE "public"."attendance_workplaces" TO "authenticated";



GRANT ALL ON TABLE "public"."audit_events" TO "service_role";
GRANT SELECT ON TABLE "public"."audit_events" TO "authenticated";



GRANT ALL ON TABLE "public"."branches" TO "service_role";
GRANT SELECT ON TABLE "public"."branches" TO "authenticated";



GRANT ALL ON TABLE "public"."companies" TO "service_role";
GRANT SELECT ON TABLE "public"."companies" TO "authenticated";



GRANT ALL ON TABLE "public"."company_holidays" TO "service_role";
GRANT SELECT ON TABLE "public"."company_holidays" TO "authenticated";



GRANT ALL ON TABLE "public"."employee_invitations" TO "service_role";
GRANT SELECT ON TABLE "public"."employee_invitations" TO "authenticated";



GRANT ALL ON TABLE "public"."employee_private" TO "service_role";
GRANT SELECT ON TABLE "public"."employee_private" TO "authenticated";



GRANT ALL ON TABLE "public"."leave_accounts" TO "service_role";
GRANT SELECT ON TABLE "public"."leave_accounts" TO "authenticated";



GRANT ALL ON TABLE "public"."leave_attachments" TO "service_role";
GRANT SELECT ON TABLE "public"."leave_attachments" TO "authenticated";



GRANT ALL ON TABLE "public"."leave_decisions" TO "service_role";
GRANT SELECT ON TABLE "public"."leave_decisions" TO "authenticated";



GRANT ALL ON TABLE "public"."leave_ledger" TO "service_role";
GRANT SELECT ON TABLE "public"."leave_ledger" TO "authenticated";



GRANT ALL ON TABLE "public"."leave_policy_versions" TO "service_role";
GRANT SELECT ON TABLE "public"."leave_policy_versions" TO "authenticated";



GRANT ALL ON TABLE "public"."leave_request_days" TO "service_role";
GRANT SELECT ON TABLE "public"."leave_request_days" TO "authenticated";



GRANT ALL ON TABLE "public"."leave_requests" TO "service_role";
GRANT SELECT ON TABLE "public"."leave_requests" TO "authenticated";



GRANT ALL ON TABLE "public"."leave_types" TO "service_role";
GRANT SELECT ON TABLE "public"."leave_types" TO "authenticated";



GRANT ALL ON TABLE "public"."manager_assignments" TO "service_role";
GRANT SELECT ON TABLE "public"."manager_assignments" TO "authenticated";



GRANT ALL ON TABLE "public"."payroll_adjustment_voids" TO "service_role";
GRANT SELECT ON TABLE "public"."payroll_adjustment_voids" TO "authenticated";



GRANT ALL ON TABLE "public"."payroll_adjustments" TO "service_role";
GRANT SELECT ON TABLE "public"."payroll_adjustments" TO "authenticated";



GRANT ALL ON TABLE "public"."payroll_payments" TO "service_role";
GRANT SELECT ON TABLE "public"."payroll_payments" TO "authenticated";



GRANT ALL ON TABLE "public"."payroll_payslips" TO "service_role";
GRANT SELECT ON TABLE "public"."payroll_payslips" TO "authenticated";



GRANT ALL ON TABLE "public"."payroll_period_employees" TO "service_role";
GRANT SELECT ON TABLE "public"."payroll_period_employees" TO "authenticated";



GRANT ALL ON TABLE "public"."payroll_periods" TO "service_role";
GRANT SELECT ON TABLE "public"."payroll_periods" TO "authenticated";



GRANT ALL ON TABLE "public"."payroll_policies" TO "service_role";
GRANT SELECT ON TABLE "public"."payroll_policies" TO "authenticated";



GRANT ALL ON TABLE "public"."payroll_reviews" TO "service_role";
GRANT SELECT ON TABLE "public"."payroll_reviews" TO "authenticated";



GRANT ALL ON TABLE "public"."salary_agreement_components" TO "service_role";
GRANT SELECT ON TABLE "public"."salary_agreement_components" TO "authenticated";



GRANT ALL ON TABLE "public"."salary_agreements" TO "service_role";
GRANT SELECT ON TABLE "public"."salary_agreements" TO "authenticated";



GRANT ALL ON TABLE "public"."salary_components" TO "service_role";
GRANT SELECT ON TABLE "public"."salary_components" TO "authenticated";



GRANT ALL ON TABLE "public"."work_calendars" TO "service_role";
GRANT SELECT ON TABLE "public"."work_calendars" TO "authenticated";



GRANT ALL ON TABLE "public"."workforce_period_locks" TO "service_role";
GRANT SELECT ON TABLE "public"."workforce_period_locks" TO "authenticated";









ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" REVOKE ALL ON FUNCTIONS FROM PUBLIC;
































SET session_replication_role = replica;

--
-- PostgreSQL database dump
--

-- \restrict g4MvN2KR7S3ySTNFVZYsa2YaNnyGvaiXIt3H9qaphalhF2UmIgESlWHT1R9JLfd

-- Dumped from database version 17.11
-- Dumped by pg_dump version 17.11

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Data for Name: users; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."users" ("instance_id", "id", "aud", "role", "email", "encrypted_password", "email_confirmed_at", "invited_at", "confirmation_token", "confirmation_sent_at", "recovery_token", "recovery_sent_at", "email_change_token_new", "email_change", "email_change_sent_at", "last_sign_in_at", "raw_app_meta_data", "raw_user_meta_data", "is_super_admin", "created_at", "updated_at", "phone", "phone_confirmed_at", "phone_change", "phone_change_token", "phone_change_sent_at", "email_change_token_current", "email_change_confirm_status", "banned_until", "reauthentication_token", "reauthentication_sent_at", "is_sso_user", "deleted_at", "is_anonymous") FROM stdin;
00000000-0000-0000-0000-000000000000	437acbcc-e7bb-4d72-9d9b-9c04c0a68f98	authenticated	authenticated	deepakbhaskaran4@gmail.com	$2a$10$DlxR0PRZU866GMBhX4u2v.4jvDA3XeDIxEEa8YuJ97a3z9TJ2LIKi	2026-11-08 10:26:46.395572+00	2026-11-08 10:26:12.709237+00		\N		\N			\N	2026-11-25 14:44:31.912377+00	{"provider": "email", "providers": ["email"]}	{"email_verified": true}	\N	2026-11-08 10:26:12.686402+00	2026-11-25 14:44:31.922232+00	\N	\N			\N		0	\N		\N	f	\N	f
00000000-0000-0000-0000-000000000000	2a1594c1-e55b-4afa-9abb-0b91fd7fc686	authenticated	authenticated	pickachu9744@gmail.com	$2a$10$vH/B3pwKEezmbhIhswRHde9MsVS6WmctU7IZE8E3UL.ZAfNgGvYvG	2026-11-16 09:02:46.552341+00	2026-11-16 08:56:42.51904+00		\N		\N			\N	2026-11-19 18:21:49.214119+00	{"provider": "email", "providers": ["email"]}	{"email_verified": true}	\N	2026-11-16 08:56:42.506849+00	2026-11-20 12:33:39.477953+00	\N	\N			\N		0	\N		\N	f	\N	f
00000000-0000-0000-0000-000000000000	dd28a164-8c29-4b5d-b161-117af87f2405	authenticated	authenticated	d4dkgamingzone@gmail.com	$2a$10$Tkjw4UbTRZPZLLtMVOGeBO7VBIu2VYPo0gGy66dJou1fBuudX/Jze	2026-11-07 18:27:11.589992+00	2026-11-07 18:10:30.472375+00		\N		\N			\N	2026-11-25 14:37:35.64331+00	{"provider": "email", "providers": ["email"]}	{"full_name": "DEEPAK", "email_verified": true}	\N	2026-11-07 18:10:30.426499+00	2026-11-25 14:37:35.670547+00	\N	\N			\N		0	\N		\N	f	\N	f
\.


--
-- Data for Name: companies; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."companies" ("id", "name", "timezone", "currency_code", "country_code", "is_active", "created_at", "updated_at") FROM stdin;
06138f0a-984f-492e-9bab-2ed99610cec9	Demo Company	Asia/Kolkata	INR	IN	t	2026-11-07 18:30:10.48477+00	2026-11-07 18:30:10.48477+00
\.


--
-- Data for Name: company_memberships; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."company_memberships" ("id", "company_id", "user_id", "display_name", "role", "status", "row_version", "created_at", "updated_at") FROM stdin;
0e7942a4-57d2-4189-82e0-87bff0c6f372	06138f0a-984f-492e-9bab-2ed99610cec9	dd28a164-8c29-4b5d-b161-117af87f2405	DEEPAK	admin	active	1	2026-11-07 18:30:10.48477+00	2026-11-07 18:30:10.48477+00
d471f662-5e5b-4f30-baf4-4909f0661f6e	06138f0a-984f-492e-9bab-2ed99610cec9	437acbcc-e7bb-4d72-9d9b-9c04c0a68f98	deepakbhaskaran4	manager	active	1	2026-11-11 06:46:16.220949+00	2026-11-11 06:46:16.220949+00
27cd8891-3ac7-4060-90b0-9175dcb29d09	06138f0a-984f-492e-9bab-2ed99610cec9	2a1594c1-e55b-4afa-9abb-0b91fd7fc686	Nakul C	employee	active	2	2026-11-16 10:06:50.301+00	2026-11-18 07:44:55.126111+00
\.


--
-- Data for Name: command_receipts; Type: TABLE DATA; Schema: app_private; Owner: postgres
--

COPY "app_private"."command_receipts" ("company_id", "actor_membership_id", "command_name", "command_key", "payload", "result", "created_at") FROM stdin;
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	save_employee	0a64c781-e15d-4616-82a9-b929df4b3c15	{"email": "deepakbhaskaran4@gmail.com", "phone": "9744260689", "branch_id": null, "full_name": "Deepak", "hire_date": "2026-11-08", "job_title": "developer", "employee_code": "EMP001", "employment_type": "regular", "manager_membership_id": null}	{"id": "e11ac00d-dcfd-4846-b3b6-d1964cd44447", "email": "deepakbhaskaran4@gmail.com", "phone": "9744260689", "status": "active", "end_date": null, "branch_id": null, "full_name": "Deepak", "hire_date": "2026-11-08", "job_title": "developer", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-08T08:41:24.452917+00:00", "updated_at": "2026-11-08T08:41:24.452917+00:00", "branch_name": null, "row_version": 1, "manager_name": null, "employee_code": "EMP001", "membership_id": null, "employment_type": "regular", "manager_membership_id": null}	2026-11-08 08:41:24.452917+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	save_branch	9e46ec48-06ab-4a50-b449-6cf68482f1e9	{"code": "EMU20261118", "name": "Emulator Test Workplace", "address": null, "timezone": "Asia/Kolkata", "is_active": true}	{"id": "b4342bcf-faa7-4ccb-8cad-9d97a47e4892", "code": "EMU20261118", "name": "Emulator Test Workplace", "address": null, "timezone": "Asia/Kolkata", "is_active": true, "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T07:38:11.569575+00:00", "updated_at": "2026-11-18T07:38:11.569575+00:00", "row_version": 1}	2026-11-18 07:38:11.569575+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	save_employee	7f7b844b-53e1-4048-8ce6-bb7e214d4228	{"id": "e11ac00d-dcfd-4846-b3b6-d1964cd44447", "email": "deepakbhaskaran4@gmail.com", "phone": "9744260689", "branch_id": null, "full_name": "Deepak N", "hire_date": "2026-11-08", "job_title": "developer", "row_version": 1, "employee_code": "EMP001", "employment_type": "regular", "manager_membership_id": null}	{"id": "e11ac00d-dcfd-4846-b3b6-d1964cd44447", "email": "deepakbhaskaran4@gmail.com", "phone": "9744260689", "status": "active", "end_date": null, "branch_id": null, "full_name": "Deepak N", "hire_date": "2026-11-08", "job_title": "developer", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-08T08:41:24.452917+00:00", "updated_at": "2026-11-08T08:41:39.59959+00:00", "branch_name": null, "row_version": 2, "manager_name": null, "employee_code": "EMP001", "membership_id": null, "employment_type": "regular", "manager_membership_id": null}	2026-11-08 08:41:39.59959+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	attendance.workplace	b7ba7fa0-7ca0-462e-ad58-b7d0ab8c2f18	["b4342bcf-faa7-4ccb-8cad-9d97a47e4892", 9.9312, 76.2673, 150.0, true, 0]	{"latitude": 9.9312, "radius_m": 150.0, "branch_id": "b4342bcf-faa7-4ccb-8cad-9d97a47e4892", "is_active": true, "longitude": 76.2673, "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "updated_at": "2026-11-18T07:43:07.276198+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "row_version": 1}	2026-11-18 07:43:07.276198+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	deactivate_employee	43cfc299-0db2-407e-af79-2fe56520512c	{"id": "e11ac00d-dcfd-4846-b3b6-d1964cd44447", "version": 2}	{"id": "e11ac00d-dcfd-4846-b3b6-d1964cd44447", "status": "inactive", "end_date": "2026-11-08", "branch_id": null, "full_name": "Deepak N", "hire_date": "2026-11-08", "job_title": "developer", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-08T08:41:24.452917+00:00", "updated_at": "2026-11-08T08:42:07.654198+00:00", "branch_name": null, "row_version": 3, "manager_name": null, "employee_code": "EMP001", "membership_id": null, "employment_type": "regular", "manager_membership_id": null}	2026-11-08 08:42:07.654198+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	save_employee	fa750b00-89ff-460b-afeb-00c30463f095	{"email": "deepakbhaskaran4@gmail.com", "phone": "9744260689", "branch_id": null, "full_name": "Felix", "hire_date": "2026-11-08", "job_title": "Ai developer", "employee_code": "EMP002", "employment_type": "contract", "manager_membership_id": null}	{"id": "ae991751-51b1-48af-ac77-59a8d9078e81", "email": "deepakbhaskaran4@gmail.com", "phone": "9744260689", "status": "active", "end_date": null, "branch_id": null, "full_name": "Felix", "hire_date": "2026-11-08", "job_title": "Ai developer", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-08T08:43:36.136317+00:00", "updated_at": "2026-11-08T08:43:36.136317+00:00", "branch_name": null, "row_version": 1, "manager_name": null, "employee_code": "EMP002", "membership_id": null, "employment_type": "contract", "manager_membership_id": null}	2026-11-08 08:43:36.136317+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	prepare_employee_invitation	dc82c8a0-7e8c-4fa2-9250-370aa7386004	{"role": "manager", "email": "deepakbhaskaran4@gmail.com", "employee_id": null}	{"role": "manager", "email": "deepakbhaskaran4@gmail.com", "status": "pending", "invitation_id": "e5a30491-a494-474b-b0bd-52ce09c1d50b", "delivery_status": "pending"}	2026-11-08 10:26:10.740426+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	prepare_employee_invitation	82c634f6-e1fd-40cd-80c9-8ffb83190b1b	{"role": "manager", "email": "deepakbhaskaran4@gmail.com", "employee_id": null}	{"role": "manager", "email": "deepakbhaskaran4@gmail.com", "status": "pending", "invitation_id": "c4be8498-c2a8-4664-96d1-c44336218926", "delivery_status": "pending"}	2026-11-11 06:32:52.725292+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	save_employee	cf5ec13a-1722-404b-969a-35b40bdbf370	{"email": "deepakbhaskaran4@gmail.com", "phone": "9744260689", "branch_id": null, "full_name": "Nakul", "hire_date": "2026-11-16", "job_title": "editor", "employee_code": "EMP003", "employment_type": "regular", "manager_membership_id": "d471f662-5e5b-4f30-baf4-4909f0661f6e"}	{"id": "6f9d5183-7d72-466f-ab8d-b25172e4759c", "email": "deepakbhaskaran4@gmail.com", "phone": "9744260689", "status": "active", "end_date": null, "branch_id": null, "full_name": "Nakul", "hire_date": "2026-11-16", "job_title": "editor", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-16T06:18:35.987134+00:00", "updated_at": "2026-11-16T06:18:35.987134+00:00", "branch_name": null, "row_version": 1, "manager_name": "deepakbhaskaran4", "employee_code": "EMP003", "membership_id": null, "employment_type": "regular", "manager_membership_id": "d471f662-5e5b-4f30-baf4-4909f0661f6e"}	2026-11-16 06:18:35.987134+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	prepare_employee_invitation	7df431c7-7ec5-4bcb-8ca2-dda894e1b284	{"role": "employee", "email": "pickachu9744@gmail.com", "employee_id": "6f9d5183-7d72-466f-ab8d-b25172e4759c"}	{"role": "employee", "email": "pickachu9744@gmail.com", "status": "pending", "invitation_id": "0d55e2d4-844b-47d5-ae27-4204c9b4f575", "delivery_status": "pending"}	2026-11-16 06:20:05.146256+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	deactivate_employee	c0309c0a-426a-463b-9713-b0725a1ff3c8	{"id": "6f9d5183-7d72-466f-ab8d-b25172e4759c", "version": 1}	{"id": "6f9d5183-7d72-466f-ab8d-b25172e4759c", "status": "inactive", "end_date": "2026-11-16", "branch_id": null, "full_name": "Nakul", "hire_date": "2026-11-16", "job_title": "editor", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-16T06:18:35.987134+00:00", "updated_at": "2026-11-16T06:20:38.608869+00:00", "branch_name": null, "row_version": 2, "manager_name": null, "employee_code": "EMP003", "membership_id": null, "employment_type": "regular", "manager_membership_id": null}	2026-11-16 06:20:38.608869+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	save_employee	8fedc1be-304b-49e5-a0f4-94beec6432ed	{"email": "pickachu9744@gmail.com", "phone": "9744260689", "branch_id": null, "full_name": "Nakul C", "hire_date": "2026-11-16", "job_title": "editor", "employee_code": "EMP004", "employment_type": "regular", "manager_membership_id": "d471f662-5e5b-4f30-baf4-4909f0661f6e"}	{"id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "email": "pickachu9744@gmail.com", "phone": "9744260689", "status": "active", "end_date": null, "branch_id": null, "full_name": "Nakul C", "hire_date": "2026-11-16", "job_title": "editor", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-16T06:21:43.903515+00:00", "updated_at": "2026-11-16T06:21:43.903515+00:00", "branch_name": null, "row_version": 1, "manager_name": "deepakbhaskaran4", "employee_code": "EMP004", "membership_id": null, "employment_type": "regular", "manager_membership_id": "d471f662-5e5b-4f30-baf4-4909f0661f6e"}	2026-11-16 06:21:43.903515+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	prepare_employee_invitation	401ee442-57cd-4dbe-b124-1eb72a8e739e	{"role": "employee", "email": "pickachu9744@gmail.com", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5"}	{"role": "employee", "email": "pickachu9744@gmail.com", "status": "pending", "invitation_id": "837bd665-1fd3-49ed-b6cf-aef311b2f4fd", "delivery_status": "pending"}	2026-11-16 06:21:49.527324+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	prepare_employee_invitation	720db4dc-d370-437a-8e54-ae44468b7637	{"role": "employee", "email": "pickachu9744@gmail.com", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5"}	{"role": "employee", "email": "pickachu9744@gmail.com", "status": "pending", "invitation_id": "837bd665-1fd3-49ed-b6cf-aef311b2f4fd", "delivery_status": "failed"}	2026-11-16 06:22:42.139686+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	prepare_employee_invitation	ed5969ba-fc52-48f1-99ab-98e1e3348527	{"role": "employee", "email": "pickachu9744@gmail.com", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5"}	{"role": "employee", "email": "pickachu9744@gmail.com", "status": "pending", "invitation_id": "837bd665-1fd3-49ed-b6cf-aef311b2f4fd", "delivery_status": "failed"}	2026-11-16 06:43:34.687773+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	attendance.policy	3d4d7e26-ff25-4c3f-89c9-065ef69a0049	[480, 1440, true, 100.0, 0]	{"shift_id": "117224f9-2cc0-42ab-a971-050ac367316e", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "updated_at": "2026-11-18T07:42:02.493098+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "gps_enabled": true, "row_version": 1, "max_accuracy_m": 100.0}	2026-11-18 07:42:02.493098+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	prepare_employee_invitation	701423c7-1423-4ea5-88ca-f903471a13ed	{"role": "employee", "email": "pickachu9744@gmail.com", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5"}	{"role": "employee", "email": "pickachu9744@gmail.com", "status": "pending", "invitation_id": "837bd665-1fd3-49ed-b6cf-aef311b2f4fd", "delivery_status": "failed"}	2026-11-16 08:56:40.51457+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	prepare_employee_invitation	d0bcbf37-fe26-4321-80ed-a1b07ebcff7a	{"role": "employee", "email": "pickachu9744@gmail.com", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5"}	{"role": "employee", "email": "pickachu9744@gmail.com", "status": "sent", "invitation_id": "837bd665-1fd3-49ed-b6cf-aef311b2f4fd", "delivery_status": "sent"}	2026-11-16 09:01:03.234818+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	prepare_employee_invitation	c0447be5-56ec-47b8-9e04-4e24be711669	{"role": "employee", "email": "pickachu9744@gmail.com", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5"}	{"role": "employee", "email": "pickachu9744@gmail.com", "status": "sent", "invitation_id": "837bd665-1fd3-49ed-b6cf-aef311b2f4fd", "delivery_status": "sent"}	2026-11-16 09:04:21.498698+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	prepare_employee_invitation	1f990f2c-5f4d-4d82-b6af-bf3304efa6f9	{"role": "employee", "email": "pickachu9744@gmail.com", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5"}	{"role": "employee", "email": "pickachu9744@gmail.com", "status": "sent", "invitation_id": "837bd665-1fd3-49ed-b6cf-aef311b2f4fd", "delivery_status": "sent"}	2026-11-16 09:18:51.440945+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	prepare_employee_invitation	29df49f9-7e52-45e9-83e2-c5b36ead94c7	{"role": "employee", "email": "pickachu9744@gmail.com", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5"}	{"role": "employee", "email": "pickachu9744@gmail.com", "status": "sent", "invitation_id": "837bd665-1fd3-49ed-b6cf-aef311b2f4fd", "delivery_status": "sent"}	2026-11-16 10:03:45.766445+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	prepare_employee_invitation	1e04377d-d56b-48e5-8eef-1f4957bca829	{"role": "employee", "email": "pickachu9744@gmail.com", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5"}	{"role": "employee", "email": "pickachu9744@gmail.com", "status": "pending", "invitation_id": "0cac7a20-a079-4dba-ba6d-f8a20db960c2", "delivery_status": "pending"}	2026-11-16 10:05:38.230669+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	save_employee	54448c4f-feb8-40a2-a86b-28b445d6a6c3	{"id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "email": "pickachu9744@gmail.com", "phone": "9744260689", "branch_id": "b4342bcf-faa7-4ccb-8cad-9d97a47e4892", "full_name": "Nakul C", "hire_date": "2026-11-16", "job_title": "editor", "row_version": 2, "employee_code": "EMP004", "employment_type": "regular", "manager_membership_id": "d471f662-5e5b-4f30-baf4-4909f0661f6e"}	{"id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "email": "pickachu9744@gmail.com", "phone": "9744260689", "status": "active", "end_date": null, "branch_id": "b4342bcf-faa7-4ccb-8cad-9d97a47e4892", "full_name": "Nakul C", "hire_date": "2026-11-16", "job_title": "editor", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-16T06:21:43.903515+00:00", "updated_at": "2026-11-18T07:44:55.126111+00:00", "branch_name": "Emulator Test Workplace", "row_version": 3, "manager_name": "deepakbhaskaran4", "employee_code": "EMP004", "membership_id": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "employment_type": "regular", "manager_membership_id": "d471f662-5e5b-4f30-baf4-4909f0661f6e"}	2026-11-18 07:44:55.126111+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	attendance.mark	83eaecb2-6b81-4812-b268-0ae1ff222559	["69de7fea-180d-4dc0-8047-21a5fb9106e5", "2026-11-17", "present", "Authorized emulator test - manual attendance", 0]	{"id": "4c232dca-8698-4320-b6e4-d681fd233762", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-17", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T07:46:55.65649+00:00", "updated_at": "2026-11-18T07:46:55.65649+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 2, "effective_in": null, "effective_out": null, "punch_in_local": null, "worked_minutes": null, "punch_out_local": null, "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}	2026-11-18 07:46:55.65649+00
06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	attendance.punch	5358ac94-2c1f-4da6-b318-e732bedb1cd4	["in", 9.9312, 76.2673, 5.0]	{"record": {"id": "6e29c4a5-29b7-4037-b337-56385079c353", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-18", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T17:35:30.726086+00:00", "updated_at": "2026-11-18T17:35:30.726086+00:00", "updated_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 2, "effective_in": "2026-11-18T17:35:30.749623+00:00", "effective_out": null, "punch_in_local": "2026-11-18 23:05", "worked_minutes": null, "punch_out_local": null, "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "message": "Punch recorded", "event_id": "1d8e56fb-5aea-4bf2-b0e4-e7b839e44f8d", "request_id": null, "pending_review": false}	2026-11-18 17:35:30.726086+00
06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	attendance.punch	9acd7ef4-b0a0-4050-8dfd-a817faea9bdb	["out", 9.9312, 76.2673, 5.0]	{"record": {"id": "6e29c4a5-29b7-4037-b337-56385079c353", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-18", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T17:35:30.726086+00:00", "updated_at": "2026-11-18T17:36:53.067504+00:00", "updated_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 3, "effective_in": "2026-11-18T17:35:30.749623+00:00", "effective_out": "2026-11-18T17:36:53.078697+00:00", "punch_in_local": "2026-11-18 23:05", "worked_minutes": 1, "punch_out_local": "2026-11-18 23:06", "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "message": "Punch recorded", "event_id": "80e35d31-b9a2-4382-8876-5b1074a0fdfd", "request_id": null, "pending_review": false}	2026-11-18 17:36:53.067504+00
06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	attendance.request	c3e3e231-4467-49aa-b003-d3f1e3a0a8f1	["69de7fea-180d-4dc0-8047-21a5fb9106e5", "2026-11-17", "half_day", "2026-11-17 09:00", "2026-11-17 13:00", "Authorized emulator test - correct yesterday to half day", 2]	{"id": "0cc746ab-6af0-4ede-8347-8fecfdf5d824", "kind": "correction", "reason": "Authorized emulator test - correct yesterday to half day", "status": "pending", "record_id": "4c232dca-8698-4320-b6e4-d681fd233762", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T17:51:20.073853+00:00", "decided_at": null, "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "proposed_in": "2026-11-17T03:30:00+00:00", "gps_event_id": null, "proposed_out": "2026-11-17T07:30:00+00:00", "submitted_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "proposed_status": "half_day", "expected_version": 2}	2026-11-18 17:51:20.073853+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	attendance.decide	482bbfbb-b425-4150-ad6f-933eacf5fe83	["0cc746ab-6af0-4ede-8347-8fecfdf5d824", true, "Authorized emulator test - Admin verified four-hour correction"]	{"id": "0cc746ab-6af0-4ede-8347-8fecfdf5d824", "kind": "correction", "reason": "Authorized emulator test - correct yesterday to half day", "status": "approved", "record_id": "4c232dca-8698-4320-b6e4-d681fd233762", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T17:51:20.073853+00:00", "decided_at": "2026-11-19T04:52:58.909068+00:00", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "proposed_in": "2026-11-17T03:30:00+00:00", "gps_event_id": null, "proposed_out": "2026-11-17T07:30:00+00:00", "submitted_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "proposed_status": "half_day", "expected_version": 2}	2026-11-19 04:52:58.909068+00
06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	attendance.request	31185fdf-93d9-49b1-81f8-891d71ba60e8	["69de7fea-180d-4dc0-8047-21a5fb9106e5", "2026-11-17", "half_day", "2026-11-17 09:00", "2026-11-17 17:00", "Authorized emulator rejection test - do not apply proposed extra hours", 3]	{"id": "55d87844-c787-4e7e-927c-a107ef4751c4", "kind": "correction", "reason": "Authorized emulator rejection test - do not apply proposed extra hours", "status": "pending", "record_id": "4c232dca-8698-4320-b6e4-d681fd233762", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-19T05:01:28.851312+00:00", "decided_at": null, "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "proposed_in": "2026-11-17T03:30:00+00:00", "gps_event_id": null, "proposed_out": "2026-11-17T11:30:00+00:00", "submitted_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "proposed_status": "half_day", "expected_version": 3}	2026-11-19 05:01:28.851312+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	attendance.decide	0139d9ec-99ba-428f-862a-300d7444f388	["55d87844-c787-4e7e-927c-a107ef4751c4", false, "Authorized emulator test - reject extra hours and retain approved record"]	{"id": "55d87844-c787-4e7e-927c-a107ef4751c4", "kind": "correction", "reason": "Authorized emulator rejection test - do not apply proposed extra hours", "status": "rejected", "record_id": "4c232dca-8698-4320-b6e4-d681fd233762", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-19T05:01:28.851312+00:00", "decided_at": "2026-11-19T05:02:35.02677+00:00", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "proposed_in": "2026-11-17T03:30:00+00:00", "gps_event_id": null, "proposed_out": "2026-11-17T11:30:00+00:00", "submitted_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "proposed_status": "half_day", "expected_version": 3}	2026-11-19 05:02:35.02677+00
06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	attendance.punch	1e5fdeeb-776e-43fe-ae7f-39dccc1e5b83	["in", 9.9312, 76.2673, 5.0]	{"record": {"id": "910913d4-a806-424b-ad15-8d6a01960225", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-19", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-19T05:06:53.317865+00:00", "updated_at": "2026-11-19T05:06:53.317865+00:00", "updated_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 2, "effective_in": "2026-11-19T05:06:53.341025+00:00", "effective_out": null, "punch_in_local": "2026-11-19 10:36", "worked_minutes": null, "punch_out_local": null, "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "message": "Punch recorded", "event_id": "c2dc8918-9370-4b3c-9e55-7ab87d5a7f84", "request_id": null, "pending_review": false}	2026-11-19 05:06:53.317865+00
06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	attendance.punch	d9f8ec27-5595-4db6-93bd-565926625cab	["out", 9.9312, 76.2673, 5.0]	{"record": {"id": "910913d4-a806-424b-ad15-8d6a01960225", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-19", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-19T05:06:53.317865+00:00", "updated_at": "2026-11-19T05:07:12.612383+00:00", "updated_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 3, "effective_in": "2026-11-19T05:06:53.341025+00:00", "effective_out": "2026-11-19T05:07:12.62149+00:00", "punch_in_local": "2026-11-19 10:36", "worked_minutes": 0, "punch_out_local": "2026-11-19 10:37", "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "message": "Punch recorded", "event_id": "585a1547-c83e-465e-a5d6-dd219d375bb8", "request_id": null, "pending_review": false}	2026-11-19 05:07:12.612383+00
06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	attendance.mark	e869be40-0efe-4062-b229-855d59610bb1	["ae991751-51b1-48af-ac77-59a8d9078e81", "2026-11-25", "present", "he reached on time before", 0]	{"id": "9c6f5dc6-ec3d-48c2-b840-7f32bbdded69", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-25", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-25T14:42:04.699583+00:00", "updated_at": "2026-11-25T14:42:04.699583+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "employee_id": "ae991751-51b1-48af-ac77-59a8d9078e81", "row_version": 2, "effective_in": null, "effective_out": null, "punch_in_local": null, "worked_minutes": null, "punch_out_local": null, "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}	2026-11-25 14:42:04.699583+00
\.


--
-- Data for Name: user_onboarding; Type: TABLE DATA; Schema: app_private; Owner: postgres
--

COPY "app_private"."user_onboarding" ("user_id", "must_set_password", "completed_at") FROM stdin;
\.


--
-- Data for Name: audit_log_entries; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."audit_log_entries" ("instance_id", "id", "payload", "created_at", "ip_address") FROM stdin;
\.


--
-- Data for Name: custom_oauth_providers; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."custom_oauth_providers" ("id", "provider_type", "identifier", "name", "client_id", "client_secret", "acceptable_client_ids", "scopes", "pkce_enabled", "attribute_mapping", "authorization_params", "enabled", "email_optional", "issuer", "discovery_url", "skip_nonce_check", "cached_discovery", "discovery_cached_at", "authorization_url", "token_url", "userinfo_url", "jwks_uri", "created_at", "updated_at", "custom_claims_allowlist") FROM stdin;
\.


--
-- Data for Name: flow_state; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."flow_state" ("id", "user_id", "auth_code", "code_challenge_method", "code_challenge", "provider_type", "provider_access_token", "provider_refresh_token", "created_at", "updated_at", "authentication_method", "auth_code_issued_at", "invite_token", "referrer", "oauth_client_state_id", "linking_target_id", "email_optional") FROM stdin;
\.


--
-- Data for Name: identities; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."identities" ("provider_id", "user_id", "identity_data", "provider", "last_sign_in_at", "created_at", "updated_at", "id") FROM stdin;
dd28a164-8c29-4b5d-b161-117af87f2405	dd28a164-8c29-4b5d-b161-117af87f2405	{"sub": "dd28a164-8c29-4b5d-b161-117af87f2405", "email": "d4dkgamingzone@gmail.com", "email_verified": true, "phone_verified": false}	email	2026-11-07 18:10:30.458862+00	2026-11-07 18:10:30.458934+00	2026-11-07 18:10:30.458934+00	b40fdf74-90ff-4c3f-920d-fa4e67a4bd60
437acbcc-e7bb-4d72-9d9b-9c04c0a68f98	437acbcc-e7bb-4d72-9d9b-9c04c0a68f98	{"sub": "437acbcc-e7bb-4d72-9d9b-9c04c0a68f98", "email": "deepakbhaskaran4@gmail.com", "email_verified": true, "phone_verified": false}	email	2026-11-08 10:26:12.703211+00	2026-11-08 10:26:12.703255+00	2026-11-08 10:26:12.703255+00	f723a94e-0929-4ec1-b12d-1469cda9b5bd
2a1594c1-e55b-4afa-9abb-0b91fd7fc686	2a1594c1-e55b-4afa-9abb-0b91fd7fc686	{"sub": "2a1594c1-e55b-4afa-9abb-0b91fd7fc686", "email": "pickachu9744@gmail.com", "email_verified": true, "phone_verified": false}	email	2026-11-16 08:56:42.514828+00	2026-11-16 08:56:42.514866+00	2026-11-16 08:56:42.514866+00	a979f430-00cc-43bb-aa80-cfe88e30020c
\.


--
-- Data for Name: instances; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."instances" ("id", "uuid", "raw_base_config", "created_at", "updated_at") FROM stdin;
\.


--
-- Data for Name: oauth_clients; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."oauth_clients" ("id", "client_secret_hash", "registration_type", "redirect_uris", "grant_types", "client_name", "client_uri", "logo_uri", "created_at", "updated_at", "deleted_at", "client_type", "token_endpoint_auth_method") FROM stdin;
\.


--
-- Data for Name: sessions; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."sessions" ("id", "user_id", "created_at", "updated_at", "factor_id", "aal", "not_after", "refreshed_at", "user_agent", "ip", "tag", "oauth_client_id", "refresh_token_hmac_key", "refresh_token_counter", "scopes") FROM stdin;
131040aa-1730-42ab-b2ba-3d9a58108c53	dd28a164-8c29-4b5d-b161-117af87f2405	2026-11-20 13:23:10.73915+00	2026-11-22 06:53:32.512516+00	\N	aal1	\N	2026-11-22 06:53:32.512403	Dart/3.12 (dart:io)	106.205.161.51	\N	\N	\N	\N	\N
a5d140e3-82e5-4d43-a501-2ae134d9a9b2	437acbcc-e7bb-4d72-9d9b-9c04c0a68f98	2026-11-25 14:44:31.913136+00	2026-11-25 14:44:31.913136+00	\N	aal1	\N	\N	Dart/3.12 (dart:io)	106.219.68.217	\N	\N	\N	\N	\N
6064d49d-5df8-48e7-a57c-7b70d2b6c190	dd28a164-8c29-4b5d-b161-117af87f2405	2026-11-16 06:43:04.951574+00	2026-11-16 06:43:04.951574+00	\N	aal1	\N	\N	Dart/3.12 (dart:io)	223.188.103.10	\N	\N	\N	\N	\N
a95d1fa8-64c2-452e-b796-d3cbfa8c0a46	dd28a164-8c29-4b5d-b161-117af87f2405	2026-11-16 08:55:53.029597+00	2026-11-16 08:55:53.029597+00	\N	aal1	\N	\N	Dart/3.12 (dart:io)	223.188.103.10	\N	\N	\N	\N	\N
c5dd8ae6-e131-406b-8485-388993753f9d	dd28a164-8c29-4b5d-b161-117af87f2405	2026-11-17 06:03:52.746526+00	2026-11-17 06:03:52.746526+00	\N	aal1	\N	\N	Dart/3.12 (dart:io)	223.188.118.46	\N	\N	\N	\N	\N
3ec133a7-0c7f-409f-9832-ada9109dfd30	2a1594c1-e55b-4afa-9abb-0b91fd7fc686	2026-11-18 04:45:42.535303+00	2026-11-18 06:37:55.347674+00	\N	aal1	\N	2026-11-18 06:37:55.347568	Dart/3.12 (dart:io)	27.63.235.65	\N	\N	\N	\N	\N
\.


--
-- Data for Name: mfa_amr_claims; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."mfa_amr_claims" ("session_id", "created_at", "updated_at", "authentication_method", "id") FROM stdin;
6064d49d-5df8-48e7-a57c-7b70d2b6c190	2026-11-16 06:43:04.960677+00	2026-11-16 06:43:04.960677+00	password	76b7dc7b-519a-419b-b55e-0dd7cae16ca5
a95d1fa8-64c2-452e-b796-d3cbfa8c0a46	2026-11-16 08:55:53.106121+00	2026-11-16 08:55:53.106121+00	password	dbb9dcfb-a364-4698-ba0d-c79cbbf59f96
c5dd8ae6-e131-406b-8485-388993753f9d	2026-11-17 06:03:52.779072+00	2026-11-17 06:03:52.779072+00	password	a1fe6721-e972-45f5-86b8-94576a80b5cc
3ec133a7-0c7f-409f-9832-ada9109dfd30	2026-11-18 04:45:42.537758+00	2026-11-18 04:45:42.537758+00	password	480250c2-103a-4c1a-8e03-460508045e4d
131040aa-1730-42ab-b2ba-3d9a58108c53	2026-11-20 13:23:10.800801+00	2026-11-20 13:23:10.800801+00	password	2d38b227-15f5-4dbe-8e57-e75ff2635384
a5d140e3-82e5-4d43-a501-2ae134d9a9b2	2026-11-25 14:44:31.925034+00	2026-11-25 14:44:31.925034+00	password	2f873d2f-40a1-45ce-866d-706849e1b6a3
\.


--
-- Data for Name: mfa_factors; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."mfa_factors" ("id", "user_id", "friendly_name", "factor_type", "status", "created_at", "updated_at", "secret", "phone", "last_challenged_at", "web_authn_credential", "web_authn_aaguid", "last_webauthn_challenge_data") FROM stdin;
\.


--
-- Data for Name: mfa_challenges; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."mfa_challenges" ("id", "factor_id", "created_at", "verified_at", "ip_address", "otp_code", "web_authn_session_data") FROM stdin;
\.


--
-- Data for Name: mfa_recovery_code_sets; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."mfa_recovery_code_sets" ("id", "user_id", "mfa_factor_id", "failed_verification_count", "verification_locked_until", "created_at", "updated_at") FROM stdin;
\.


--
-- Data for Name: mfa_recovery_codes; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."mfa_recovery_codes" ("id", "mfa_recovery_code_set_id", "code_hash", "consumed_at", "created_at") FROM stdin;
\.


--
-- Data for Name: oauth_authorizations; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."oauth_authorizations" ("id", "authorization_id", "client_id", "user_id", "redirect_uri", "scope", "state", "resource", "code_challenge", "code_challenge_method", "response_type", "status", "authorization_code", "created_at", "expires_at", "approved_at", "nonce") FROM stdin;
\.


--
-- Data for Name: oauth_client_states; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."oauth_client_states" ("id", "provider_type", "code_verifier", "created_at") FROM stdin;
\.


--
-- Data for Name: oauth_consents; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."oauth_consents" ("id", "user_id", "client_id", "scopes", "granted_at", "revoked_at") FROM stdin;
\.


--
-- Data for Name: one_time_tokens; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."one_time_tokens" ("id", "user_id", "token_type", "token_hash", "relates_to", "created_at", "updated_at", "expires_at", "link_token_hash") FROM stdin;
\.


--
-- Data for Name: refresh_tokens; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."refresh_tokens" ("instance_id", "id", "token", "user_id", "revoked", "created_at", "updated_at", "parent", "session_id") FROM stdin;
00000000-0000-0000-0000-000000000000	17	tt45hsaeqtye	dd28a164-8c29-4b5d-b161-117af87f2405	f	2026-11-16 06:43:04.958248+00	2026-11-16 06:43:04.958248+00	\N	6064d49d-5df8-48e7-a57c-7b70d2b6c190
00000000-0000-0000-0000-000000000000	18	vxwtxuwckb4a	dd28a164-8c29-4b5d-b161-117af87f2405	f	2026-11-16 08:55:53.070489+00	2026-11-16 08:55:53.070489+00	\N	a95d1fa8-64c2-452e-b796-d3cbfa8c0a46
00000000-0000-0000-0000-000000000000	59	ake4zmwgirog	dd28a164-8c29-4b5d-b161-117af87f2405	t	2026-11-20 13:23:10.770764+00	2026-11-20 14:32:19.353012+00	\N	131040aa-1730-42ab-b2ba-3d9a58108c53
00000000-0000-0000-0000-000000000000	60	ndi775nz4xuu	dd28a164-8c29-4b5d-b161-117af87f2405	t	2026-11-20 14:32:19.378119+00	2026-11-20 15:31:48.252955+00	ake4zmwgirog	131040aa-1730-42ab-b2ba-3d9a58108c53
00000000-0000-0000-0000-000000000000	61	n75hx6cfwmsq	dd28a164-8c29-4b5d-b161-117af87f2405	t	2026-11-20 15:31:48.269376+00	2026-11-20 16:31:17.379762+00	ndi775nz4xuu	131040aa-1730-42ab-b2ba-3d9a58108c53
00000000-0000-0000-0000-000000000000	62	awtcmp6z3qbo	dd28a164-8c29-4b5d-b161-117af87f2405	t	2026-11-20 16:31:17.400399+00	2026-11-20 17:30:43.20095+00	n75hx6cfwmsq	131040aa-1730-42ab-b2ba-3d9a58108c53
00000000-0000-0000-0000-000000000000	63	lhtzu2gwhled	dd28a164-8c29-4b5d-b161-117af87f2405	t	2026-11-20 17:30:43.223449+00	2026-11-20 18:30:12.708405+00	awtcmp6z3qbo	131040aa-1730-42ab-b2ba-3d9a58108c53
00000000-0000-0000-0000-000000000000	27	k6h6srebi6wx	dd28a164-8c29-4b5d-b161-117af87f2405	f	2026-11-17 06:03:52.763046+00	2026-11-17 06:03:52.763046+00	\N	c5dd8ae6-e131-406b-8485-388993753f9d
00000000-0000-0000-0000-000000000000	64	6zubaywl6zxm	dd28a164-8c29-4b5d-b161-117af87f2405	t	2026-11-20 18:30:12.722115+00	2026-11-21 15:06:17.723014+00	lhtzu2gwhled	131040aa-1730-42ab-b2ba-3d9a58108c53
00000000-0000-0000-0000-000000000000	65	c4arh5njm7be	dd28a164-8c29-4b5d-b161-117af87f2405	t	2026-11-21 15:06:17.745056+00	2026-11-22 05:54:05.494793+00	6zubaywl6zxm	131040aa-1730-42ab-b2ba-3d9a58108c53
00000000-0000-0000-0000-000000000000	30	3ozrgicas776	2a1594c1-e55b-4afa-9abb-0b91fd7fc686	t	2026-11-18 04:45:42.536392+00	2026-11-18 06:37:55.296669+00	\N	3ec133a7-0c7f-409f-9832-ada9109dfd30
00000000-0000-0000-0000-000000000000	31	p5qekine2xfi	2a1594c1-e55b-4afa-9abb-0b91fd7fc686	f	2026-11-18 06:37:55.312564+00	2026-11-18 06:37:55.312564+00	3ozrgicas776	3ec133a7-0c7f-409f-9832-ada9109dfd30
00000000-0000-0000-0000-000000000000	66	tphnq23imkj3	dd28a164-8c29-4b5d-b161-117af87f2405	t	2026-11-22 05:54:05.513706+00	2026-11-22 06:53:32.47882+00	c4arh5njm7be	131040aa-1730-42ab-b2ba-3d9a58108c53
00000000-0000-0000-0000-000000000000	67	ohcliwmlk34p	dd28a164-8c29-4b5d-b161-117af87f2405	f	2026-11-22 06:53:32.49476+00	2026-11-22 06:53:32.49476+00	tphnq23imkj3	131040aa-1730-42ab-b2ba-3d9a58108c53
00000000-0000-0000-0000-000000000000	70	q4bz3fcwyodo	437acbcc-e7bb-4d72-9d9b-9c04c0a68f98	f	2026-11-25 14:44:31.920891+00	2026-11-25 14:44:31.920891+00	\N	a5d140e3-82e5-4d43-a501-2ae134d9a9b2
\.


--
-- Data for Name: sso_providers; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."sso_providers" ("id", "resource_id", "created_at", "updated_at", "disabled") FROM stdin;
\.


--
-- Data for Name: saml_providers; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."saml_providers" ("id", "sso_provider_id", "entity_id", "metadata_xml", "metadata_url", "attribute_mapping", "created_at", "updated_at", "name_id_format", "dedicated_scope") FROM stdin;
\.


--
-- Data for Name: saml_relay_states; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."saml_relay_states" ("id", "sso_provider_id", "request_id", "for_email", "redirect_to", "created_at", "updated_at", "flow_state_id") FROM stdin;
\.


--
-- Data for Name: scim_tokens; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."scim_tokens" ("id", "sso_provider_id", "token_hash", "prefix", "created_at", "expires_at", "revoked_at", "last_used_at") FROM stdin;
\.


--
-- Data for Name: scim_users; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."scim_users" ("id", "sso_provider_id", "user_id", "resource", "created_at", "updated_at", "deleted_at") FROM stdin;
\.


--
-- Data for Name: sso_domains; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."sso_domains" ("id", "sso_provider_id", "domain", "created_at", "updated_at") FROM stdin;
\.


--
-- Data for Name: webauthn_challenges; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."webauthn_challenges" ("id", "user_id", "challenge_type", "session_data", "created_at", "expires_at") FROM stdin;
\.


--
-- Data for Name: webauthn_credentials; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY "auth"."webauthn_credentials" ("id", "user_id", "credential_id", "public_key", "attestation_type", "aaguid", "sign_count", "transports", "backup_eligible", "backed_up", "friendly_name", "created_at", "updated_at", "last_used_at") FROM stdin;
\.


--
-- Data for Name: branches; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."branches" ("id", "company_id", "code", "name", "timezone", "address", "is_active", "row_version", "created_at", "updated_at") FROM stdin;
b4342bcf-faa7-4ccb-8cad-9d97a47e4892	06138f0a-984f-492e-9bab-2ed99610cec9	EMU20261118	Emulator Test Workplace	Asia/Kolkata	\N	t	1	2026-11-18 07:38:11.569575+00	2026-11-18 07:38:11.569575+00
\.


--
-- Data for Name: employees; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."employees" ("id", "company_id", "membership_id", "branch_id", "employee_code", "full_name", "job_title", "employment_type", "hire_date", "end_date", "status", "row_version", "created_at", "updated_at") FROM stdin;
e11ac00d-dcfd-4846-b3b6-d1964cd44447	06138f0a-984f-492e-9bab-2ed99610cec9	\N	\N	EMP001	Deepak N	developer	regular	2026-11-08	2026-11-08	inactive	3	2026-11-08 08:41:24.452917+00	2026-11-08 08:42:07.654198+00
ae991751-51b1-48af-ac77-59a8d9078e81	06138f0a-984f-492e-9bab-2ed99610cec9	\N	\N	EMP002	Felix	Ai developer	contract	2026-11-08	\N	active	1	2026-11-08 08:43:36.136317+00	2026-11-08 08:43:36.136317+00
6f9d5183-7d72-466f-ab8d-b25172e4759c	06138f0a-984f-492e-9bab-2ed99610cec9	\N	\N	EMP003	Nakul	editor	regular	2026-11-16	2026-11-16	inactive	2	2026-11-16 06:18:35.987134+00	2026-11-16 06:20:38.608869+00
69de7fea-180d-4dc0-8047-21a5fb9106e5	06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	b4342bcf-faa7-4ccb-8cad-9d97a47e4892	EMP004	Nakul C	editor	regular	2026-11-16	\N	active	3	2026-11-16 06:21:43.903515+00	2026-11-18 07:44:55.126111+00
\.


--
-- Data for Name: attendance_records; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."attendance_records" ("id", "company_id", "employee_id", "work_date", "timezone", "status", "effective_in", "effective_out", "expected_minutes", "max_session_minutes", "row_version", "locked_at", "updated_by", "created_at", "updated_at") FROM stdin;
6e29c4a5-29b7-4037-b337-56385079c353	06138f0a-984f-492e-9bab-2ed99610cec9	69de7fea-180d-4dc0-8047-21a5fb9106e5	2026-11-18	Asia/Kolkata	present	2026-11-18 17:35:30.749623+00	2026-11-18 17:36:53.078697+00	480	1440	3	\N	27cd8891-3ac7-4060-90b0-9175dcb29d09	2026-11-18 17:35:30.726086+00	2026-11-18 17:36:53.067504+00
4c232dca-8698-4320-b6e4-d681fd233762	06138f0a-984f-492e-9bab-2ed99610cec9	69de7fea-180d-4dc0-8047-21a5fb9106e5	2026-11-17	Asia/Kolkata	half_day	2026-11-17 03:30:00+00	2026-11-17 07:30:00+00	480	1440	3	\N	0e7942a4-57d2-4189-82e0-87bff0c6f372	2026-11-18 07:46:55.65649+00	2026-11-19 04:52:58.909068+00
910913d4-a806-424b-ad15-8d6a01960225	06138f0a-984f-492e-9bab-2ed99610cec9	69de7fea-180d-4dc0-8047-21a5fb9106e5	2026-11-19	Asia/Kolkata	present	2026-11-19 05:06:53.341025+00	2026-11-19 05:07:12.62149+00	480	1440	3	\N	27cd8891-3ac7-4060-90b0-9175dcb29d09	2026-11-19 05:06:53.317865+00	2026-11-19 05:07:12.612383+00
9c6f5dc6-ec3d-48c2-b840-7f32bbdded69	06138f0a-984f-492e-9bab-2ed99610cec9	ae991751-51b1-48af-ac77-59a8d9078e81	2026-11-25	Asia/Kolkata	present	\N	\N	480	1440	2	\N	0e7942a4-57d2-4189-82e0-87bff0c6f372	2026-11-25 14:42:04.699583+00	2026-11-25 14:42:04.699583+00
\.


--
-- Data for Name: attendance_gps_events; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."attendance_gps_events" ("id", "company_id", "record_id", "employee_id", "actor_id", "kind", "occurred_at", "latitude", "longitude", "accuracy_m", "workplace_branch_id", "workplace_latitude", "workplace_longitude", "workplace_radius_m", "distance_m", "exception_reason") FROM stdin;
1d8e56fb-5aea-4bf2-b0e4-e7b839e44f8d	06138f0a-984f-492e-9bab-2ed99610cec9	6e29c4a5-29b7-4037-b337-56385079c353	69de7fea-180d-4dc0-8047-21a5fb9106e5	27cd8891-3ac7-4060-90b0-9175dcb29d09	in	2026-11-18 17:35:30.749623+00	9.9312	76.2673	5.0	b4342bcf-faa7-4ccb-8cad-9d97a47e4892	9.9312	76.2673	150.0	0.00	\N
80e35d31-b9a2-4382-8876-5b1074a0fdfd	06138f0a-984f-492e-9bab-2ed99610cec9	6e29c4a5-29b7-4037-b337-56385079c353	69de7fea-180d-4dc0-8047-21a5fb9106e5	27cd8891-3ac7-4060-90b0-9175dcb29d09	out	2026-11-18 17:36:53.078697+00	9.9312	76.2673	5.0	b4342bcf-faa7-4ccb-8cad-9d97a47e4892	9.9312	76.2673	150.0	0.00	\N
c2dc8918-9370-4b3c-9e55-7ab87d5a7f84	06138f0a-984f-492e-9bab-2ed99610cec9	910913d4-a806-424b-ad15-8d6a01960225	69de7fea-180d-4dc0-8047-21a5fb9106e5	27cd8891-3ac7-4060-90b0-9175dcb29d09	in	2026-11-19 05:06:53.341025+00	9.9312	76.2673	5.0	b4342bcf-faa7-4ccb-8cad-9d97a47e4892	9.9312	76.2673	150.0	0.00	\N
585a1547-c83e-465e-a5d6-dd219d375bb8	06138f0a-984f-492e-9bab-2ed99610cec9	910913d4-a806-424b-ad15-8d6a01960225	69de7fea-180d-4dc0-8047-21a5fb9106e5	27cd8891-3ac7-4060-90b0-9175dcb29d09	out	2026-11-19 05:07:12.62149+00	9.9312	76.2673	5.0	b4342bcf-faa7-4ccb-8cad-9d97a47e4892	9.9312	76.2673	150.0	0.00	\N
\.


--
-- Data for Name: attendance_requests; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."attendance_requests" ("id", "company_id", "record_id", "employee_id", "kind", "status", "proposed_status", "proposed_in", "proposed_out", "gps_event_id", "expected_version", "reason", "submitted_by", "created_at", "decided_at") FROM stdin;
0cc746ab-6af0-4ede-8347-8fecfdf5d824	06138f0a-984f-492e-9bab-2ed99610cec9	4c232dca-8698-4320-b6e4-d681fd233762	69de7fea-180d-4dc0-8047-21a5fb9106e5	correction	approved	half_day	2026-11-17 03:30:00+00	2026-11-17 07:30:00+00	\N	2	Authorized emulator test - correct yesterday to half day	27cd8891-3ac7-4060-90b0-9175dcb29d09	2026-11-18 17:51:20.073853+00	2026-11-19 04:52:58.909068+00
55d87844-c787-4e7e-927c-a107ef4751c4	06138f0a-984f-492e-9bab-2ed99610cec9	4c232dca-8698-4320-b6e4-d681fd233762	69de7fea-180d-4dc0-8047-21a5fb9106e5	correction	rejected	half_day	2026-11-17 03:30:00+00	2026-11-17 11:30:00+00	\N	3	Authorized emulator rejection test - do not apply proposed extra hours	27cd8891-3ac7-4060-90b0-9175dcb29d09	2026-11-19 05:01:28.851312+00	2026-11-19 05:02:35.02677+00
\.


--
-- Data for Name: attendance_approvals; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."attendance_approvals" ("id", "company_id", "request_id", "employee_id", "decided_by", "decision", "reason", "created_at") FROM stdin;
efbeb868-d605-4277-886d-58b24bbf110e	06138f0a-984f-492e-9bab-2ed99610cec9	0cc746ab-6af0-4ede-8347-8fecfdf5d824	69de7fea-180d-4dc0-8047-21a5fb9106e5	0e7942a4-57d2-4189-82e0-87bff0c6f372	approved	Authorized emulator test - Admin verified four-hour correction	2026-11-19 04:52:58.909068+00
9b2832dd-a62f-4cfe-b304-d85251b58acd	06138f0a-984f-492e-9bab-2ed99610cec9	55d87844-c787-4e7e-927c-a107ef4751c4	69de7fea-180d-4dc0-8047-21a5fb9106e5	0e7942a4-57d2-4189-82e0-87bff0c6f372	rejected	Authorized emulator test - reject extra hours and retain approved record	2026-11-19 05:02:35.02677+00
\.


--
-- Data for Name: attendance_manual_sessions; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."attendance_manual_sessions" ("id", "company_id", "employee_id", "record_id", "submitted_by", "punch_in_at", "punch_out_at", "closed_at", "reason", "request_id") FROM stdin;
\.


--
-- Data for Name: attendance_shifts; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."attendance_shifts" ("id", "company_id", "name", "expected_minutes", "max_session_minutes") FROM stdin;
117224f9-2cc0-42ab-a971-050ac367316e	06138f0a-984f-492e-9bab-2ed99610cec9	Daily attendance target	480	1440
\.


--
-- Data for Name: attendance_policies; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."attendance_policies" ("company_id", "shift_id", "gps_enabled", "max_accuracy_m", "row_version", "updated_by", "updated_at", "manual_enabled") FROM stdin;
06138f0a-984f-492e-9bab-2ed99610cec9	117224f9-2cc0-42ab-a971-050ac367316e	t	100.0	1	0e7942a4-57d2-4189-82e0-87bff0c6f372	2026-11-18 07:42:02.493098+00	f
\.


--
-- Data for Name: attendance_sessions; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."attendance_sessions" ("id", "company_id", "record_id", "employee_id", "punch_in_at", "punch_out_at", "closed_at", "in_event_id", "out_event_id") FROM stdin;
6ec7a883-f6a5-4823-9372-902b1fbb10f2	06138f0a-984f-492e-9bab-2ed99610cec9	6e29c4a5-29b7-4037-b337-56385079c353	69de7fea-180d-4dc0-8047-21a5fb9106e5	2026-11-18 17:35:30.749623+00	2026-11-18 17:36:53.078697+00	2026-11-18 17:36:53.078697+00	1d8e56fb-5aea-4bf2-b0e4-e7b839e44f8d	80e35d31-b9a2-4382-8876-5b1074a0fdfd
e7e64062-9a83-4a2d-8626-04f35f67d6aa	06138f0a-984f-492e-9bab-2ed99610cec9	910913d4-a806-424b-ad15-8d6a01960225	69de7fea-180d-4dc0-8047-21a5fb9106e5	2026-11-19 05:06:53.341025+00	2026-11-19 05:07:12.62149+00	2026-11-19 05:07:12.62149+00	c2dc8918-9370-4b3c-9e55-7ab87d5a7f84	585a1547-c83e-465e-a5d6-dd219d375bb8
\.


--
-- Data for Name: attendance_workplaces; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."attendance_workplaces" ("company_id", "branch_id", "latitude", "longitude", "radius_m", "is_active", "row_version", "updated_by", "updated_at") FROM stdin;
06138f0a-984f-492e-9bab-2ed99610cec9	b4342bcf-faa7-4ccb-8cad-9d97a47e4892	9.9312	76.2673	150.0	t	1	0e7942a4-57d2-4189-82e0-87bff0c6f372	2026-11-18 07:43:07.276198+00
\.


--
-- Data for Name: audit_events; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."audit_events" ("id", "company_id", "actor_membership_id", "action", "subject_id", "details", "created_at") FROM stdin;
25a34179-157c-4313-bd3b-286dac6f3759	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	company.bootstrapped	06138f0a-984f-492e-9bab-2ed99610cec9	{}	2026-11-07 18:30:10.48477+00
a0fcdd5b-b9cc-473e-81a3-f0e84306b5a0	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	employee.created	e11ac00d-dcfd-4846-b3b6-d1964cd44447	{"branch_id": null, "row_version": 1, "manager_membership_id": null}	2026-11-08 08:41:24.452917+00
d5b6b306-f22a-4801-ad79-845c1e7b953c	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	employee.updated	e11ac00d-dcfd-4846-b3b6-d1964cd44447	{"branch_id": null, "row_version": 2, "manager_membership_id": null}	2026-11-08 08:41:39.59959+00
166437d1-31b4-42a0-bc88-8ac541d878be	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	employee.deactivated	e11ac00d-dcfd-4846-b3b6-d1964cd44447	{}	2026-11-08 08:42:07.654198+00
c38bfa80-52b3-446b-803f-5e7a1b93947f	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	employee.created	ae991751-51b1-48af-ac77-59a8d9078e81	{"branch_id": null, "row_version": 1, "manager_membership_id": null}	2026-11-08 08:43:36.136317+00
6ae6a9ee-779c-4e91-a9a7-246980d2bbef	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	invitation.prepared	e5a30491-a494-474b-b0bd-52ce09c1d50b	{"role": "manager", "employee_id": null}	2026-11-08 10:26:10.740426+00
5455d9ea-a055-4997-8925-c599c80933e6	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	invitation.revoked	e5a30491-a494-474b-b0bd-52ce09c1d50b	{}	2026-11-11 06:32:40.285081+00
26e5a180-eaa0-4c6d-b628-168caec42861	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	invitation.prepared	c4be8498-c2a8-4664-96d1-c44336218926	{"role": "manager", "employee_id": null}	2026-11-11 06:32:52.725292+00
7e695101-0db4-4886-9d8d-ec3a880cd4c4	06138f0a-984f-492e-9bab-2ed99610cec9	d471f662-5e5b-4f30-baf4-4909f0661f6e	invitation.accepted	c4be8498-c2a8-4664-96d1-c44336218926	{"invited_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "employee_id": null}	2026-11-11 06:46:16.220949+00
00933904-e222-46c5-9d01-5b8b7ead7102	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	employee.created	6f9d5183-7d72-466f-ab8d-b25172e4759c	{"branch_id": null, "row_version": 1, "manager_membership_id": "d471f662-5e5b-4f30-baf4-4909f0661f6e"}	2026-11-16 06:18:35.987134+00
cd830bdd-75e6-48ad-84b5-a1bc703d0990	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	invitation.prepared	0d55e2d4-844b-47d5-ae27-4204c9b4f575	{"role": "employee", "employee_id": "6f9d5183-7d72-466f-ab8d-b25172e4759c"}	2026-11-16 06:20:05.146256+00
797bc7ca-847f-44a1-99e9-5cd14b7d51cc	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	employee.deactivated	6f9d5183-7d72-466f-ab8d-b25172e4759c	{}	2026-11-16 06:20:38.608869+00
deb849d4-d4cd-45c3-89b0-73ba37352f44	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	employee.created	69de7fea-180d-4dc0-8047-21a5fb9106e5	{"branch_id": null, "row_version": 1, "manager_membership_id": "d471f662-5e5b-4f30-baf4-4909f0661f6e"}	2026-11-16 06:21:43.903515+00
0a2eb8fd-c9c7-43d2-8d01-d10cfd76eb51	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	invitation.prepared	837bd665-1fd3-49ed-b6cf-aef311b2f4fd	{"role": "employee", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5"}	2026-11-16 06:21:49.527324+00
320bb298-49cc-423c-ac00-76227a9a5205	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	invitation.revoked	837bd665-1fd3-49ed-b6cf-aef311b2f4fd	{}	2026-11-16 10:04:59.27787+00
f4b7399a-5645-48cb-82b6-897a3dbba9ef	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	invitation.prepared	0cac7a20-a079-4dba-ba6d-f8a20db960c2	{"role": "employee", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5"}	2026-11-16 10:05:38.230669+00
814d0090-3dee-4ffc-87f4-0873425302ad	06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	invitation.accepted	0cac7a20-a079-4dba-ba6d-f8a20db960c2	{"invited_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5"}	2026-11-16 10:06:50.301+00
ac4f346b-49d0-4fa9-b89c-8513ab35b736	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	branch.created	b4342bcf-faa7-4ccb-8cad-9d97a47e4892	{}	2026-11-18 07:38:11.569575+00
34d65593-7b6e-4c70-9eeb-f345efa821db	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	attendance.policy_saved	117224f9-2cc0-42ab-a971-050ac367316e	{"shift_id": "117224f9-2cc0-42ab-a971-050ac367316e", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "updated_at": "2026-11-18T07:42:02.493098+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "gps_enabled": true, "row_version": 1, "max_accuracy_m": 100.0}	2026-11-18 07:42:02.493098+00
a4a15863-6e4f-4d95-a252-ada1fb20e6ff	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	attendance.workplace_saved	b4342bcf-faa7-4ccb-8cad-9d97a47e4892	{"latitude": 9.9312, "radius_m": 150.0, "branch_id": "b4342bcf-faa7-4ccb-8cad-9d97a47e4892", "is_active": true, "longitude": 76.2673, "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "updated_at": "2026-11-18T07:43:07.276198+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "row_version": 1}	2026-11-18 07:43:07.276198+00
fcfa2839-95cb-4de7-9bf7-84326644d825	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	employee.updated	69de7fea-180d-4dc0-8047-21a5fb9106e5	{"branch_id": "b4342bcf-faa7-4ccb-8cad-9d97a47e4892", "row_version": 3, "manager_membership_id": "d471f662-5e5b-4f30-baf4-4909f0661f6e"}	2026-11-18 07:44:55.126111+00
81f487ea-bdf2-498f-b418-7ec16926a3cb	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	attendance.marked	4c232dca-8698-4320-b6e4-d681fd233762	{"after": {"id": "4c232dca-8698-4320-b6e4-d681fd233762", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-17", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T07:46:55.65649+00:00", "updated_at": "2026-11-18T07:46:55.65649+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 2, "effective_in": null, "effective_out": null, "punch_in_local": null, "worked_minutes": null, "punch_out_local": null, "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "before": {"id": "4c232dca-8698-4320-b6e4-d681fd233762", "status": "unmarked", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-17", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T07:46:55.65649+00:00", "updated_at": "2026-11-18T07:46:55.65649+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 1, "effective_in": null, "effective_out": null, "punch_in_local": null, "worked_minutes": null, "punch_out_local": null, "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "reason": "Authorized emulator test - manual attendance"}	2026-11-18 07:46:55.65649+00
adcfe406-843a-41a6-b4c2-991d27495303	06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	attendance.gps_recorded	6e29c4a5-29b7-4037-b337-56385079c353	{"record": {"id": "6e29c4a5-29b7-4037-b337-56385079c353", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-18", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T17:35:30.726086+00:00", "updated_at": "2026-11-18T17:35:30.726086+00:00", "updated_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 2, "effective_in": "2026-11-18T17:35:30.749623+00:00", "effective_out": null, "punch_in_local": "2026-11-18 23:05", "worked_minutes": null, "punch_out_local": null, "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "message": "Punch recorded", "event_id": "1d8e56fb-5aea-4bf2-b0e4-e7b839e44f8d", "request_id": null, "pending_review": false}	2026-11-18 17:35:30.726086+00
dac94f19-61c8-461d-9947-307703158930	06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	attendance.gps_recorded	6e29c4a5-29b7-4037-b337-56385079c353	{"record": {"id": "6e29c4a5-29b7-4037-b337-56385079c353", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-18", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T17:35:30.726086+00:00", "updated_at": "2026-11-18T17:36:53.067504+00:00", "updated_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 3, "effective_in": "2026-11-18T17:35:30.749623+00:00", "effective_out": "2026-11-18T17:36:53.078697+00:00", "punch_in_local": "2026-11-18 23:05", "worked_minutes": 1, "punch_out_local": "2026-11-18 23:06", "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "message": "Punch recorded", "event_id": "80e35d31-b9a2-4382-8876-5b1074a0fdfd", "request_id": null, "pending_review": false}	2026-11-18 17:36:53.067504+00
c2bdc471-6f7c-4b86-b009-6b902a24b259	06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	attendance.correction_requested	0cc746ab-6af0-4ede-8347-8fecfdf5d824	{"id": "0cc746ab-6af0-4ede-8347-8fecfdf5d824", "kind": "correction", "reason": "Authorized emulator test - correct yesterday to half day", "status": "pending", "record_id": "4c232dca-8698-4320-b6e4-d681fd233762", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T17:51:20.073853+00:00", "decided_at": null, "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "proposed_in": "2026-11-17T03:30:00+00:00", "gps_event_id": null, "proposed_out": "2026-11-17T07:30:00+00:00", "submitted_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "proposed_status": "half_day", "expected_version": 2}	2026-11-18 17:51:20.073853+00
7fa56070-588d-4152-8146-dd97c828b97d	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	attendance.request_decided	0cc746ab-6af0-4ede-8347-8fecfdf5d824	{"after": {"id": "4c232dca-8698-4320-b6e4-d681fd233762", "status": "half_day", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-17", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T07:46:55.65649+00:00", "updated_at": "2026-11-19T04:52:58.909068+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 3, "effective_in": "2026-11-17T03:30:00+00:00", "effective_out": "2026-11-17T07:30:00+00:00", "punch_in_local": "2026-11-17 09:00", "worked_minutes": 240, "punch_out_local": "2026-11-17 13:00", "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "before": {"id": "4c232dca-8698-4320-b6e4-d681fd233762", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-17", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T07:46:55.65649+00:00", "updated_at": "2026-11-18T07:46:55.65649+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 2, "effective_in": null, "effective_out": null, "punch_in_local": null, "worked_minutes": null, "punch_out_local": null, "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "reason": "Authorized emulator test - Admin verified four-hour correction", "request": {"id": "0cc746ab-6af0-4ede-8347-8fecfdf5d824", "kind": "correction", "reason": "Authorized emulator test - correct yesterday to half day", "status": "approved", "record_id": "4c232dca-8698-4320-b6e4-d681fd233762", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T17:51:20.073853+00:00", "decided_at": "2026-11-19T04:52:58.909068+00:00", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "proposed_in": "2026-11-17T03:30:00+00:00", "gps_event_id": null, "proposed_out": "2026-11-17T07:30:00+00:00", "submitted_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "proposed_status": "half_day", "expected_version": 2}}	2026-11-19 04:52:58.909068+00
839e98b9-0589-40aa-a2bf-cc6d374d7e93	06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	attendance.correction_requested	55d87844-c787-4e7e-927c-a107ef4751c4	{"id": "55d87844-c787-4e7e-927c-a107ef4751c4", "kind": "correction", "reason": "Authorized emulator rejection test - do not apply proposed extra hours", "status": "pending", "record_id": "4c232dca-8698-4320-b6e4-d681fd233762", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-19T05:01:28.851312+00:00", "decided_at": null, "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "proposed_in": "2026-11-17T03:30:00+00:00", "gps_event_id": null, "proposed_out": "2026-11-17T11:30:00+00:00", "submitted_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "proposed_status": "half_day", "expected_version": 3}	2026-11-19 05:01:28.851312+00
45f2e6b0-c049-43eb-9907-2997a6f348a1	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	attendance.request_decided	55d87844-c787-4e7e-927c-a107ef4751c4	{"after": {"id": "4c232dca-8698-4320-b6e4-d681fd233762", "status": "half_day", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-17", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T07:46:55.65649+00:00", "updated_at": "2026-11-19T04:52:58.909068+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 3, "effective_in": "2026-11-17T03:30:00+00:00", "effective_out": "2026-11-17T07:30:00+00:00", "punch_in_local": "2026-11-17 09:00", "worked_minutes": 240, "punch_out_local": "2026-11-17 13:00", "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "before": {"id": "4c232dca-8698-4320-b6e4-d681fd233762", "status": "half_day", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-17", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-18T07:46:55.65649+00:00", "updated_at": "2026-11-19T04:52:58.909068+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 3, "effective_in": "2026-11-17T03:30:00+00:00", "effective_out": "2026-11-17T07:30:00+00:00", "punch_in_local": "2026-11-17 09:00", "worked_minutes": 240, "punch_out_local": "2026-11-17 13:00", "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "reason": "Authorized emulator test - reject extra hours and retain approved record", "request": {"id": "55d87844-c787-4e7e-927c-a107ef4751c4", "kind": "correction", "reason": "Authorized emulator rejection test - do not apply proposed extra hours", "status": "rejected", "record_id": "4c232dca-8698-4320-b6e4-d681fd233762", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-19T05:01:28.851312+00:00", "decided_at": "2026-11-19T05:02:35.02677+00:00", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "proposed_in": "2026-11-17T03:30:00+00:00", "gps_event_id": null, "proposed_out": "2026-11-17T11:30:00+00:00", "submitted_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "proposed_status": "half_day", "expected_version": 3}}	2026-11-19 05:02:35.02677+00
58afbd20-ce12-42e9-b74d-4c2bcc441004	06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	attendance.gps_recorded	910913d4-a806-424b-ad15-8d6a01960225	{"record": {"id": "910913d4-a806-424b-ad15-8d6a01960225", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-19", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-19T05:06:53.317865+00:00", "updated_at": "2026-11-19T05:06:53.317865+00:00", "updated_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 2, "effective_in": "2026-11-19T05:06:53.341025+00:00", "effective_out": null, "punch_in_local": "2026-11-19 10:36", "worked_minutes": null, "punch_out_local": null, "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "message": "Punch recorded", "event_id": "c2dc8918-9370-4b3c-9e55-7ab87d5a7f84", "request_id": null, "pending_review": false}	2026-11-19 05:06:53.317865+00
99340f7a-584c-4b36-b5e7-5400af069f80	06138f0a-984f-492e-9bab-2ed99610cec9	27cd8891-3ac7-4060-90b0-9175dcb29d09	attendance.gps_recorded	910913d4-a806-424b-ad15-8d6a01960225	{"record": {"id": "910913d4-a806-424b-ad15-8d6a01960225", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-19", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-19T05:06:53.317865+00:00", "updated_at": "2026-11-19T05:07:12.612383+00:00", "updated_by": "27cd8891-3ac7-4060-90b0-9175dcb29d09", "employee_id": "69de7fea-180d-4dc0-8047-21a5fb9106e5", "row_version": 3, "effective_in": "2026-11-19T05:06:53.341025+00:00", "effective_out": "2026-11-19T05:07:12.62149+00:00", "punch_in_local": "2026-11-19 10:36", "worked_minutes": 0, "punch_out_local": "2026-11-19 10:37", "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "message": "Punch recorded", "event_id": "585a1547-c83e-465e-a5d6-dd219d375bb8", "request_id": null, "pending_review": false}	2026-11-19 05:07:12.612383+00
2be97634-d184-4cdb-9e56-386625eda1df	06138f0a-984f-492e-9bab-2ed99610cec9	0e7942a4-57d2-4189-82e0-87bff0c6f372	attendance.marked	9c6f5dc6-ec3d-48c2-b840-7f32bbdded69	{"after": {"id": "9c6f5dc6-ec3d-48c2-b840-7f32bbdded69", "status": "present", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-25", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-25T14:42:04.699583+00:00", "updated_at": "2026-11-25T14:42:04.699583+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "employee_id": "ae991751-51b1-48af-ac77-59a8d9078e81", "row_version": 2, "effective_in": null, "effective_out": null, "punch_in_local": null, "worked_minutes": null, "punch_out_local": null, "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "before": {"id": "9c6f5dc6-ec3d-48c2-b840-7f32bbdded69", "status": "unmarked", "timezone": "Asia/Kolkata", "locked_at": null, "work_date": "2026-11-25", "company_id": "06138f0a-984f-492e-9bab-2ed99610cec9", "created_at": "2026-11-25T14:42:04.699583+00:00", "updated_at": "2026-11-25T14:42:04.699583+00:00", "updated_by": "0e7942a4-57d2-4189-82e0-87bff0c6f372", "employee_id": "ae991751-51b1-48af-ac77-59a8d9078e81", "row_version": 1, "effective_in": null, "effective_out": null, "punch_in_local": null, "worked_minutes": null, "punch_out_local": null, "expected_minutes": 480, "overtime_minutes": 0, "max_session_minutes": 1440}, "reason": "he reached on time before"}	2026-11-25 14:42:04.699583+00
\.


--
-- Data for Name: company_holidays; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."company_holidays" ("id", "company_id", "holiday_date", "name", "row_version", "created_by") FROM stdin;
\.


--
-- Data for Name: employee_invitations; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."employee_invitations" ("id", "company_id", "employee_id", "email", "role", "status", "delivery_status", "invited_by", "accepted_membership_id", "expires_at", "created_at", "accepted_at", "delivery_lease_until", "delivery_attempts") FROM stdin;
e5a30491-a494-474b-b0bd-52ce09c1d50b	06138f0a-984f-492e-9bab-2ed99610cec9	\N	deepakbhaskaran4@gmail.com	manager	revoked	sent	0e7942a4-57d2-4189-82e0-87bff0c6f372	\N	2026-11-15 10:26:10.740426+00	2026-11-08 10:26:10.740426+00	\N	\N	1
c4be8498-c2a8-4664-96d1-c44336218926	06138f0a-984f-492e-9bab-2ed99610cec9	\N	deepakbhaskaran4@gmail.com	manager	accepted	existing_account	0e7942a4-57d2-4189-82e0-87bff0c6f372	d471f662-5e5b-4f30-baf4-4909f0661f6e	2026-11-18 06:32:52.725292+00	2026-11-11 06:32:52.725292+00	2026-11-11 06:46:16.220949+00	\N	1
0d55e2d4-844b-47d5-ae27-4204c9b4f575	06138f0a-984f-492e-9bab-2ed99610cec9	6f9d5183-7d72-466f-ab8d-b25172e4759c	pickachu9744@gmail.com	employee	revoked	failed	0e7942a4-57d2-4189-82e0-87bff0c6f372	\N	2026-11-23 06:20:05.146256+00	2026-11-16 06:20:05.146256+00	\N	\N	3
837bd665-1fd3-49ed-b6cf-aef311b2f4fd	06138f0a-984f-492e-9bab-2ed99610cec9	69de7fea-180d-4dc0-8047-21a5fb9106e5	pickachu9744@gmail.com	employee	revoked	sent	0e7942a4-57d2-4189-82e0-87bff0c6f372	\N	2026-11-23 06:21:49.527324+00	2026-11-16 06:21:49.527324+00	\N	\N	6
0cac7a20-a079-4dba-ba6d-f8a20db960c2	06138f0a-984f-492e-9bab-2ed99610cec9	69de7fea-180d-4dc0-8047-21a5fb9106e5	pickachu9744@gmail.com	employee	accepted	existing_account	0e7942a4-57d2-4189-82e0-87bff0c6f372	27cd8891-3ac7-4060-90b0-9175dcb29d09	2026-11-23 10:05:38.230669+00	2026-11-16 10:05:38.230669+00	2026-11-16 10:06:50.301+00	\N	1
\.


--
-- Data for Name: employee_private; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."employee_private" ("employee_id", "company_id", "email", "phone", "updated_at") FROM stdin;
e11ac00d-dcfd-4846-b3b6-d1964cd44447	06138f0a-984f-492e-9bab-2ed99610cec9	deepakbhaskaran4@gmail.com	9744260689	2026-11-08 08:41:39.59959+00
ae991751-51b1-48af-ac77-59a8d9078e81	06138f0a-984f-492e-9bab-2ed99610cec9	deepakbhaskaran4@gmail.com	9744260689	2026-11-08 08:43:36.136317+00
6f9d5183-7d72-466f-ab8d-b25172e4759c	06138f0a-984f-492e-9bab-2ed99610cec9	deepakbhaskaran4@gmail.com	9744260689	2026-11-16 06:18:35.987134+00
69de7fea-180d-4dc0-8047-21a5fb9106e5	06138f0a-984f-492e-9bab-2ed99610cec9	pickachu9744@gmail.com	9744260689	2026-11-18 07:44:55.126111+00
\.


--
-- Data for Name: leave_types; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."leave_types" ("id", "company_id", "code", "name") FROM stdin;
\.


--
-- Data for Name: leave_policy_versions; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."leave_policy_versions" ("id", "company_id", "type_id", "version", "effective_from", "effective_to", "paid", "balance_required", "allow_negative", "annual_entitlement", "accrual_frequency", "carry_forward_limit", "maximum_balance", "expiry_days", "minimum_service_days", "minimum_notice_days", "document_required", "half_day_allowed", "approval_route", "admin_override_allowed", "count_weekly_offs", "count_holidays", "created_by", "created_at") FROM stdin;
\.


--
-- Data for Name: leave_accounts; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."leave_accounts" ("id", "company_id", "employee_id", "policy_id", "type_id", "cycle_start", "cycle_end", "created_by", "created_at") FROM stdin;
\.


--
-- Data for Name: leave_attachments; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."leave_attachments" ("id", "company_id", "employee_id", "uploaded_by", "object_name", "original_name", "content_type", "byte_size", "created_at") FROM stdin;
\.


--
-- Data for Name: leave_requests; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."leave_requests" ("id", "company_id", "employee_id", "account_id", "start_date", "end_date", "day_part", "units", "status", "current_step", "reason", "attachment_id", "policy_snapshot", "submitted_by", "created_at", "row_version") FROM stdin;
\.


--
-- Data for Name: leave_decisions; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."leave_decisions" ("id", "company_id", "employee_id", "request_id", "step", "decision", "actor_id", "reason", "created_at") FROM stdin;
\.


--
-- Data for Name: leave_ledger; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."leave_ledger" ("id", "company_id", "employee_id", "account_id", "request_id", "kind", "balance_delta", "reserved_delta", "effective_date", "source_key", "reason", "actor_id", "created_at") FROM stdin;
\.


--
-- Data for Name: leave_request_days; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."leave_request_days" ("id", "company_id", "employee_id", "request_id", "work_date", "day_part", "units", "paid", "state") FROM stdin;
\.


--
-- Data for Name: manager_assignments; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."manager_assignments" ("id", "company_id", "employee_id", "manager_membership_id", "assigned_at", "ended_at", "assigned_by") FROM stdin;
00d3a1af-fdd5-4c5a-8ded-18089ac03e96	06138f0a-984f-492e-9bab-2ed99610cec9	6f9d5183-7d72-466f-ab8d-b25172e4759c	d471f662-5e5b-4f30-baf4-4909f0661f6e	2026-11-16 06:18:35.987134+00	2026-11-16 06:20:38.608869+00	0e7942a4-57d2-4189-82e0-87bff0c6f372
9a84ba61-4462-4780-a852-a6d4ed78e3c7	06138f0a-984f-492e-9bab-2ed99610cec9	69de7fea-180d-4dc0-8047-21a5fb9106e5	d471f662-5e5b-4f30-baf4-4909f0661f6e	2026-11-16 06:21:43.903515+00	\N	0e7942a4-57d2-4189-82e0-87bff0c6f372
\.


--
-- Data for Name: payroll_policies; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."payroll_policies" ("id", "company_id", "version", "effective_from", "effective_to", "monthly_divisor", "paid_weekly_offs", "paid_holidays", "daily_hours", "currency_scale", "rounding", "finalization_enabled", "statutory_reviewed", "separate_reviewer", "rules_note", "created_by", "created_at") FROM stdin;
\.


--
-- Data for Name: payroll_periods; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."payroll_periods" ("id", "company_id", "start_date", "end_date", "policy_id", "status", "revision", "row_version", "reviewed_by", "finalized_by", "finalized_at", "created_by", "created_at") FROM stdin;
\.


--
-- Data for Name: payroll_items; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."payroll_items" ("id", "company_id", "period_id", "employee_id", "revision", "gross", "deductions", "net", "currency", "currency_scale", "snapshot", "lines", "blockers", "source_hash", "created_at") FROM stdin;
\.


--
-- Data for Name: payroll_period_employees; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."payroll_period_employees" ("company_id", "period_id", "employee_id") FROM stdin;
\.


--
-- Data for Name: payroll_adjustments; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."payroll_adjustments" ("id", "company_id", "period_id", "employee_id", "kind", "category", "quantity", "unit_rate", "reason", "source_item_id", "created_by", "created_at") FROM stdin;
\.


--
-- Data for Name: payroll_adjustment_voids; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."payroll_adjustment_voids" ("adjustment_id", "company_id", "employee_id", "reason", "created_by", "created_at") FROM stdin;
\.


--
-- Data for Name: payroll_payments; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."payroll_payments" ("id", "company_id", "employee_id", "item_id", "amount", "method", "reference", "paid_on", "reverses_id", "reason", "recorded_by", "created_at") FROM stdin;
\.


--
-- Data for Name: payroll_payslips; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."payroll_payslips" ("item_id", "company_id", "employee_id", "object_name", "snapshot_hash", "created_at") FROM stdin;
\.


--
-- Data for Name: payroll_reviews; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."payroll_reviews" ("id", "company_id", "period_id", "revision", "kind", "actor_id", "reason", "created_at") FROM stdin;
\.


--
-- Data for Name: salary_agreements; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."salary_agreements" ("id", "company_id", "employee_id", "effective_from", "effective_to", "pay_basis", "base_rate", "currency", "reason", "created_by", "created_at") FROM stdin;
\.


--
-- Data for Name: salary_components; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."salary_components" ("id", "company_id", "code", "name", "kind", "created_by", "created_at") FROM stdin;
\.


--
-- Data for Name: salary_agreement_components; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."salary_agreement_components" ("id", "company_id", "employee_id", "agreement_id", "component_id", "calculation", "amount") FROM stdin;
\.


--
-- Data for Name: work_calendars; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."work_calendars" ("company_id", "weekly_offs", "row_version", "updated_by", "updated_at") FROM stdin;
\.


--
-- Data for Name: workforce_period_locks; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY "public"."workforce_period_locks" ("id", "company_id", "employee_id", "start_date", "end_date", "source_id", "created_by", "created_at") FROM stdin;
\.


--
-- Data for Name: buckets; Type: TABLE DATA; Schema: storage; Owner: supabase_storage_admin
--

COPY "storage"."buckets" ("id", "name", "owner", "created_at", "updated_at", "public", "avif_autodetection", "file_size_limit", "allowed_mime_types", "owner_id", "type", "versioning_status", "lifecycle_configuration", "lifecycle_configuration_generation") FROM stdin;
workforce-leave-documents	workforce-leave-documents	\N	2026-11-20 16:09:15.423539+00	2026-11-20 16:09:15.423539+00	f	f	5242880	{application/pdf,image/jpeg,image/png}	\N	STANDARD	DISABLED	\N	\N
workforce-payslips	workforce-payslips	\N	2026-11-20 16:09:42.363552+00	2026-11-20 16:09:42.363552+00	f	f	5242880	{application/pdf}	\N	STANDARD	DISABLED	\N	\N
\.


--
-- Data for Name: bucket_lifecycle_states; Type: TABLE DATA; Schema: storage; Owner: supabase_storage_admin
--

COPY "storage"."bucket_lifecycle_states" ("bucket_id", "generation", "next_run_at", "claim_id", "claim_until", "continuation", "last_started_at", "last_completed_at", "last_success_at", "last_result", "failure_count", "last_error", "updated_at") FROM stdin;
\.


--
-- Data for Name: buckets_analytics; Type: TABLE DATA; Schema: storage; Owner: supabase_storage_admin
--

COPY "storage"."buckets_analytics" ("name", "type", "format", "created_at", "updated_at", "id", "deleted_at") FROM stdin;
\.


--
-- Data for Name: buckets_vectors; Type: TABLE DATA; Schema: storage; Owner: supabase_storage_admin
--

COPY "storage"."buckets_vectors" ("id", "type", "created_at", "updated_at") FROM stdin;
\.


--
-- Data for Name: lifecycle_abandoned_artifacts; Type: TABLE DATA; Schema: storage; Owner: supabase_storage_admin
--

COPY "storage"."lifecycle_abandoned_artifacts" ("bucket_id", "key", "name", "version", "attempted_at") FROM stdin;
\.


--
-- Data for Name: objects; Type: TABLE DATA; Schema: storage; Owner: supabase_storage_admin
--

COPY "storage"."objects" ("id", "bucket_id", "name", "owner", "created_at", "updated_at", "last_accessed_at", "metadata", "version", "owner_id", "user_metadata", "archived_at", "is_delete_marker", "is_versioned") FROM stdin;
\.


--
-- Data for Name: s3_multipart_uploads; Type: TABLE DATA; Schema: storage; Owner: supabase_storage_admin
--

COPY "storage"."s3_multipart_uploads" ("id", "in_progress_size", "upload_signature", "bucket_id", "key", "version", "owner_id", "created_at", "user_metadata", "metadata") FROM stdin;
\.


--
-- Data for Name: s3_multipart_uploads_parts; Type: TABLE DATA; Schema: storage; Owner: supabase_storage_admin
--

COPY "storage"."s3_multipart_uploads_parts" ("id", "upload_id", "size", "part_number", "bucket_id", "key", "etag", "owner_id", "version", "created_at") FROM stdin;
\.


--
-- Data for Name: vector_indexes; Type: TABLE DATA; Schema: storage; Owner: supabase_storage_admin
--

COPY "storage"."vector_indexes" ("id", "name", "bucket_id", "data_type", "dimension", "distance_metric", "metadata_configuration", "created_at", "updated_at") FROM stdin;
\.


--
-- Name: refresh_tokens_id_seq; Type: SEQUENCE SET; Schema: auth; Owner: supabase_auth_admin
--

SELECT pg_catalog.setval('"auth"."refresh_tokens_id_seq"', 70, true);


--
-- PostgreSQL database dump complete
--

-- \unrestrict g4MvN2KR7S3ySTNFVZYsa2YaNnyGvaiXIt3H9qaphalhF2UmIgESlWHT1R9JLfd

RESET ALL;
