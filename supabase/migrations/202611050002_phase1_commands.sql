begin;

create function app_private.require_admin(p_company_id uuid)
returns public.company_memberships language plpgsql security definer set search_path=''
as $$ declare actor public.company_memberships;
begin
  -- A company row serializes access/employee mutations and last-admin checks.
  perform 1 from public.companies where id=p_company_id for update;
  actor:=app_private.membership(p_company_id);
  if actor.id is null or actor.role <> 'admin' then
    raise exception using errcode='42501',message='FORBIDDEN';
  end if;
  return actor;
end $$;

create function app_private.begin_command(p_company_id uuid,p_actor_id uuid,p_command text,p_key uuid,p_payload jsonb)
returns jsonb language plpgsql security definer set search_path=''
as $$ declare receipt app_private.command_receipts;
begin
  if p_key is null then raise exception using errcode='22023',message='IDEMPOTENCY_KEY_REQUIRED'; end if;
  insert into app_private.command_receipts(company_id,actor_membership_id,command_name,command_key,payload)
  values(p_company_id,p_actor_id,p_command,p_key,p_payload) on conflict do nothing;
  select * into receipt from app_private.command_receipts where company_id=p_company_id and actor_membership_id=p_actor_id and command_name=p_command and command_key=p_key for update;
  if receipt.payload <> p_payload then raise exception using errcode='22023',message='IDEMPOTENCY_CONFLICT'; end if;
  return receipt.result;
end $$;

create function app_private.finish_command(p_company_id uuid,p_actor_id uuid,p_command text,p_key uuid,p_result jsonb)
returns void language sql security definer set search_path=''
as $$ update app_private.command_receipts set result=p_result where company_id=p_company_id and actor_membership_id=p_actor_id and command_name=p_command and command_key=p_key $$;

create function app_private.employee_json(p_employee public.employees)
returns jsonb language plpgsql stable security definer set search_path=''
as $$ declare result jsonb;
begin
  if not app_private.can_read_employee(p_employee.company_id,p_employee.id) then raise exception using errcode='42501',message='FORBIDDEN'; end if;
  select to_jsonb(p_employee) || jsonb_build_object('branch_name',b.name,'manager_membership_id',a.manager_membership_id,'manager_name',m.display_name)
  into result from (select 1) dummy left join public.branches b on b.company_id=p_employee.company_id and b.id=p_employee.branch_id
  left join public.manager_assignments a on a.company_id=p_employee.company_id and a.employee_id=p_employee.id and a.ended_at is null
  left join public.company_memberships m on m.company_id=a.company_id and m.id=a.manager_membership_id;
  return result;
end $$;

create function public.get_my_memberships()
returns jsonb language sql stable security invoker set search_path=''
as $$ select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'company_id',m.company_id,'company_name',c.name,
  'company_timezone',c.timezone,'role',m.role,'status',m.status,'display_name',m.display_name,'employee_id',
  (select e.id from public.employees e where e.company_id=m.company_id and e.membership_id=m.id and e.status='active' limit 1)) order by c.name),'[]'::jsonb)
  from public.company_memberships m join public.companies c on c.id=m.company_id
  where m.user_id=auth.uid() and m.status='active' and c.is_active $$;

create function public.list_employees(p_company_id uuid,p_search text default '',p_status text default 'all',p_offset int default 0,p_limit int default 25)
returns jsonb language plpgsql stable security invoker set search_path=''
as $$ declare items jsonb; total bigint;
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

create function public.get_employee(p_employee_id uuid)
returns jsonb language plpgsql stable security invoker set search_path=''
as $$ declare employee public.employees; result jsonb; contact public.employee_private;
begin
  select * into employee from public.employees where id=p_employee_id;
  if employee.id is null then raise exception using errcode='42501',message='NOT_FOUND_OR_FORBIDDEN'; end if;
  result:=app_private.employee_json(employee);
  select * into contact from public.employee_private where employee_id=employee.id;
  if contact.employee_id is not null then result:=result||jsonb_build_object('email',contact.email,'phone',contact.phone); end if;
  return result;
end $$;

create function public.list_branches(p_company_id uuid)
returns jsonb language sql stable security invoker set search_path=''
as $$ select coalesce(jsonb_agg(to_jsonb(b) order by b.name),'[]'::jsonb) from public.branches b where b.company_id=p_company_id $$;

create function public.list_managers(p_company_id uuid)
returns jsonb language plpgsql stable security invoker set search_path=''
as $$ begin
  if not app_private.is_admin(p_company_id) then raise exception using errcode='42501',message='FORBIDDEN'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'display_name',m.display_name) order by m.display_name),'[]'::jsonb)
    from public.company_memberships m where m.company_id=p_company_id and m.role='manager' and m.status='active');
end $$;

create function public.list_memberships(p_company_id uuid)
returns jsonb language plpgsql stable security invoker set search_path=''
as $$ begin
  if not app_private.is_admin(p_company_id) then raise exception using errcode='42501',message='FORBIDDEN'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'display_name',m.display_name,'role',m.role,'status',m.status,'row_version',m.row_version,
    'employee_id',(select e.id from public.employees e where e.company_id=m.company_id and e.membership_id=m.id and e.status='active' limit 1)) order by m.display_name),'[]'::jsonb)
    from public.company_memberships m where m.company_id=p_company_id);
end $$;

create function public.get_dashboard(p_company_id uuid)
returns jsonb language plpgsql stable security invoker set search_path=''
as $$ declare result jsonb; recent jsonb;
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

create function public.save_employee(p_company_id uuid,p_employee jsonb,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$ declare actor public.company_memberships; employee public.employees; result jsonb; saved jsonb; target_id uuid;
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

create function public.deactivate_employee(p_employee_id uuid,p_expected_version bigint,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$ declare employee public.employees; actor public.company_memberships; member public.company_memberships; saved jsonb; result jsonb;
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

create function public.save_branch(p_company_id uuid,p_branch jsonb,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$ declare actor public.company_memberships; branch public.branches; saved jsonb; result jsonb; target_id uuid;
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

create function public.set_membership_access(p_membership_id uuid,p_role text,p_status text,p_expected_version bigint,p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$ declare member public.company_memberships; actor public.company_memberships; saved jsonb; result jsonb;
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

revoke all on all functions in schema app_private from public,anon,authenticated;
grant execute on function app_private.membership(uuid),app_private.is_admin(uuid),app_private.can_read_employee(uuid,uuid),app_private.can_read_private(uuid,uuid),app_private.employee_json(public.employees) to authenticated;
revoke all on all functions in schema public from public,anon;
grant execute on function public.get_my_memberships(),public.list_employees(uuid,text,text,int,int),public.get_employee(uuid),public.list_branches(uuid),public.list_managers(uuid),public.list_memberships(uuid),public.get_dashboard(uuid),public.save_employee(uuid,jsonb,uuid),public.deactivate_employee(uuid,bigint,uuid),public.save_branch(uuid,jsonb,uuid),public.set_membership_access(uuid,text,text,bigint,uuid) to authenticated;

commit;
