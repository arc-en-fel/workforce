-- Run in the trusted Supabase SQL Editor AFTER creating and verifying the
-- initial Admin's Auth user and setting their password. Do not run as mobile client.
-- Replace all placeholders, including jurisdiction/currency/timezone; this script
-- intentionally fails until real values are supplied. It does not create a user
-- or password. An exact retry returns the existing workspace without new rows.
begin;
do $$
declare
  admin_email text := 'REPLACE_WITH_VERIFIED_ADMIN_EMAIL';
  company_name text := 'REPLACE_WITH_COMPANY_NAME';
  company_timezone text := 'REPLACE_WITH_IANA_TIMEZONE';
  company_currency text := 'REPLACE_WITH_ISO_CURRENCY';
  company_country text := 'REPLACE_WITH_ISO_COUNTRY';
  admin_display_name text := 'REPLACE_WITH_ADMIN_NAME';
  admin_user_id uuid;
  company_uuid uuid;
  member_uuid uuid;
  matching_companies integer;
  matching_users integer;
  existing_company public.companies;
  existing_member public.company_memberships;
begin
  if exists(select 1 from unnest(array[admin_email,company_name,company_timezone,
    company_currency,company_country,admin_display_name]) value
    where value is null or btrim(value)='' or value like 'REPLACE_%') then
    raise exception 'Fill every bootstrap placeholder first';
  end if;
  admin_email:=lower(btrim(admin_email));
  company_name:=btrim(company_name);
  admin_display_name:=btrim(admin_display_name);
  -- Serialize this trusted bootstrap process across identities/company names.
  -- Names are not globally unique business identifiers; ambiguous matches below
  -- require operator review, never automatic adoption or another company insert.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('workforce:first-company-bootstrap',0));
  select count(*) into matching_users from auth.users where lower(email)=admin_email;
  if matching_users>1 then raise exception 'Ambiguous Admin identity. Review existing Auth records.'; end if;
  select id into admin_user_id from auth.users where lower(email)=lower(btrim(admin_email))
    and email_confirmed_at is not null and coalesce(encrypted_password,'')<>'' for update;
  if admin_user_id is null then
    raise exception 'Initial Admin must have a verified email and a password before bootstrap.';
  end if;
  select count(*) into matching_companies from public.companies where lower(btrim(name))=lower(company_name);
  if matching_companies>1 then raise exception 'Ambiguous company name. Review existing workspaces; bootstrap made no changes.'; end if;
  if matching_companies=1 then
    select * into existing_company from public.companies where lower(btrim(name))=lower(company_name) for update;
    if existing_company.name<>company_name or existing_company.timezone<>company_timezone
      or existing_company.currency_code<>company_currency or existing_company.country_code<>company_country
      or not existing_company.is_active then
      raise exception 'Existing company does not match this bootstrap request. No changes made.';
    end if;
    select * into existing_member from public.company_memberships
      where company_id=existing_company.id and user_id=admin_user_id for update;
    if existing_member.id is null or existing_member.role<>'admin' or existing_member.status<>'active'
      or existing_member.display_name<>admin_display_name then
      raise exception 'Existing company Admin does not match this bootstrap request. No changes made.';
    end if;
    raise notice 'Workspace already initialized. Company ID: %, Admin membership ID: %',existing_company.id,existing_member.id;
    return;
  end if;
  if exists(select 1 from public.company_memberships where user_id=admin_user_id) then
    raise exception 'Admin already belongs to another workspace. Bootstrap made no changes.';
  end if;
  insert into public.companies(name,timezone,currency_code,country_code) values(company_name,company_timezone,company_currency,company_country) returning id into company_uuid;
  insert into public.company_memberships(company_id,user_id,display_name,role) values(company_uuid,admin_user_id,admin_display_name,'admin') returning id into member_uuid;
  insert into public.audit_events(company_id,actor_membership_id,action,subject_id) values(company_uuid,member_uuid,'company.bootstrapped',company_uuid);
  raise notice 'Company ID: %, Admin membership ID: %',company_uuid,member_uuid;
end $$;
commit;
