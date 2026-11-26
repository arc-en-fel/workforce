begin;
-- All arithmetic is PostgreSQL NUMERIC. Round each complete component once, then sum.
create function app_private.calculate_payroll_employee(p_period uuid,p_employee uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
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
create function public.calculate_payroll_period(p_period_id uuid,p_expected_version bigint,p_key uuid) returns jsonb language plpgsql security definer set search_path='' as $$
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
create function public.review_payroll_period(p_period_id uuid,p_expected_version bigint,p_reason text,p_finalize boolean,p_key uuid) returns jsonb language plpgsql security definer set search_path='' as $$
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
revoke all on function app_private.calculate_payroll_employee(uuid,uuid) from public,anon,authenticated;
revoke all on function public.calculate_payroll_period(uuid,bigint,uuid),public.review_payroll_period(uuid,bigint,text,boolean,uuid) from public,anon;
grant execute on function public.calculate_payroll_period(uuid,bigint,uuid),public.review_payroll_period(uuid,bigint,text,boolean,uuid) to authenticated;
commit;
