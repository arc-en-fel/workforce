begin;
create function public.save_work_calendar(p_company_id uuid,p_weekly_offs integer[],p_expected_version bigint,p_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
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
create function public.save_company_holiday(p_company_id uuid,p_date date,p_name text,p_expected_version bigint,p_remove boolean,p_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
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
create function public.create_leave_policy(p_company_id uuid,p_values jsonb,p_key uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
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
create function public.create_leave_account(p_company_id uuid,p_employee_id uuid,p_policy_id uuid,p_cycle_start date,p_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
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
create function public.adjust_leave_balance(p_account_id uuid,p_amount numeric,p_kind text,p_reason text,p_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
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
create function public.preview_leave_request(p_company_id uuid,p_account_id uuid,p_start date,p_end date,p_day_part text)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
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
create function public.submit_leave_request(p_company_id uuid,p_account_id uuid,p_start date,p_end date,p_day_part text,p_reason text,p_attachment_id uuid,p_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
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

create function public.decide_leave_request(p_request_id uuid,p_approve boolean,p_reason text,p_expected_version bigint,p_override boolean,p_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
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
create function public.cancel_leave_request(p_request_id uuid,p_reason text,p_expected_version bigint,p_key uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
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
create function public.accrue_leave_account(p_account_id uuid,p_as_of date,p_key uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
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
create function public.carry_leave_balance(p_from_account uuid,p_to_account uuid,p_reason text,p_key uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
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
create function public.get_leave_workspace(p_company_id uuid,p_from date,p_to date,p_status text default 'all',p_employee_id uuid default null)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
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
create function public.get_leave_ledger(p_company_id uuid,p_account_id uuid) returns jsonb language plpgsql stable security invoker set search_path='' as $$ begin
 if not exists(select 1 from public.leave_accounts where company_id=p_company_id and id=p_account_id) then raise exception using errcode='42501',message='FORBIDDEN';end if;
 return jsonb_build_object('balance',app_private.leave_balance(p_account_id),'entries',coalesce((select jsonb_agg(to_jsonb(l) order by created_at,id) from public.leave_ledger l where company_id=p_company_id and account_id=p_account_id),'[]'));
end $$;
create function app_private.protect_leave_request() returns trigger language plpgsql set search_path='' as $$ begin
 if tg_op='DELETE' then raise exception using errcode='42501',message='IMMUTABLE_LEAVE_EVIDENCE';end if;
 if (to_jsonb(new)-array['status','current_step','row_version']) is distinct from (to_jsonb(old)-array['status','current_step','row_version']) then raise exception using errcode='42501',message='IMMUTABLE_LEAVE_EVIDENCE';end if;
 return new;
end $$;
create trigger leave_request_evidence before update or delete on public.leave_requests for each row execute function app_private.protect_leave_request();
create function app_private.protect_leave_day() returns trigger language plpgsql set search_path='' as $$ begin
 if tg_op='DELETE' then raise exception using errcode='42501',message='IMMUTABLE_LEAVE_EVIDENCE';end if;
 if (to_jsonb(new)-'state') is distinct from (to_jsonb(old)-'state') then raise exception using errcode='42501',message='IMMUTABLE_LEAVE_EVIDENCE';end if;
 return new;
end $$;
create trigger leave_day_evidence before update or delete on public.leave_request_days for each row execute function app_private.protect_leave_day();
create unique index leave_one_segment on public.leave_request_days(company_id,employee_id,work_date,day_part) where state in ('reserved','approved');
do $$ declare f record;begin
 for f in select p.oid::regprocedure signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in
 ('save_work_calendar','save_company_holiday','create_leave_policy','create_leave_account','adjust_leave_balance','preview_leave_request','submit_leave_request','decide_leave_request','cancel_leave_request','accrue_leave_account','carry_leave_balance','get_effective_work_day','get_leave_workspace','get_leave_ledger') loop
 execute format('revoke all on function %s from public,anon',f.signature);execute format('grant execute on function %s to authenticated',f.signature);end loop;
end $$;
revoke all on function app_private.protect_leave_request(),app_private.protect_leave_day() from public,anon,authenticated;
notify pgrst,'reload schema';
commit;
