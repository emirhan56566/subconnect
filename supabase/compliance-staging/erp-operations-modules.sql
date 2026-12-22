-- ERP operations extensions, staging only. No accounting, money movement or external dispatch.
create table gewerkora_erp.documents(
 id uuid primary key default gen_random_uuid(),job_id uuid not null references gewerkora_v2.jobs(id),
 actor_id uuid not null references auth.users(id), previous_id uuid unique references gewerkora_erp.documents(id),
 title text not null check(length(btrim(title)) between 3 and 160),
 filename text not null check(length(filename) between 5 and 180 and filename !~ '[[:cntrl:]/\\]' and lower(right(filename,4))='.pdf'),
 category text not null check(category in ('offer','contract','evidence','other')),
 content bytea not null check(octet_length(content) between 5 and 2000000 and substring(content from 1 for 5)=decode('255044462d','hex')),
 sha256_hex text generated always as (encode(sha256(content),'hex')) stored,
 created_at timestamptz not null default now()
);
create index erp_documents_job on gewerkora_erp.documents(job_id,created_at desc);
create table gewerkora_erp.expenses(
 id uuid primary key default gen_random_uuid(),actor_id uuid not null references auth.users(id),
 category text not null check(category in ('software','marketing','office','travel','professional','other')),
 title text not null check(length(btrim(title)) between 3 and 160), gross_cents bigint not null check(gross_cents between 1 and 100000000),
 expense_on date not null, note text not null check(length(btrim(note)) between 3 and 1000), created_at timestamptz not null default now()
);
create table gewerkora_erp.support_tickets(
 id uuid primary key default gen_random_uuid(),job_id uuid not null references gewerkora_v2.jobs(id),actor_id uuid not null references auth.users(id),
 title text not null check(length(btrim(title)) between 3 and 160),body text not null check(length(btrim(body)) between 3 and 2000),
 priority text not null check(priority in ('normal','high','urgent')),created_at timestamptz not null default now()
);
create table gewerkora_erp.support_events(
 id bigint generated always as identity primary key,ticket_id uuid not null references gewerkora_erp.support_tickets(id),
 actor_id uuid not null references auth.users(id),state text not null check(state in ('open','review','waiting','resolved')),
 note text not null check(length(btrim(note)) between 3 and 1000),created_at timestamptz not null default now()
);
create index erp_support_state on gewerkora_erp.support_events(ticket_id,id desc);
create table gewerkora_erp.knowledge_pages(
 id uuid primary key default gen_random_uuid(),actor_id uuid not null references auth.users(id),
 page_key uuid not null,previous_id uuid unique references gewerkora_erp.knowledge_pages(id),
 title text not null check(length(btrim(title)) between 3 and 160),body text not null check(length(btrim(body)) between 3 and 10000),
 created_at timestamptz not null default now()
);
create index erp_knowledge_key on gewerkora_erp.knowledge_pages(page_key,created_at desc);
create table gewerkora_erp.staff_time(
 id uuid primary key default gen_random_uuid(),actor_id uuid not null references auth.users(id),
 task_id uuid not null references gewerkora_v2.case_tasks(id),request_key uuid not null unique,
 work_on date not null,minutes int not null check(minutes between 1 and 720),
 note text not null check(length(btrim(note)) between 3 and 1000),created_at timestamptz not null default now()
);
create index erp_staff_time_actor on gewerkora_erp.staff_time(actor_id,work_on desc);
do $gw$ declare t text;begin
 foreach t in array array['documents','expenses','support_tickets','support_events','knowledge_pages','staff_time'] loop
 execute format('alter table gewerkora_erp.%I enable row level security',t);
 execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated,service_role',t);
 execute format('create trigger immutable_erp_history before update or delete on gewerkora_erp.%I for each row execute function gewerkora_admin_security.reject_mutation()',t);
 end loop;
end $gw$;
revoke all on all sequences in schema gewerkora_erp from public,anon,authenticated,service_role;
create function gewerkora_erp.owner_modules(p_module text,p_job uuid default null) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); out jsonb;
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 if p_module='documents' then
 if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Case required' using errcode='42501';end if;
 out:=(select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb) from (select d.id,d.previous_id,d.title,d.filename,d.category,octet_length(d.content) size_bytes,d.sha256_hex,d.created_at,not exists(select 1 from gewerkora_erp.documents n where n.previous_id=d.id) current_version from gewerkora_erp.documents d where d.job_id=p_job order by d.created_at desc,d.id limit 100)x);
 elsif p_module='expenses' then
 out:=jsonb_build_object('total_gross_cents',(select coalesce(sum(gross_cents),0)::text from gewerkora_erp.expenses),'items',(select coalesce(jsonb_agg(to_jsonb(x) order by x.expense_on desc,x.created_at desc),'[]'::jsonb) from (select id,category,title,gross_cents::text,expense_on,note,created_at from gewerkora_erp.expenses order by expense_on desc,created_at desc limit 100)x));
 elsif p_module='support' then
 out:=(select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb) from (select t.id,t.job_id,t.title,t.body,t.priority,t.created_at,coalesce(e.state,'open') state,coalesce(e.id,0)::text revision,e.note,j.title job_title from gewerkora_erp.support_tickets t join gewerkora_v2.jobs j on j.id=t.job_id left join lateral(select * from gewerkora_erp.support_events e where e.ticket_id=t.id order by e.id desc limit 1)e on true where p_job is null or t.job_id=p_job order by t.created_at desc limit 100)x);
 elsif p_module='knowledge' then
 out:=(select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb) from (select k.id,k.page_key,k.title,k.body,k.created_at from gewerkora_erp.knowledge_pages k where not exists(select 1 from gewerkora_erp.knowledge_pages n where n.previous_id=k.id) order by k.created_at desc limit 100)x);
 elsif p_module='time' then
 out:=(select coalesce(jsonb_agg(to_jsonb(x) order by x.work_on desc,x.created_at desc),'[]'::jsonb) from (select t.id,t.task_id,a.title task_title,s.display_name,t.work_on,t.minutes,t.note,t.created_at from gewerkora_erp.staff_time t join gewerkora_v2.case_tasks a on a.id=t.task_id left join gewerkora_v2.staff_members s on s.user_id=t.actor_id order by t.work_on desc,t.created_at desc limit 100)x);
 else raise exception 'Unsupported module';end if;
 return jsonb_build_object('locked',false,'test_only',true,'data',out);
end $gw$;
create function gewerkora_erp.owner_module_write(p_action text,p_data jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); j uuid; prev uuid; target uuid; dt date; note text; b bytea; v bigint; k uuid; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 perform gewerkora_admin_security.require_lease();
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>2700000 then raise exception 'Test-only guard or invalid data';end if;
 if p_action='document' then
 if p_data->'explicit_test' is distinct from 'true'::jsonb then raise exception 'Explicit fictional test upload required';end if;
 j:=(p_data->>'job_id')::uuid;prev:=nullif(p_data->>'previous_id','')::uuid;
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case required' using errcode='42501';end if;
 if prev is not null and not exists(select 1 from gewerkora_erp.documents d where id=prev and job_id=j and not exists(select 1 from gewerkora_erp.documents n where n.previous_id=d.id)) then raise exception 'Invalid document version';end if;
 if length(coalesce(p_data->>'base64','')) not between 8 and 2666672 then raise exception 'PDF size limit';end if;
 b:=decode(p_data->>'base64','base64');
 if encode(sha256(b),'hex') is distinct from p_data->>'sha256' then raise exception 'File changed';end if;
 insert into gewerkora_erp.documents(job_id,actor_id,previous_id,title,filename,category,content) values(j,auth.uid(),prev,btrim(p_data->>'title'),p_data->>'filename',p_data->>'category',b) returning id into target;
 elsif p_action='expense' then
 dt:=(p_data->>'date')::date;if dt is null or dt>today then raise exception 'Invalid expense date';end if;
 insert into gewerkora_erp.expenses(actor_id,category,title,gross_cents,expense_on,note) values(auth.uid(),p_data->>'category',btrim(p_data->>'title'),(p_data->>'gross_cents')::bigint,dt,btrim(p_data->>'note')) returning id into target;
 elsif p_action='support_open' then
 j:=(p_data->>'job_id')::uuid;
 if not exists(select 1 from gewerkora_v2.jobs where id=j and kind in ('request','sos','direct')) then raise exception 'Case required' using errcode='42501';end if;
 insert into gewerkora_erp.support_tickets(job_id,actor_id,title,body,priority) values(j,auth.uid(),btrim(p_data->>'title'),btrim(p_data->>'body'),p_data->>'priority') returning id into target;
 elsif p_action='support_state' then
 target:=(p_data->>'ticket_id')::uuid;
 perform 1 from gewerkora_erp.support_tickets where id=target for update;
 if not found then raise exception 'Ticket not found';end if;
 select coalesce(max(id),0) into v from gewerkora_erp.support_events where ticket_id=target;
 if v is distinct from (p_data->>'expected')::bigint then raise exception 'Ticket changed' using errcode='40001';end if;
 insert into gewerkora_erp.support_events(ticket_id,actor_id,state,note) values(target,auth.uid(),p_data->>'state',btrim(p_data->>'note'));
 elsif p_action='knowledge' then
 prev:=nullif(p_data->>'previous_id','')::uuid;
 if prev is null then k:=gen_random_uuid();else
 select page_key into strict k from gewerkora_erp.knowledge_pages where id=prev for update;
 if exists(select 1 from gewerkora_erp.knowledge_pages where previous_id=prev) then raise exception 'Page changed' using errcode='40001';end if;end if;
 insert into gewerkora_erp.knowledge_pages(actor_id,page_key,previous_id,title,body) values(auth.uid(),k,prev,btrim(p_data->>'title'),btrim(p_data->>'body')) returning id into target;
 else raise exception 'Unsupported module action';end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'id',target);
end $gw$;
create function gewerkora_erp.document_get(p_id uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); d gewerkora_erp.documents%rowtype;
begin
 select * into strict d from gewerkora_erp.documents where id=p_id;
 if not exists(select 1 from gewerkora_v2.jobs where id=d.job_id and kind in ('request','sos','direct')) or encode(sha256(d.content),'hex') is distinct from d.sha256_hex then raise exception 'Document unavailable' using errcode='42501';end if;
 return jsonb_build_object('test_only',true,'filename',d.filename,'sha256',d.sha256_hex,'size_bytes',octet_length(d.content),'base64',replace(encode(d.content,'base64'),chr(10),''));
end $gw$;
-- Staff never receives any owner data. Live session and existing active task assignment only.
create function gewerkora_erp.staff_actor() returns uuid language plpgsql stable security invoker set search_path=pg_catalog as $gw$
declare a uuid:=auth.uid(); sid text:=auth.jwt()->>'session_id';
begin
 if a is null or auth.jwt()->>'role' is distinct from 'authenticated' or sid is null or sid !~ '^[0-9a-fA-F-]{36}$' then raise exception 'Staff session required' using errcode='42501';end if;
 if not exists(select 1 from gewerkora_v2.staff_members m join auth.users u on u.id=m.user_id join auth.sessions s on s.user_id=u.id and s.id=sid::uuid where m.user_id=a and m.active and m.role in ('researcher','coordinator') and u.email_confirmed_at is not null and not coalesce(u.is_anonymous,false) and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now()) and (s.not_after is null or s.not_after>now()) and s.oauth_client_id is null) then raise exception 'Staff session required' using errcode='42501';end if;
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled) then raise exception 'Staging gate closed' using errcode='42501';end if;
 return a;
end $gw$;
create function gewerkora_erp.staff_time_list() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare a uuid:=gewerkora_erp.staff_actor();
begin
 return coalesce((select jsonb_agg(to_jsonb(x) order by x.work_on desc,x.created_at desc) from (select t.id,t.task_id,a.title task_title,t.work_on,t.minutes,t.note,t.created_at from gewerkora_erp.staff_time t join gewerkora_v2.case_tasks a on a.id=t.task_id where t.actor_id=gewerkora_erp.staff_actor() order by t.work_on desc,t.created_at desc limit 100)x),'[]'::jsonb);
end $gw$;
create function gewerkora_erp.staff_time_add(p_task uuid,p_date date,p_minutes int,p_note text,p_key uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare a uuid:=gewerkora_erp.staff_actor(); total int;
begin
 if p_date is null or p_date>(now() at time zone 'Europe/Berlin')::date or p_date<(now() at time zone 'Europe/Berlin')::date-90 then raise exception 'Invalid work date';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-staff-time:'||a::text||':'||p_date::text,0));
 if not exists(select 1 from gewerkora_v2.staff_assignments s join gewerkora_v2.case_tasks t on t.id=s.task_id where s.task_id=p_task and s.assignee=a and s.state in ('assigned','in_progress','submitted','returned','accepted')) then raise exception 'Own task required' using errcode='42501';end if;
 select coalesce(sum(minutes),0) into total from gewerkora_erp.staff_time where actor_id=a and work_on=p_date;
 if p_minutes is null or total+p_minutes>1440 then raise exception 'Invalid daily minutes';end if;
 insert into gewerkora_erp.staff_time(actor_id,task_id,request_key,work_on,minutes,note) values(a,p_task,p_key,p_date,p_minutes,btrim(p_note));
 return jsonb_build_object('recorded',true,'test_only',true);
end $gw$;
revoke all on function gewerkora_erp.owner_modules(text,uuid),gewerkora_erp.owner_module_write(text,jsonb),gewerkora_erp.document_get(uuid),gewerkora_erp.staff_actor(),gewerkora_erp.staff_time_list(),gewerkora_erp.staff_time_add(uuid,date,int,text,uuid) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.owner_modules(text,uuid),gewerkora_erp.owner_module_write(text,jsonb),gewerkora_erp.document_get(uuid),gewerkora_erp.staff_time_list(),gewerkora_erp.staff_time_add(uuid,date,int,text,uuid) to authenticated;
create function public.gw_erp_modules(p_module text,p_job uuid default null) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.owner_modules(p_module,p_job) $gw$;
create function public.gw_erp_module_write(p_action text,p_data jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.owner_module_write(p_action,p_data) $gw$;
create function public.gw_erp_document_get(p_id uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.document_get(p_id) $gw$;
create function public.gw_erp_staff_time_list() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.staff_time_list() $gw$;
create function public.gw_erp_staff_time_add(p_task uuid,p_date date,p_minutes int,p_note text,p_key uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.staff_time_add(p_task,p_date,p_minutes,p_note,p_key) $gw$;
revoke all on function public.gw_erp_modules(text,uuid),public.gw_erp_module_write(text,jsonb),public.gw_erp_document_get(uuid),public.gw_erp_staff_time_list(),public.gw_erp_staff_time_add(uuid,date,int,text,uuid) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_modules(text,uuid),public.gw_erp_module_write(text,jsonb),public.gw_erp_document_get(uuid),public.gw_erp_staff_time_list(),public.gw_erp_staff_time_add(uuid,date,int,text,uuid) to authenticated;
