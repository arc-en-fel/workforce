begin;
create function public.record_payroll_payment(p_item_id uuid,p_amount numeric,p_method text,p_reference text,p_paid_on date,p_reason text,p_reverse_id uuid,p_key uuid) returns jsonb language plpgsql security definer set search_path='' as $$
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
create function app_private.payroll_item_json(i public.payroll_items) returns jsonb language sql stable security invoker set search_path='' as $$
 select (to_jsonb(i)-'snapshot')||jsonb_build_object('gross',i.gross::text,'deductions',i.deductions::text,'net',i.net::text,'employee_name',i.snapshot->'employee'->>'name','period_start',i.snapshot->>'period_start','period_end',i.snapshot->>'period_end',
 'paid',coalesce(sum(p.amount),0)::text,'outstanding',(i.net-coalesce(sum(p.amount),0))::text,'payment_status',case when coalesce(sum(p.amount),0)=i.net then 'paid' when coalesce(sum(p.amount),0)>0 then 'partially_paid' else 'unpaid' end) from public.payroll_payments p where p.item_id=i.id
$$;
create function public.get_payroll_workspace(p_company_id uuid,p_period_id uuid default null) returns jsonb language plpgsql stable security invoker set search_path='' as $$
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
create function public.get_payroll_item(p_item_id uuid) returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare i public.payroll_items;begin
 select * into i from public.payroll_items where id=p_item_id;if i.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN';end if;
 return app_private.payroll_item_json(i)||jsonb_build_object('snapshot',i.snapshot,'payments',coalesce((select jsonb_agg(to_jsonb(p)||jsonb_build_object('amount',p.amount::text,'reversed',exists(select 1 from public.payroll_payments x where x.reverses_id=p.id)) order by created_at) from public.payroll_payments p where item_id=i.id),'[]'),'payslip',(select to_jsonb(s) from public.payroll_payslips s where item_id=i.id));
end $$;
-- Component names are visible only when attached to the reader's own agreement.
create policy own_component_names on public.salary_components for select to authenticated using(exists(select 1 from public.salary_agreement_components ac where ac.component_id=salary_components.id and app_private.salary_reader(ac.company_id,ac.employee_id)));
create function public.prepare_payroll_payslip(p_item_id uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare i public.payroll_items;p public.payroll_periods;a public.company_memberships;s public.payroll_payslips;begin
 select * into i from public.payroll_items where id=p_item_id;a:=app_private.attendance_actor(i.company_id);
 if not app_private.payroll_item_reader(i.id) then raise exception using errcode='42501',message='FORBIDDEN';end if;
 select * into p from public.payroll_periods where id=i.period_id;
 if p.status<>'finalized' or p.revision<>i.revision then raise exception using errcode='22023',message='PAYROLL_NOT_FINALIZED';end if;
 insert into public.payroll_payslips(item_id,company_id,employee_id,object_name,snapshot_hash) values(i.id,i.company_id,i.employee_id,i.company_id||'/'||i.employee_id||'/'||i.id||'.pdf',i.source_hash) on conflict(item_id) do nothing;
 select * into s from public.payroll_payslips where item_id=i.id;return to_jsonb(s)||jsonb_build_object('finalized_at',p.finalized_at);
end $$;
do $$ begin if exists(select 1 from storage.buckets where id='workforce-payslips' and public) then raise exception 'PAYSLIP_BUCKET_MUST_BE_PRIVATE';end if;end $$;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('workforce-payslips','workforce-payslips',false,5242880,array['application/pdf']) on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
create function app_private.payslip_object_reader(p_name text) returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.payroll_payslips where object_name=p_name and app_private.payroll_item_reader(item_id)) $$;
create policy payslip_read on storage.objects for select to authenticated using(bucket_id='workforce-payslips' and app_private.payslip_object_reader(name));
revoke all on function app_private.payroll_item_json(public.payroll_items),app_private.payslip_object_reader(text) from public,anon;
grant execute on function app_private.payroll_item_json(public.payroll_items),app_private.payslip_object_reader(text) to authenticated;
do $$ declare f record;begin for f in select p.oid::regprocedure signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('record_payroll_payment','get_payroll_workspace','get_payroll_item','prepare_payroll_payslip') loop execute format('revoke all on function %s from public,anon',f.signature);execute format('grant execute on function %s to authenticated',f.signature);end loop;end $$;
notify pgrst,'reload schema';
commit;
