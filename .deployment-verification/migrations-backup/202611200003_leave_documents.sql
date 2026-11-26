begin;
-- Private immutable objects: only the applicant can insert; readers follow current employee scope.
do $$ begin
 if exists(select 1 from storage.buckets where id='workforce-leave-documents' and public) then raise exception 'LEAVE_BUCKET_MUST_BE_PRIVATE';end if;
end $$;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('workforce-leave-documents','workforce-leave-documents',false,5242880,array['application/pdf','image/jpeg','image/png'])
on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
create function public.prepare_leave_attachment(p_company_id uuid,p_name text,p_mime text,p_size bigint,p_key uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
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
create function app_private.leave_object_access(p_name text,p_write boolean) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.leave_attachments d where d.object_name=p_name and
 case when p_write then (app_private.membership(d.company_id)).id=d.uploaded_by and exists(select 1 from public.employees e where e.id=d.employee_id and e.company_id=d.company_id and e.status='active' and e.membership_id=d.uploaded_by)
 else app_private.can_read_employee(d.company_id,d.employee_id) end)
$$;
create policy leave_document_read on storage.objects for select to authenticated using(bucket_id='workforce-leave-documents' and app_private.leave_object_access(name,false));
create policy leave_document_insert on storage.objects for insert to authenticated with check(bucket_id='workforce-leave-documents' and app_private.leave_object_access(name,true));
create or replace function app_private.leave_attachment_ready(p_attachment uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.leave_attachments d join storage.objects o on o.bucket_id='workforce-leave-documents' and o.name=d.object_name
 where d.id=p_attachment and app_private.can_read_employee(d.company_id,d.employee_id) and (o.metadata->>'size')::bigint=d.byte_size and o.metadata->>'mimetype'=d.content_type)
$$;
revoke all on function public.prepare_leave_attachment(uuid,text,text,bigint,uuid) from public,anon;
grant execute on function public.prepare_leave_attachment(uuid,text,text,bigint,uuid) to authenticated;
revoke all on function app_private.leave_object_access(text,boolean) from public,anon;
grant execute on function app_private.leave_object_access(text,boolean) to authenticated;
create or replace function public.get_attendance_detail(p_company_id uuid,p_employee_id uuid,p_date date)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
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
notify pgrst,'reload schema';
commit;
