-- Local only. No company policy, salary, statutory rate or payroll is seeded.
begin;
create table public.payroll_policies (
 id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id),version integer not null,
 effective_from date not null,effective_to date not null check(effective_to>=effective_from),
 monthly_divisor text not null check(monthly_divisor in ('calendar_days','working_days')),
 paid_weekly_offs boolean not null,paid_holidays boolean not null,daily_hours numeric(6,4) not null check(daily_hours>0 and daily_hours<=24),
 currency_scale integer not null check(currency_scale between 0 and 4),rounding text not null check(rounding='half_up'),
 finalization_enabled boolean not null default false,statutory_reviewed boolean not null default false,separate_reviewer boolean not null,
 rules_note text not null check(length(btrim(rules_note)) between 20 and 2000),created_by uuid not null,created_at timestamptz not null default now(),
 unique(company_id,id),unique(company_id,version),foreign key(company_id,created_by) references public.company_memberships(company_id,id),
 check(monthly_divisor<>'working_days' or (not paid_weekly_offs and not paid_holidays)),check(not finalization_enabled or statutory_reviewed)
);
create table public.salary_components (
 id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id),code text not null check(code ~ '^[A-Z0-9_]{2,40}$'),name text not null check(length(btrim(name)) between 2 and 100),
 kind text not null check(kind in ('earning','deduction')),created_by uuid not null,created_at timestamptz not null default now(),unique(company_id,id),unique(company_id,code),foreign key(company_id,created_by) references public.company_memberships(company_id,id)
);
create table public.salary_agreements (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,employee_id uuid not null,effective_from date not null,effective_to date not null check(effective_to>=effective_from),
 pay_basis text not null check(pay_basis in ('monthly','daily','hourly')),base_rate numeric(18,4) not null check(base_rate>=0 and base_rate<1000000000),currency text not null,
 reason text not null check(length(btrim(reason)) between 5 and 1000),created_by uuid not null,created_at timestamptz not null default now(),unique(company_id,id),
 foreign key(company_id,employee_id) references public.employees(company_id,id),foreign key(company_id,created_by) references public.company_memberships(company_id,id)
);
create table public.salary_agreement_components (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,employee_id uuid not null,agreement_id uuid not null,component_id uuid not null,
 calculation text not null check(calculation in ('paid_prorated','calendar_prorated','percent_base')),amount numeric(18,4) not null check(amount>=0 and amount<1000000000),
 unique(agreement_id,component_id),foreign key(company_id,employee_id) references public.employees(company_id,id),foreign key(company_id,agreement_id) references public.salary_agreements(company_id,id),foreign key(company_id,component_id) references public.salary_components(company_id,id)
);
create table public.payroll_periods (
 id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id),start_date date not null,end_date date not null,
 policy_id uuid not null,status text not null default 'draft' check(status in ('draft','calculated','review','finalized')),revision integer not null default 0,row_version bigint not null default 1,
 reviewed_by uuid,finalized_by uuid,finalized_at timestamptz,created_by uuid not null,created_at timestamptz not null default now(),unique(company_id,id),unique(company_id,start_date),
 check(start_date=date_trunc('month',start_date)::date and end_date=(start_date+interval '1 month - 1 day')::date),
 foreign key(company_id,policy_id) references public.payroll_policies(company_id,id),foreign key(company_id,created_by) references public.company_memberships(company_id,id),foreign key(company_id,reviewed_by) references public.company_memberships(company_id,id),foreign key(company_id,finalized_by) references public.company_memberships(company_id,id)
);
create table public.payroll_period_employees (
 company_id uuid not null,period_id uuid not null,employee_id uuid not null,primary key(period_id,employee_id),foreign key(company_id,period_id) references public.payroll_periods(company_id,id),foreign key(company_id,employee_id) references public.employees(company_id,id)
);
create table public.payroll_adjustments (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,period_id uuid not null,employee_id uuid not null,kind text not null check(kind in ('earning','deduction')),
 category text not null check(category in ('bonus','overtime','advance_recovery','expense','fine','adjustment')),quantity numeric(14,4) not null check(quantity>0 and quantity<10000000),unit_rate numeric(18,4) not null check(unit_rate>=0 and unit_rate<1000000000),
 reason text not null check(length(btrim(reason)) between 5 and 1000),source_item_id uuid,created_by uuid not null,created_at timestamptz not null default now(),unique(company_id,id),
 foreign key(period_id,employee_id) references public.payroll_period_employees(period_id,employee_id),foreign key(company_id,period_id) references public.payroll_periods(company_id,id),foreign key(company_id,employee_id) references public.employees(company_id,id),foreign key(company_id,created_by) references public.company_memberships(company_id,id)
);
create table public.payroll_adjustment_voids (
 adjustment_id uuid primary key,company_id uuid not null,employee_id uuid not null,reason text not null check(length(btrim(reason)) between 5 and 1000),created_by uuid not null,created_at timestamptz not null default now(),
 foreign key(company_id,adjustment_id) references public.payroll_adjustments(company_id,id),foreign key(company_id,employee_id) references public.employees(company_id,id),foreign key(company_id,created_by) references public.company_memberships(company_id,id)
);
create table public.payroll_items (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,period_id uuid not null,employee_id uuid not null,revision integer not null,
 gross numeric(20,4) not null,deductions numeric(20,4) not null,net numeric(20,4) not null,currency text not null,currency_scale integer not null,
 snapshot jsonb not null,lines jsonb not null,blockers jsonb not null,source_hash text not null,created_at timestamptz not null default now(),
 unique(period_id,employee_id,revision),unique(company_id,id),foreign key(company_id,period_id) references public.payroll_periods(company_id,id),foreign key(company_id,employee_id) references public.employees(company_id,id)
);
alter table public.payroll_adjustments add foreign key(company_id,source_item_id) references public.payroll_items(company_id,id);
create table public.payroll_reviews (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,period_id uuid not null,revision integer not null,kind text not null check(kind in ('review','finalize')),actor_id uuid not null,reason text not null check(length(btrim(reason)) between 5 and 1000),created_at timestamptz not null default now(),
 foreign key(company_id,period_id) references public.payroll_periods(company_id,id),foreign key(company_id,actor_id) references public.company_memberships(company_id,id)
);
create table public.payroll_payments (
 id uuid primary key default gen_random_uuid(),company_id uuid not null,employee_id uuid not null,item_id uuid not null,amount numeric(20,4) not null check(amount<>0),
 method text not null check(method in ('bank','cash','cheque','other')),reference text not null check(length(btrim(reference)) between 3 and 160),paid_on date not null,
 reverses_id uuid,reason text not null check(length(btrim(reason)) between 5 and 1000),recorded_by uuid not null,created_at timestamptz not null default now(),
 unique(company_id,id),unique(reverses_id),foreign key(company_id,item_id) references public.payroll_items(company_id,id),foreign key(company_id,employee_id) references public.employees(company_id,id),foreign key(company_id,reverses_id) references public.payroll_payments(company_id,id),foreign key(company_id,recorded_by) references public.company_memberships(company_id,id),check((amount>0 and reverses_id is null) or (amount<0 and reverses_id is not null))
);
create unique index payroll_unique_payment_reference on public.payroll_payments(company_id,item_id,reference) where reverses_id is null;
create table public.payroll_payslips (
 item_id uuid primary key,company_id uuid not null,employee_id uuid not null,object_name text not null unique,snapshot_hash text not null,created_at timestamptz not null default now(),
 foreign key(company_id,item_id) references public.payroll_items(company_id,id),foreign key(company_id,employee_id) references public.employees(company_id,id)
);
create function app_private.salary_reader(p_company uuid,p_employee uuid) returns boolean language sql stable security definer set search_path='' as $$
 select app_private.is_admin(p_company) or exists(select 1 from public.employees e join public.company_memberships m on m.id=e.membership_id and m.company_id=e.company_id
 where e.company_id=p_company and e.id=p_employee and m.id=(app_private.membership(p_company)).id and m.role='employee')
$$;
create function app_private.payroll_item_reader(p_item uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.payroll_items i join public.payroll_periods p on p.id=i.period_id where i.id=p_item and app_private.salary_reader(i.company_id,i.employee_id) and (app_private.is_admin(i.company_id) or (p.status='finalized' and p.revision=i.revision)))
$$;
do $$ declare t text;begin
 foreach t in array array['payroll_policies','salary_components','salary_agreements','salary_agreement_components','payroll_periods','payroll_period_employees','payroll_adjustments','payroll_adjustment_voids','payroll_items','payroll_reviews','payroll_payments','payroll_payslips'] loop
 execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant select on public.%I to authenticated',t);
 if t in ('salary_agreements','salary_agreement_components') then
 execute format('create policy salary_read on public.%I for select to authenticated using(app_private.salary_reader(company_id,employee_id))',t);
 elsif t='payroll_items' then execute 'create policy salary_read on public.payroll_items for select to authenticated using(app_private.payroll_item_reader(id))';
 elsif t in ('payroll_payments','payroll_payslips') then execute format('create policy salary_read on public.%I for select to authenticated using(app_private.payroll_item_reader(item_id))',t);
 else execute format('create policy admin_read on public.%I for select to authenticated using(app_private.is_admin(company_id))',t);end if;
 if t<>'payroll_periods' then execute format('create trigger retained_history before update or delete on public.%I for each row execute function app_private.prevent_audit_mutation()',t);end if;
 end loop;
end $$;
create function app_private.protect_payroll_period() returns trigger language plpgsql set search_path='' as $$ begin
 if tg_op='DELETE' or old.status='finalized' or (to_jsonb(new)-array['status','revision','row_version','reviewed_by','finalized_by','finalized_at']) is distinct from (to_jsonb(old)-array['status','revision','row_version','reviewed_by','finalized_by','finalized_at']) then raise exception using errcode='42501',message='IMMUTABLE_PAYROLL';end if;return new;end $$;
create trigger payroll_retained before update or delete on public.payroll_periods for each row execute function app_private.protect_payroll_period();
revoke all on function app_private.salary_reader(uuid,uuid),app_private.payroll_item_reader(uuid) from public,anon;
grant execute on function app_private.salary_reader(uuid,uuid),app_private.payroll_item_reader(uuid) to authenticated;
revoke all on function app_private.protect_payroll_period() from public,anon,authenticated;
commit;
