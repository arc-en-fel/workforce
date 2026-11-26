-- Phase 1 only. Apply through the Supabase migration runner.
begin;

create schema if not exists app_private;
revoke all on schema app_private from public, anon;
grant usage on schema app_private to authenticated;
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges revoke execute on functions from public;

create table public.companies (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 2 and 120),
  timezone text not null,
  currency_code text not null check (currency_code ~ '^[A-Z]{3}$'),
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.company_memberships (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  user_id uuid references auth.users(id) on delete restrict,
  display_name text not null check (length(btrim(display_name)) between 1 and 120),
  role text not null check (role in ('admin','manager','employee')),
  status text not null default 'active' check (status in ('active','disabled')),
  row_version bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(company_id,id),
  unique(company_id,user_id),
  check (status <> 'active' or user_id is not null)
);
create index membership_identity on public.company_memberships(user_id,company_id,status);

create table public.branches (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  code text not null check (code ~ '^[A-Z0-9_-]{1,30}$'),
  name text not null check (length(btrim(name)) between 2 and 120),
  timezone text not null,
  address text check (length(address) <= 500),
  is_active boolean not null default true,
  row_version bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(company_id,id),
  unique(company_id,code)
);

create table public.employees (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  membership_id uuid,
  branch_id uuid,
  employee_code text not null check (employee_code ~ '^[A-Z0-9_-]{1,30}$'),
  full_name text not null check (length(btrim(full_name)) between 2 and 120),
  job_title text check (length(job_title) <= 120),
  employment_type text not null default 'regular' check (employment_type in ('regular','contract','temporary')),
  hire_date date not null,
  end_date date,
  status text not null default 'active' check (status in ('active','inactive')),
  row_version bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(company_id,id),
  unique(company_id,employee_code),
  foreign key(company_id,membership_id) references public.company_memberships(company_id,id) on delete restrict,
  foreign key(company_id,branch_id) references public.branches(company_id,id) on delete restrict,
  check (end_date is null or end_date >= hire_date)
);
create unique index employee_active_membership on public.employees(company_id,membership_id) where status='active' and membership_id is not null;
create index employee_company_name on public.employees(company_id,full_name,id);
create index employee_company_status on public.employees(company_id,status,branch_id);
create index employee_membership on public.employees(company_id,membership_id);

-- Contacts never appear in the manager directory or work-profile table.
create table public.employee_private (
  employee_id uuid primary key,
  company_id uuid not null,
  email text check (email is null or (length(email) <= 254 and email ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$')),
  phone text check (phone is null or (length(phone) between 5 and 30 and phone ~ '^[+0-9 ()-]+$')),
  updated_at timestamptz not null default now(),
  foreign key(company_id,employee_id) references public.employees(company_id,id) on delete restrict
);

create table public.manager_assignments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  employee_id uuid not null,
  manager_membership_id uuid not null,
  assigned_at timestamptz not null default now(),
  ended_at timestamptz,
  assigned_by uuid not null,
  foreign key(company_id,employee_id) references public.employees(company_id,id) on delete restrict,
  foreign key(company_id,manager_membership_id) references public.company_memberships(company_id,id) on delete restrict,
  foreign key(company_id,assigned_by) references public.company_memberships(company_id,id) on delete restrict,
  check (ended_at is null or ended_at >= assigned_at)
);
create unique index one_current_manager on public.manager_assignments(company_id,employee_id) where ended_at is null;
create index manager_scope_lookup on public.manager_assignments(company_id,manager_membership_id,employee_id) where ended_at is null;

create table public.audit_events (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  actor_membership_id uuid,
  action text not null,
  subject_id uuid,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  foreign key(company_id,actor_membership_id) references public.company_memberships(company_id,id) on delete restrict
);
create index audit_company_created on public.audit_events(company_id,created_at desc);

create table public.employee_invitations (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  employee_id uuid,
  email text not null check (email=lower(btrim(email)) and length(email) <= 254 and email ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'),
  role text not null check (role in ('admin','manager','employee')),
  status text not null default 'pending' check (status in ('pending','sent','accepted','revoked','failed')),
  delivery_status text not null default 'pending' check (delivery_status in ('pending','sent','existing_account','failed')),
  invited_by uuid not null,
  accepted_membership_id uuid,
  expires_at timestamptz not null default (now()+interval '7 days'),
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  foreign key(company_id,employee_id) references public.employees(company_id,id) on delete restrict,
  foreign key(company_id,invited_by) references public.company_memberships(company_id,id) on delete restrict,
  foreign key(company_id,accepted_membership_id) references public.company_memberships(company_id,id) on delete restrict,
  check (role <> 'employee' or employee_id is not null)
);
create unique index invitation_pending_email on public.employee_invitations(company_id,email) where status in ('pending','sent');
create unique index invitation_pending_employee on public.employee_invitations(company_id,employee_id) where status in ('pending','sent') and employee_id is not null;
create index invitation_verified_email on public.employee_invitations(email,status,expires_at);

create table app_private.command_receipts (
  company_id uuid not null references public.companies(id) on delete restrict,
  actor_membership_id uuid not null,
  command_name text not null,
  command_key uuid not null,
  payload jsonb not null,
  result jsonb,
  created_at timestamptz not null default now(),
  primary key(company_id,actor_membership_id,command_name,command_key),
  foreign key(company_id,actor_membership_id) references public.company_memberships(company_id,id) on delete restrict
);

create function app_private.membership(p_company_id uuid)
returns public.company_memberships language sql stable security definer set search_path=''
as $$ select m from public.company_memberships m join public.companies c on c.id=m.company_id
  where m.company_id=p_company_id and m.user_id=auth.uid() and m.status='active' and c.is_active $$;

create function app_private.is_admin(p_company_id uuid)
returns boolean language sql stable security definer set search_path=''
as $$ select coalesce((app_private.membership(p_company_id)).role='admin',false) $$;

create function app_private.can_read_employee(p_company_id uuid,p_employee_id uuid)
returns boolean language sql stable security definer set search_path=''
as $$ select exists (
  select 1 from public.employees e join public.company_memberships m on m.company_id=e.company_id
  join public.companies c on c.id=e.company_id
  where e.company_id=p_company_id and e.id=p_employee_id and m.user_id=auth.uid() and m.status='active' and c.is_active
  and (m.role='admin' or e.membership_id=m.id or (m.role='manager' and exists (
    select 1 from public.manager_assignments a where a.company_id=e.company_id and a.employee_id=e.id and a.manager_membership_id=m.id and a.ended_at is null)))
) $$;

create function app_private.can_read_private(p_company_id uuid,p_employee_id uuid)
returns boolean language sql stable security definer set search_path=''
as $$ select exists (select 1 from public.employees e join public.company_memberships m on m.company_id=e.company_id
  join public.companies c on c.id=e.company_id
  where e.company_id=p_company_id and e.id=p_employee_id and m.user_id=auth.uid() and m.status='active' and c.is_active
  and (m.role='admin' or e.membership_id=m.id)) $$;

create function app_private.validate_timezone()
returns trigger language plpgsql set search_path=''
as $$ begin
  if not exists(select 1 from pg_catalog.pg_timezone_names where name=new.timezone) then
    raise exception using errcode='22023',message='INVALID_TIMEZONE';
  end if;
  return new;
end $$;
create trigger company_timezone before insert or update on public.companies for each row execute function app_private.validate_timezone();
create trigger branch_timezone before insert or update on public.branches for each row execute function app_private.validate_timezone();

create function app_private.prevent_audit_mutation()
returns trigger language plpgsql set search_path=''
as $$ begin raise exception using errcode='42501',message='AUDIT_IMMUTABLE'; end $$;
create trigger audit_immutable before update or delete on public.audit_events for each row execute function app_private.prevent_audit_mutation();

alter table public.companies enable row level security;
alter table public.company_memberships enable row level security;
alter table public.branches enable row level security;
alter table public.employees enable row level security;
alter table public.employee_private enable row level security;
alter table public.manager_assignments enable row level security;
alter table public.audit_events enable row level security;
alter table public.employee_invitations enable row level security;
alter table app_private.command_receipts enable row level security;

create policy company_read on public.companies for select to authenticated using ((app_private.membership(id)).id is not null);
create policy membership_read on public.company_memberships for select to authenticated using (
  (app_private.membership(company_id)).id is not null and (user_id=auth.uid() or app_private.is_admin(company_id)));
create policy branch_read on public.branches for select to authenticated using ((app_private.membership(company_id)).id is not null);
create policy employee_read on public.employees for select to authenticated using (app_private.can_read_employee(company_id,id));
create policy employee_private_read on public.employee_private for select to authenticated using (app_private.can_read_private(company_id,employee_id));
create policy manager_assignment_read on public.manager_assignments for select to authenticated using (app_private.can_read_employee(company_id,employee_id));
create policy audit_read on public.audit_events for select to authenticated using (app_private.is_admin(company_id));
create policy invitation_read on public.employee_invitations for select to authenticated using (app_private.is_admin(company_id));

revoke all on all tables in schema public from anon,authenticated;
grant select on public.companies,public.company_memberships,public.branches,public.employees,
  public.employee_private,public.manager_assignments,public.audit_events,public.employee_invitations to authenticated;
revoke all on all tables in schema app_private from public,anon,authenticated;
revoke all on all functions in schema app_private from public,anon,authenticated;
grant execute on function app_private.membership(uuid),app_private.is_admin(uuid),
  app_private.can_read_employee(uuid,uuid),app_private.can_read_private(uuid,uuid) to authenticated;

commit;
