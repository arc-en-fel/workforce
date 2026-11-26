begin;

create table app_private.user_onboarding (
  user_id uuid primary key references auth.users(id) on delete restrict,
  must_set_password boolean not null default true,
  completed_at timestamptz
);
alter table app_private.user_onboarding enable row level security;
revoke all on app_private.user_onboarding from public,anon,authenticated;

create function app_private.must_set_password()
returns boolean language sql stable security definer set search_path=''
as $$ select coalesce((select must_set_password from app_private.user_onboarding where user_id=auth.uid()),false) $$;
revoke all on function app_private.must_set_password() from public,anon;
grant execute on function app_private.must_set_password() to authenticated;

create or replace function public.get_my_memberships()
returns jsonb language sql stable security invoker set search_path=''
as $$ select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'company_id',m.company_id,'company_name',c.name,
  'company_timezone',c.timezone,'role',m.role,'status',m.status,'display_name',m.display_name,'must_set_password',app_private.must_set_password(),'employee_id',
  (select e.id from public.employees e where e.company_id=m.company_id and e.membership_id=m.id and e.status='active' limit 1)) order by c.name),'[]'::jsonb)
  from public.company_memberships m join public.companies c on c.id=m.company_id
  where m.user_id=auth.uid() and m.status='active' and c.is_active $$;

create function public.complete_invited_password_setup()
returns void language plpgsql security definer set search_path=''
as $$ declare current_user_id uuid:=auth.uid(); member public.company_memberships;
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

alter table public.employee_invitations add column delivery_lease_until timestamptz;
alter table public.employee_invitations add column delivery_attempts int not null default 0;

create function public.claim_invitation_delivery(p_invitation_id uuid)
returns boolean language plpgsql security definer set search_path=''
as $$ begin
  update public.employee_invitations set delivery_lease_until=now()+interval '5 minutes',delivery_attempts=delivery_attempts+1
    where id=p_invitation_id and status in ('pending','sent') and expires_at>now() and delivery_status in ('pending','failed')
    and (delivery_lease_until is null or delivery_lease_until<=now()) and delivery_attempts<10;
  return found;
end $$;

-- The caller is the verified Admin; the Edge Function forwards the user's JWT.
-- An invite record grants no access until the recipient authenticates and accepts.
create function public.prepare_employee_invitation(p_company_id uuid,p_employee_id uuid,p_email text,p_role text,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$ declare actor public.company_memberships; employee public.employees; invite public.employee_invitations;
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
end $$;

-- Service role only: records external email outcome after Auth verifies caller.
-- It may update delivery metadata but cannot activate membership or alter roles.
create function public.record_invitation_delivery(p_invitation_id uuid,p_delivery_status text)
returns void language plpgsql security definer set search_path=''
as $$ begin
  if p_delivery_status is null or p_delivery_status not in ('sent','existing_account','failed') then
    raise exception using errcode='22023',message='INVALID_DELIVERY_STATUS'; end if;
  update public.employee_invitations set delivery_status=p_delivery_status,delivery_lease_until=null,
    status=case when p_delivery_status='sent' then 'sent' else 'pending' end
    where id=p_invitation_id and status in ('pending','sent') and expires_at>now();
end $$;

create function public.accept_my_invitations()
returns jsonb language plpgsql security definer set search_path=''
as $$ declare verified_email text; current_user_id uuid; invite public.employee_invitations;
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

create function public.revoke_employee_invitation(p_invitation_id uuid)
returns void language plpgsql security definer set search_path=''
as $$ declare invite public.employee_invitations; actor public.company_memberships;
begin
  select * into invite from public.employee_invitations where id=p_invitation_id;
  if invite.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
  actor:=app_private.require_admin(invite.company_id);
  update public.employee_invitations set status='revoked' where id=invite.id and status in ('pending','sent');
  if found then insert into public.audit_events(company_id,actor_membership_id,action,subject_id) values(invite.company_id,actor.id,'invitation.revoked',invite.id); end if;
end $$;

revoke all on function public.prepare_employee_invitation(uuid,uuid,text,text,uuid),public.accept_my_invitations(),public.revoke_employee_invitation(uuid),public.record_invitation_delivery(uuid,text),public.claim_invitation_delivery(uuid),public.complete_invited_password_setup() from public,anon,authenticated;
grant execute on function public.prepare_employee_invitation(uuid,uuid,text,text,uuid),public.accept_my_invitations(),public.revoke_employee_invitation(uuid),public.complete_invited_password_setup() to authenticated;
grant execute on function public.record_invitation_delivery(uuid,text),public.claim_invitation_delivery(uuid) to service_role;
grant select on public.employee_invitations to service_role;

commit;
