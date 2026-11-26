begin;
create function public.create_payroll_policy(p_company_id uuid,p_values jsonb,p_key uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships;p public.payroll_policies;cached jsonb;begin
 a:=app_private.require_admin(p_company_id);cached:=app_private.begin_command(p_company_id,a.id,'payroll.policy',p_key,p_values);if cached is not null then return cached;end if;
 if p_values is null or not p_values ?& array['effective_from','effective_to','monthly_divisor','paid_weekly_offs','paid_holidays','daily_hours','currency_scale','rounding','finalization_enabled','statutory_reviewed','separate_reviewer','rules_note'] then raise exception using errcode='22023',message='PAYROLL_POLICY_REQUIRED';end if;
 if exists(select 1 from public.payroll_policies where company_id=p_company_id and effective_from<=(p_values->>'effective_to')::date and effective_to>=(p_values->>'effective_from')::date) then raise exception using errcode='22023',message='PAYROLL_POLICY_OVERLAP';end if;
 insert into public.payroll_policies(company_id,version,effective_from,effective_to,monthly_divisor,paid_weekly_offs,paid_holidays,daily_hours,currency_scale,rounding,finalization_enabled,statutory_reviewed,separate_reviewer,rules_note,created_by)
 values(p_company_id,(select coalesce(max(version),0)+1 from public.payroll_policies where company_id=p_company_id),(p_values->>'effective_from')::date,(p_values->>'effective_to')::date,p_values->>'monthly_divisor',(p_values->>'paid_weekly_offs')::boolean,(p_values->>'paid_holidays')::boolean,(p_values->>'daily_hours')::numeric,(p_values->>'currency_scale')::int,p_values->>'rounding',(p_values->>'finalization_enabled')::boolean,(p_values->>'statutory_reviewed')::boolean,(p_values->>'separate_reviewer')::boolean,p_values->>'rules_note',a.id) returning * into p;
 cached:=to_jsonb(p);insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p_company_id,a.id,'payroll.policy_created',p.id,cached);perform app_private.finish_command(p_company_id,a.id,'payroll.policy',p_key,cached);return cached;
end $$;
create function public.create_salary_component(p_company_id uuid,p_code text,p_name text,p_kind text,p_key uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships;v public.salary_components;cached jsonb;begin
 a:=app_private.require_admin(p_company_id);cached:=app_private.begin_command(p_company_id,a.id,'salary.component',p_key,jsonb_build_array(p_code,p_name,p_kind));if cached is not null then return cached;end if;
 insert into public.salary_components(company_id,code,name,kind,created_by) values(p_company_id,p_code,btrim(p_name),p_kind,a.id) returning * into v;cached:=to_jsonb(v);
 insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p_company_id,a.id,'salary.component_created',v.id,cached);perform app_private.finish_command(p_company_id,a.id,'salary.component',p_key,cached);return cached;
end $$;
create function public.create_salary_agreement(p_company_id uuid,p_employee_id uuid,p_values jsonb,p_components jsonb,p_key uuid) returns jsonb language plpgsql security definer set search_path='' as $$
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
create function public.create_payroll_period(p_company_id uuid,p_start date,p_policy_id uuid,p_employee_ids uuid[],p_key uuid) returns jsonb language plpgsql security definer set search_path='' as $$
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
create function public.add_payroll_adjustment(p_period_id uuid,p_employee_id uuid,p_values jsonb,p_key uuid) returns jsonb language plpgsql security definer set search_path='' as $$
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
create function public.void_payroll_adjustment(p_adjustment_id uuid,p_reason text,p_key uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.company_memberships;v public.payroll_adjustments;p public.payroll_periods;cached jsonb;begin
 select * into v from public.payroll_adjustments where id=p_adjustment_id;a:=app_private.require_admin(v.company_id);select * into p from public.payroll_periods where id=v.period_id;
 cached:=app_private.begin_command(p.company_id,a.id,'payroll.void_adjustment',p_key,jsonb_build_array(p_adjustment_id,p_reason));if cached is not null then return cached;end if;
 if p.status='finalized' then raise exception using errcode='42501',message='IMMUTABLE_PAYROLL';end if;
 insert into public.payroll_adjustment_voids(adjustment_id,company_id,employee_id,reason,created_by) values(v.id,v.company_id,v.employee_id,p_reason,a.id);
 update public.payroll_periods set status='draft',row_version=row_version+1,reviewed_by=null where id=p.id;
 cached:=jsonb_build_object('voided',v.id);insert into public.audit_events(company_id,actor_membership_id,action,subject_id,details) values(p.company_id,a.id,'payroll.adjustment_voided',v.id,jsonb_build_object('reason',p_reason));perform app_private.finish_command(p.company_id,a.id,'payroll.void_adjustment',p_key,cached);return cached;
end $$;
do $$ declare f record;begin for f in select p.oid::regprocedure signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('create_payroll_policy','create_salary_component','create_salary_agreement','create_payroll_period','add_payroll_adjustment','void_payroll_adjustment') loop execute format('revoke all on function %s from public,anon',f.signature);execute format('grant execute on function %s to authenticated',f.signature);end loop;end $$;
commit;
