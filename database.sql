begin;
create table if not exists public.sc_admins(user_id uuid primary key references auth.users(id) on delete cascade);
create table if not exists public.sc_requests(
 id uuid primary key default gen_random_uuid(), created_at timestamptz not null default now(), kind text not null check(kind in ('project','sos','contact')), payload jsonb not null, status text not null default 'Neu' check(status in ('Neu','In Recherche','Kontakt hergestellt','Vermittelt','Abgeschlossen','Abgelehnt')), tracking_token uuid not null default gen_random_uuid() unique, internal_note text not null default '', partner text not null default '', commission numeric(12,2) not null default 0 check(commission>=0), follow_up date);
create table if not exists public.sc_outbox(id bigint generated always as identity primary key, request_id uuid references public.sc_requests(id) on delete cascade, created_at timestamptz default now(), sent_at timestamptz, last_error text);
create table if not exists public.sc_launch_control (
 singleton boolean primary key default true check(singleton),
 intake_enabled boolean not null default false
);
insert into public.sc_launch_control(singleton,intake_enabled) values(true,false) on conflict(singleton) do update set intake_enabled=false;
alter table public.sc_launch_control enable row level security;
revoke all on public.sc_launch_control from public,anon,authenticated;
alter table public.sc_admins enable row level security;
alter table public.sc_requests enable row level security;
alter table public.sc_outbox enable row level security;
create or replace function public.sc_is_admin() returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.sc_admins where user_id=auth.uid()) $$;
revoke all on function public.sc_is_admin() from public;
grant execute on function public.sc_is_admin() to authenticated;
revoke all on public.sc_admins,public.sc_requests,public.sc_outbox from anon,authenticated;
grant select on public.sc_requests to authenticated;
grant update(status,internal_note,partner,commission,follow_up) on public.sc_requests to authenticated;
grant select on public.sc_outbox to authenticated;
drop policy if exists sc_admin_read on public.sc_requests;
create policy sc_admin_read on public.sc_requests for select to authenticated using(public.sc_is_admin());
drop policy if exists sc_admin_update on public.sc_requests;
create policy sc_admin_update on public.sc_requests for update to authenticated using(public.sc_is_admin()) with check(public.sc_is_admin());
drop policy if exists sc_outbox_read on public.sc_outbox;
create policy sc_outbox_read on public.sc_outbox for select to authenticated using(public.sc_is_admin());
create or replace function public.sc_submit(p_kind text,p_payload jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare r public.sc_requests; clean jsonb;
begin
 if not exists(select 1 from public.sc_launch_control where singleton and intake_enabled) then raise exception 'Anfrageannahme noch nicht freigegeben'; end if;
 if p_kind not in ('project','sos','contact') or jsonb_typeof(p_payload) is distinct from 'object' or octet_length(p_payload::text)>24000 then raise exception 'Ungültige Anfrage'; end if;
 if length(trim(coalesce(p_payload->>'name',''))) not between 2 and 200 or length(trim(coalesce(p_payload->>'description',''))) not between 3 and 12000 then raise exception 'Name und Beschreibung erforderlich'; end if;
 if p_kind <> 'sos' and coalesce(p_payload->>'email','') !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then raise exception 'E-Mail erforderlich'; end if;
 if p_kind <> 'contact' and (coalesce(p_payload->>'zip','') !~ '^[0-9]{5}$' or length(coalesce(p_payload->>'trade','')) not between 1 and 100) then raise exception 'Gewerk und PLZ erforderlich'; end if;
 if p_kind='sos' and length(trim(coalesce(p_payload->>'phone',''))) not between 5 and 40 then raise exception 'Rückrufnummer erforderlich'; end if;
 if coalesce(p_payload->>'privacy','') <> 'yes' then raise exception 'Datenschutzhinweis erforderlich'; end if;
 select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) into clean from jsonb_each(p_payload) where key in ('name','email','phone','trade','zip','kind','title','start','budget','description','urgency','deadline','area','duration','capacity','privacy');
 insert into public.sc_requests(kind,payload) values(p_kind,clean) returning * into r;
 insert into public.sc_outbox(request_id) values(r.id);
 return jsonb_build_object('id',r.id,'token',r.tracking_token);
end $$;
revoke all on function public.sc_submit(text,jsonb) from public;
grant execute on function public.sc_submit(text,jsonb) to anon,authenticated;
create or replace function public.sc_track(p_token uuid) returns jsonb language sql stable security definer set search_path='' as $$ select jsonb_build_object('id',id,'created_at',created_at,'status',status) from public.sc_requests where tracking_token=p_token $$;
revoke all on function public.sc_track(uuid) from public;
grant execute on function public.sc_track(uuid) to anon,authenticated;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('sc-documents','sc-documents',false,10485760,array['application/pdf','image/jpeg','image/png']) on conflict(id) do nothing;
drop policy if exists sc_documents_admin on storage.objects;
create policy sc_documents_admin on storage.objects for all to authenticated using(bucket_id='sc-documents' and public.sc_is_admin()) with check(bucket_id='sc-documents' and public.sc_is_admin());
-- Retention management: review each closed request, not blanket deletion of tax or dispute records.
alter table public.sc_requests add column if not exists closed_at timestamptz;
alter table public.sc_requests add column if not exists retain_until timestamptz;
alter table public.sc_requests add column if not exists legal_hold boolean not null default false;
create or replace function public.sc_set_closed_at() returns trigger language plpgsql set search_path='' as $$
begin
 if new.status in ('Abgeschlossen','Abgelehnt') then
   if old.status not in ('Abgeschlossen','Abgelehnt') or new.closed_at is null then new.closed_at=now(); end if;
 else new.closed_at=null; end if;
 return new;
end $$;
drop trigger if exists sc_closed_at on public.sc_requests;
create trigger sc_closed_at before update of status on public.sc_requests for each row execute function public.sc_set_closed_at();
-- No automatic deletion until storage, backups, tax retention and legal holds are coordinated.
-- Review candidates privately using SQL Editor, excluding commissioned and potentially contract-related requests:
-- select id,closed_at from public.sc_requests where status='Abgelehnt' and commission=0 and not legal_hold and closed_at < now()-interval '6 months' and (retain_until is null or retain_until < now());
-- ERP module: owner-only financial permissions, assigned cases for staff.
create table if not exists public.sc_staff(user_id uuid primary key references auth.users(id) on delete cascade, display_name text not null, role text not null check(role in ('mediator','finance','lead')), active boolean not null default true);
alter table public.sc_staff enable row level security;
revoke all on public.sc_staff from public,anon,authenticated;
grant select on public.sc_staff to authenticated;
drop policy if exists sc_staff_read on public.sc_staff;
create policy sc_staff_read on public.sc_staff for select to authenticated using(public.sc_is_admin() or user_id=auth.uid());
alter table public.sc_requests add column if not exists assigned_to uuid references auth.users(id) on delete set null;
create or replace function public.sc_role() returns text language sql stable security definer set search_path='' as $$ select case when public.sc_is_admin() then 'owner' else (select role from public.sc_staff where user_id=auth.uid() and active) end $$;
revoke all on function public.sc_role() from public;
grant execute on function public.sc_role() to authenticated;
create or replace function public.sc_case_access(p_id uuid) returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.sc_requests where id=p_id and (public.sc_is_admin() or (public.sc_role() in ('mediator','lead') and assigned_to=auth.uid()))) $$;
revoke all on function public.sc_case_access(uuid) from public;
grant execute on function public.sc_case_access(uuid) to authenticated;
-- Staff receive only explicitly selected case fields via RPC, never direct table access.
create or replace function public.sc_cases() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'kind',kind,'created_at',created_at,'status',status,'payload',payload,'internal_note',internal_note,'partner',partner,'follow_up',follow_up,'assigned_to',assigned_to,'commission',case when public.sc_is_admin() then commission else null end) order by created_at desc),'[]'::jsonb) from (select * from public.sc_requests where public.sc_case_access(id) order by created_at desc limit 500) q
$$;
revoke all on function public.sc_cases() from public;
grant execute on function public.sc_cases() to authenticated;
create table if not exists public.sc_steps(code text primary key, position integer not null, title text not null);
insert into public.sc_steps values ('qualify',1,'Anfrage qualifizieren'),('customer',2,'Kundenakte zuordnen'),('scope',3,'Projektanforderungen bestätigen'),('fee',4,'Vergütung vereinbaren'),('research',5,'Fachbetriebe recherchieren'),('evidence',6,'Nachweise beurteilen'),('capacity',7,'Kapazitäten erfragen'),('privacy',8,'Datenweitergabe abstimmen'),('handover',9,'Kontaktvermittlung dokumentieren'),('contract',10,'Hauptvertrag nachverfolgen'),('claim',11,'Provisionsanspruch prüfen'),('invoice',12,'Rechnungsfreigabe vorbereiten'),('close',13,'Vorgang abschließen') on conflict(code) do nothing;
alter table public.sc_steps enable row level security;
revoke all on public.sc_steps from public,anon,authenticated;
grant select on public.sc_steps to authenticated;
drop policy if exists sc_steps_read on public.sc_steps;
create policy sc_steps_read on public.sc_steps for select to authenticated using(public.sc_role() is not null);
create table if not exists public.sc_progress(request_id uuid references public.sc_requests(id) on delete cascade, code text references public.sc_steps(code), done boolean not null default false, evidence text not null default '', updated_at timestamptz not null default now(), updated_by uuid references auth.users(id), primary key(request_id,code));
alter table public.sc_progress enable row level security;
revoke all on public.sc_progress from public,anon,authenticated;
grant select on public.sc_progress to authenticated;
drop policy if exists sc_progress_read on public.sc_progress;
create policy sc_progress_read on public.sc_progress for select to authenticated using(public.sc_case_access(request_id));
create table if not exists public.sc_audit(id bigint generated always as identity primary key, request_id uuid references public.sc_requests(id) on delete cascade, actor uuid references auth.users(id), action text not null, happened_at timestamptz not null default now());
alter table public.sc_audit enable row level security;
revoke all on public.sc_audit from public,anon,authenticated;
grant select on public.sc_audit to authenticated;
drop policy if exists sc_audit_read on public.sc_audit;
create policy sc_audit_read on public.sc_audit for select to authenticated using(public.sc_is_admin());
create or replace function public.sc_step_save(p_id uuid,p_code text,p_done boolean,p_evidence text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.sc_case_access(p_id) then raise exception 'Kein Zugriff'; end if;
 if p_code in ('fee','claim','invoice','close') and not public.sc_is_admin() then raise exception 'Freigabe durch Geschäftsführung erforderlich'; end if;
 if p_done and length(trim(coalesce(p_evidence,'')))<3 then raise exception 'Nachweis erforderlich'; end if;
 if length(coalesce(p_evidence,''))>2000 then raise exception 'Nachweis zu lang'; end if;
 insert into public.sc_progress(request_id,code,done,evidence,updated_by) values(p_id,p_code,p_done,coalesce(p_evidence,''),auth.uid()) on conflict(request_id,code) do update set done=excluded.done,evidence=excluded.evidence,updated_by=auth.uid(),updated_at=now();
 insert into public.sc_audit(request_id,actor,action) values(p_id,auth.uid(),'SOP:'||p_code||':'||p_done::text);
end $$;
revoke all on function public.sc_step_save(uuid,text,boolean,text) from public;
grant execute on function public.sc_step_save(uuid,text,boolean,text) to authenticated;
create or replace function public.sc_case_save(p_id uuid,p_status text,p_note text,p_partner text,p_follow date,p_commission numeric,p_assigned uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.sc_case_access(p_id) then raise exception 'Kein Zugriff'; end if;
 if p_status not in ('Neu','In Recherche','Kontakt hergestellt','Vermittelt','Abgeschlossen','Abgelehnt') then raise exception 'Ungültiger Status'; end if;
 if p_status in ('Vermittelt','Abgeschlossen','Abgelehnt') and not public.sc_is_admin() then raise exception 'Geschäftsführung erforderlich'; end if;
 if p_status in ('Kontakt hergestellt','Vermittelt','Abgeschlossen') and not exists(select 1 from public.sc_progress where request_id=p_id and code='handover' and done) then raise exception 'Vermittlungsnachweis fehlt'; end if;
 if p_status in ('Vermittelt','Abgeschlossen') and not exists(select 1 from public.sc_progress where request_id=p_id and code='contract' and done) then raise exception 'Vertragsnachweis fehlt'; end if;
 if p_status='Abgeschlossen' and not exists(select 1 from public.sc_progress where request_id=p_id and code='close' and done) then raise exception 'Abschlussfreigabe fehlt'; end if;
 if public.sc_is_admin() and p_assigned is not null and not exists(select 1 from public.sc_staff where user_id=p_assigned and active and role in ('mediator','lead')) then raise exception 'Ungültige Zuweisung'; end if;
 update public.sc_requests set status=p_status,internal_note=left(coalesce(p_note,''),12000),partner=left(coalesce(p_partner,''),12000),follow_up=p_follow,commission=case when public.sc_is_admin() then coalesce(p_commission,0) else commission end,assigned_to=case when public.sc_is_admin() then p_assigned else assigned_to end where id=p_id;
 insert into public.sc_audit(request_id,actor,action) values(p_id,auth.uid(),'Status:'||p_status);
end $$;
revoke all on function public.sc_case_save(uuid,text,text,text,date,numeric,uuid) from public;
grant execute on function public.sc_case_save(uuid,text,text,text,date,numeric,uuid) to authenticated;
-- All case writes now go through controlled RPC; remove legacy direct write permission.
revoke update(status,internal_note,partner,commission,follow_up) on public.sc_requests from authenticated;
create table if not exists public.sc_tasks(id uuid primary key default gen_random_uuid(),request_id uuid references public.sc_requests(id) on delete cascade,title text not null,due date,done boolean not null default false,created_at timestamptz default now());
alter table public.sc_tasks enable row level security;
revoke all on public.sc_tasks from public,anon,authenticated;
grant select on public.sc_tasks to authenticated;
grant update(done) on public.sc_tasks to authenticated;
grant insert(request_id,title,due) on public.sc_tasks to authenticated;
drop policy if exists sc_task_read on public.sc_tasks;
create policy sc_task_read on public.sc_tasks for select to authenticated using(public.sc_case_access(request_id));
drop policy if exists sc_task_add on public.sc_tasks;
create policy sc_task_add on public.sc_tasks for insert to authenticated with check(public.sc_case_access(request_id) and length(title) between 3 and 200);
drop policy if exists sc_task_update on public.sc_tasks;
create policy sc_task_update on public.sc_tasks for update to authenticated using(public.sc_case_access(request_id)) with check(public.sc_case_access(request_id));
create or replace function public.sc_initial_task() returns trigger language plpgsql security definer set search_path='' as $$ begin insert into public.sc_tasks(request_id,title,due) values(new.id,case when new.kind='sos' then 'SOS-Anfrage zeitnah beurteilen (keine Kundenzusage)' else 'Anfrage qualifizieren' end,current_date); return new; end $$;
drop trigger if exists sc_new_task on public.sc_requests;
create trigger sc_new_task after insert on public.sc_requests for each row execute function public.sc_initial_task();

-- CRM directories, owner-managed, no public registration.
create table if not exists public.sc_customers(id uuid primary key default gen_random_uuid(),name text not null,email text,phone text,notes text not null default '',created_at timestamptz not null default now());
create unique index if not exists sc_customer_email_unique on public.sc_customers(lower(trim(email))) where email is not null and trim(email)<>'';
alter table public.sc_requests add column if not exists customer_id uuid references public.sc_customers(id) on delete set null;
create table if not exists public.sc_contractors(id uuid primary key default gen_random_uuid(),company text not null,trade text not null,region text not null default '',contact text not null default '',source text not null default '',notes text not null default '',review_due date,created_at timestamptz not null default now());
create table if not exists public.sc_documents(id uuid primary key default gen_random_uuid(),request_id uuid not null references public.sc_requests(id) on delete cascade,path text not null unique,label text not null,created_at timestamptz not null default now());
create table if not exists public.sc_invoice_queue(id uuid primary key default gen_random_uuid(),request_id uuid not null unique references public.sc_requests(id) on delete restrict,amount numeric(12,2) not null check(amount>0),state text not null default 'review' check(state in ('review','approved','processing','created','error','cancelled')),external_id text,last_error text,created_at timestamptz not null default now());
do $$ declare t text; begin foreach t in array array['sc_customers','sc_contractors','sc_documents','sc_invoice_queue'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public,anon,authenticated',t);
 execute format('grant select on public.%I to authenticated',t);
 execute format('drop policy if exists sc_owner_read on public.%I',t);
 execute format('create policy sc_owner_read on public.%I for select to authenticated using(public.sc_is_admin())',t);
 end loop; end $$;
grant insert(name,email,phone,notes),update(name,email,phone,notes) on public.sc_customers to authenticated;
grant insert(company,trade,region,contact,source,notes,review_due),update(company,trade,region,contact,source,notes,review_due) on public.sc_contractors to authenticated;
do $$ declare t text; begin foreach t in array array['sc_customers','sc_contractors'] loop
 execute format('drop policy if exists sc_owner_insert on public.%I',t);
 execute format('create policy sc_owner_insert on public.%I for insert to authenticated with check(public.sc_is_admin())',t);
 execute format('drop policy if exists sc_owner_update on public.%I',t);
 execute format('create policy sc_owner_update on public.%I for update to authenticated using(public.sc_is_admin()) with check(public.sc_is_admin())',t);
 end loop; end $$;
create or replace function public.sc_link_customer(p_id uuid,p_customer uuid) returns void language plpgsql security definer set search_path='' as $$ begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsführung'; end if;
 if not exists(select 1 from public.sc_customers where id=p_customer) then raise exception 'Kunde fehlt'; end if;
 update public.sc_requests set customer_id=p_customer where id=p_id;
 if not found then raise exception 'Vorgang fehlt'; end if;
 insert into public.sc_audit(request_id,actor,action) values(p_id,auth.uid(),'Kundenakte zugeordnet');
end $$;
revoke all on function public.sc_link_customer(uuid,uuid) from public;
grant execute on function public.sc_link_customer(uuid,uuid) to authenticated;
drop policy if exists sc_owner_read on public.sc_documents;
create policy sc_owner_read on public.sc_documents for select to authenticated using(public.sc_case_access(request_id));
grant insert(request_id,path,label) on public.sc_documents to authenticated;
drop policy if exists sc_doc_add on public.sc_documents;
create policy sc_doc_add on public.sc_documents for insert to authenticated with check(public.sc_case_access(request_id) and split_part(path,'/',1)=request_id::text and length(label) between 1 and 200);
-- Storage paths start with the request UUID. Staff can read/upload only assigned cases; no overwrite or deletion from UI.
create or replace function public.sc_can_access_path(p_path text) returns boolean language plpgsql stable security definer set search_path='' as $$ begin
 return public.sc_case_access(split_part(p_path,'/',1)::uuid);
 exception when invalid_text_representation then return false; end $$;
revoke all on function public.sc_can_access_path(text) from public;
grant execute on function public.sc_can_access_path(text) to authenticated;
drop policy if exists sc_documents_admin on storage.objects;
drop policy if exists sc_documents_read on storage.objects;
create policy sc_documents_read on storage.objects for select to authenticated using(bucket_id='sc-documents' and public.sc_can_access_path(name));
drop policy if exists sc_documents_add on storage.objects;
create policy sc_documents_add on storage.objects for insert to authenticated with check(bucket_id='sc-documents' and public.sc_can_access_path(name));
create or replace function public.sc_invoice_prepare(p_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare r public.sc_requests; v uuid;
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsführung'; end if;
 select * into r from public.sc_requests where id=p_id for update;
 if not found or r.commission<=0 or r.status not in ('Vermittelt','Abgeschlossen') or r.customer_id is null then raise exception 'Vermittlung, Kunde und Provision erforderlich'; end if;
 if exists(select 1 from (values('fee'),('contract'),('claim'),('invoice')) required(code) where not exists(select 1 from public.sc_progress p where p.request_id=p_id and p.code=required.code and p.done)) then raise exception 'Freigaben und Nachweise fehlen'; end if;
 insert into public.sc_invoice_queue(request_id,amount) values(p_id,r.commission) on conflict(request_id) do nothing returning id into v;
 if v is null then select id into v from public.sc_invoice_queue where request_id=p_id; end if;
 return v;
end $$;
revoke all on function public.sc_invoice_prepare(uuid) from public;
grant execute on function public.sc_invoice_prepare(uuid) to authenticated;
-- No automatic external sending: invoice drafts remain in review until verified tax, debtor and provider details exist.
create or replace function public.sc_case_customer(p_id uuid) returns uuid language sql stable security definer set search_path='' as $$ select customer_id from public.sc_requests where id=p_id and public.sc_case_access(id) $$;
revoke all on function public.sc_case_customer(uuid) from public;
grant execute on function public.sc_case_customer(uuid) to authenticated;
-- Owner-only review of retention candidates (no automatic deletion).
create or replace function public.sc_retention_review() returns jsonb language sql stable security definer set search_path='' as $$ select coalesce(jsonb_agg(jsonb_build_object('id',id,'closed_at',closed_at)),'[]'::jsonb) from public.sc_requests where public.sc_is_admin() and status='Abgelehnt' and commission=0 and not legal_hold and closed_at<now()-interval '6 months' and (retain_until is null or retain_until<now()) $$;
revoke all on function public.sc_retention_review() from public;
grant execute on function public.sc_retention_review() to authenticated;

-- Recurring internal SOP work: owner only, no employee HR data in public assets.
create table if not exists public.sc_process_catalog(code text primary key,title text not null,area text not null,checklist jsonb not null);
create table if not exists public.sc_process_runs(id uuid primary key default gen_random_uuid(),code text not null references public.sc_process_catalog(code),title text not null,due date,created_at timestamptz not null default now(),completed_at timestamptz);
create table if not exists public.sc_process_checks(run_id uuid not null references public.sc_process_runs(id) on delete cascade,position integer not null,evidence text not null,actor uuid references auth.users(id),checked_at timestamptz not null default now(),primary key(run_id,position));
do $$ declare t text; begin foreach t in array array['sc_process_catalog','sc_process_runs','sc_process_checks'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public,anon,authenticated',t);
 execute format('grant select on public.%I to authenticated',t);
 execute format('drop policy if exists sc_owner_read on public.%I',t);
 execute format('create policy sc_owner_read on public.%I for select to authenticated using(public.sc_is_admin())',t);
 end loop; end $$;
create or replace function public.sc_process_start(p_code text,p_title text,p_due date) returns uuid language plpgsql security definer set search_path='' as $$ declare v uuid; begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsführung'; end if;
 if length(trim(coalesce(p_title,''))) not between 3 and 200 then raise exception 'Titel erforderlich'; end if;
 insert into public.sc_process_runs(code,title,due) values(p_code,p_title,p_due) returning id into v; return v;
end $$;
revoke all on function public.sc_process_start(text,text,date) from public;
grant execute on function public.sc_process_start(text,text,date) to authenticated;
create or replace function public.sc_process_check(p_run uuid,p_position integer,p_evidence text) returns void language plpgsql security definer set search_path='' as $$ declare n integer; begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsführung'; end if;
 perform 1 from public.sc_process_runs where id=p_run and completed_at is null for update;
 if not found then raise exception 'Offener Prozess fehlt'; end if;
 select jsonb_array_length(c.checklist) into n from public.sc_process_runs r join public.sc_process_catalog c on c.code=r.code where r.id=p_run;
 if n is null or p_position not between 1 and n or length(trim(coalesce(p_evidence,''))) not between 3 and 2000 then raise exception 'Gültiger Schritt und Nachweis erforderlich'; end if;
 insert into public.sc_process_checks(run_id,position,evidence,actor) values(p_run,p_position,p_evidence,auth.uid()) on conflict(run_id,position) do update set evidence=excluded.evidence,actor=auth.uid(),checked_at=now();
 if (select count(*) from public.sc_process_checks where run_id=p_run)=n then update public.sc_process_runs set completed_at=now() where id=p_run; end if;
end $$;
revoke all on function public.sc_process_check(uuid,integer,text) from public;
grant execute on function public.sc_process_check(uuid,integer,text) to authenticated;
-- Operational follow-up view, restricted to assigned case or owner.
create or replace function public.sc_due_cases() returns jsonb language sql stable security definer set search_path='' as $$ select coalesce(jsonb_agg(jsonb_build_object('id',id,'follow_up',follow_up,'kind',kind,'status',status) order by follow_up),'[]'::jsonb) from public.sc_requests where public.sc_case_access(id) and follow_up<=current_date and status not in ('Abgeschlossen','Abgelehnt') $$;
revoke all on function public.sc_due_cases() from public;
grant execute on function public.sc_due_cases() to authenticated;

insert into public.sc_process_catalog(code,title,area,checklist) values
('OPS-01','Anfrageeingang und Priorisierung','Betrieb','["Freigegebene Original-SOP OPS-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-02','Kundenqualifizierung','Betrieb','["Freigegebene Original-SOP OPS-02 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-03','SOS-Auftragsbearbeitung','Betrieb','["Freigegebene Original-SOP OPS-03 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-04','Vergütungsvereinbarung','Betrieb','["Freigegebene Original-SOP OPS-04 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-05','Fachbetriebsrecherche und Ansprache','Betrieb','["Freigegebene Original-SOP OPS-05 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-06','Auftragsbezogene Unternehmensprüfung','Betrieb','["Freigegebene Original-SOP OPS-06 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-07','Kapazitätsprüfung und Angebote','Betrieb','["Freigegebene Original-SOP OPS-07 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-08','Kontaktvermittlung','Betrieb','["Freigegebene Original-SOP OPS-08 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-09','Nachfassen und Auftragsabschluss','Betrieb','["Freigegebene Original-SOP OPS-09 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-10','Provision und Rechnung','Betrieb','["Freigegebene Original-SOP OPS-10 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-11','Zahlungsverfolgung','Betrieb','["Freigegebene Original-SOP OPS-11 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-12','Reklamationen und Haftungsfälle','Betrieb','["Freigegebene Original-SOP OPS-12 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-13','Dateiablage und Dokumentenverwaltung','Betrieb','["Freigegebene Original-SOP OPS-13 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-14','Datenschutzanfragen','Betrieb','["Freigegebene Original-SOP OPS-14 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-15','Datenschutz- und IT-Sicherheitsvorfälle','Betrieb','["Freigegebene Original-SOP OPS-15 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-16','Löschung und Aufbewahrung','Betrieb','["Freigegebene Original-SOP OPS-16 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-17','Dienstleisterprüfung','Betrieb','["Freigegebene Original-SOP OPS-17 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-18','Mitarbeitereinarbeitung','Betrieb','["Freigegebene Original-SOP OPS-18 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-19','Mitarbeiteraustritt und Zugriffsprüfung','Betrieb','["Freigegebene Original-SOP OPS-19 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-20','Website-Änderungen und Veröffentlichung','Betrieb','["Freigegebene Original-SOP OPS-20 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-21','Werbung und Kundenakquise','Betrieb','["Freigegebene Original-SOP OPS-21 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-22','Betriebsfreigabe und Tagessteuerung','Betrieb','["Freigegebene Original-SOP OPS-22 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-23','Datensicherung und Wiederherstellung','Betrieb','["Freigegebene Original-SOP OPS-23 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('OPS-24','Vertrags- und Vorlagenpflege','Betrieb','["Freigegebene Original-SOP OPS-24 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('FIN-01','Eingangsrechnungen','Finanzen','["Freigegebene Original-SOP FIN-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('FIN-02','Ausgangsrechnungen','Finanzen','["Freigegebene Original-SOP FIN-02 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('FIN-03','Bank und Mahnwesen','Finanzen','["Freigegebene Original-SOP FIN-03 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('FIN-04','Monatsabschluss','Finanzen','["Freigegebene Original-SOP FIN-04 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('FIN-05','Automatisierung','Finanzen','["Freigegebene Original-SOP FIN-05 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('HR-01','Personalbedarf und Stellenausschreibung','Personal','["Freigegebene Original-SOP HR-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('HR-02','Bewerbungsverfahren','Personal','["Freigegebene Original-SOP HR-02 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('HR-03','Arbeitsvertrag und Einstellung','Personal','["Freigegebene Original-SOP HR-03 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('HR-04','Arbeitszeiterfassung','Personal','["Freigegebene Original-SOP HR-04 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('HR-05','Urlaub und Krankmeldung','Personal','["Freigegebene Original-SOP HR-05 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('HR-06','Mitarbeiterprovisionen','Personal','["Freigegebene Original-SOP HR-06 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('HR-07','Monatliche Lohnabrechnung','Personal','["Freigegebene Original-SOP HR-07 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('HR-08','Probezeit und Mitarbeitergespräche','Personal','["Freigegebene Original-SOP HR-08 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('HR-09','Abmahnung und arbeitsrechtliche Eskalation','Personal','["Freigegebene Original-SOP HR-09 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('HR-10','Beendigung des Arbeitsverhältnisses','Personal','["Freigegebene Original-SOP HR-10 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('QM-01','Interne Qualitätskontrolle','Qualität','["Freigegebene Original-SOP QM-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('QM-02','Fehler- und Verbesserungsmanagement','Qualität','["Freigegebene Original-SOP QM-02 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('EK-01','Beschaffung und Bestellfreigabe','Einkauf','["Freigegebene Original-SOP EK-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('EK-02','Lieferanten- und Abonnementverwaltung','Einkauf','["Freigegebene Original-SOP EK-02 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('AUTO-01','Automatisierungsentwicklung','Automatisierung','["Freigegebene Original-SOP AUTO-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('AUTO-02','Automatisierungsfehler bearbeiten','Automatisierung','["Freigegebene Original-SOP AUTO-02 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('GF-01','Wöchentliche Geschäftsführungskontrolle','Geschäftsführung','["Freigegebene Original-SOP GF-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('GF-02','Monatliche Unternehmensauswertung','Geschäftsführung','["Freigegebene Original-SOP GF-02 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('IT-01','IT-Notfall und Geschäftsfortführung','IT','["Freigegebene Original-SOP IT-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('IT-02','Verwendung künstlicher Intelligenz','IT','["Freigegebene Original-SOP IT-02 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('CTRL-01','Wöchentliche Kennzahlenkontrolle','Controlling','["Freigegebene Original-SOP CTRL-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('CTRL-02','Monatlicher Geschäftsbericht','Controlling','["Freigegebene Original-SOP CTRL-02 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('PRICE-01','Vergütung und Rabatt freigeben','Preisgestaltung','["Freigegebene Original-SOP PRICE-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('DEV-01','Markt und Region testen','Entwicklung','["Freigegebene Original-SOP DEV-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('DEV-02','Bestandskunden nachbetreuen','Entwicklung','["Freigegebene Original-SOP DEV-02 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('SAFE-01','Gefährdungsbeurteilung durchführen','Arbeitsschutz','["Freigegebene Original-SOP SAFE-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('SAFE-02','Mitarbeiter unterweisen','Arbeitsschutz','["Freigegebene Original-SOP SAFE-02 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('SAFE-03','Arbeitsunfall bearbeiten','Arbeitsschutz','["Freigegebene Original-SOP SAFE-03 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('GOV-01','Gründung und Behördenfristen','Gründung','["Freigegebene Original-SOP GOV-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('GOV-02','Werbestart freigeben','Gründung','["Freigegebene Original-SOP GOV-02 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('FIN-06','GoBD und Archivkontrolle','Finanzen','["Freigegebene Original-SOP FIN-06 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('FIN-07','Steuertermine kontrollieren','Finanzen','["Freigegebene Original-SOP FIN-07 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('SALES-01','Vertriebsgespräch führen','Vertrieb','["Freigegebene Original-SOP SALES-01 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb),
('QM-03','Fachbetriebsnachweise bewerten','Qualität','["Freigegebene Original-SOP QM-03 aus der Unternehmenszentrale öffnen; Zuständigkeit und Auslöser prüfen","SOP vollständig ausführen; erforderliche Unterlagen und Entscheidungen dokumentieren","Ergebnis, offene Ausnahmen und erforderliche Freigabe prüfen; Abschlussnachweis hinterlegen"]'::jsonb)
on conflict(code) do nothing;

-- Calendar and personal worklist. Dates use Europe/Berlin; statutory rules require explicit confirmation.
create table if not exists public.sc_calendar_rules(code text primary key,title text not null,category text not null,source text not null,frequency text not null,months integer[] not null default '{}',day_of_month integer,notes text not null);
insert into public.sc_calendar_rules(code,title,category,source,frequency,months,day_of_month,notes) values
('VAT-M','Umsatzsteuer-Voranmeldung monatlich','Steuern','https://www.gesetze-im-internet.de/ustg_1980/__18.html','monthly',array[1,2,3,4,5,6,7,8,9,10,11,12],10,'Nur bei monatlicher Pflicht ohne Dauerfristverlängerung; Vorperiode; Feiertage und Bescheid prüfen.'),
('VAT-Q','Umsatzsteuer-Voranmeldung quartalsweise','Steuern','https://www.gesetze-im-internet.de/ustg_1980/__18.html','quarterly',array[1,4,7,10],10,'Nur bei quartalsweiser Pflicht ohne Dauerfristverlängerung.'),
('VAT-M-DFV','Umsatzsteuer-Voranmeldung monatlich mit Dauerfristverlängerung','Steuern','https://www.gesetze-im-internet.de/ustdv_1980/__46.html','monthly',array[1,2,3,4,5,6,7,8,9,10,11,12],10,'Nur bei bestätigter Dauerfristverlängerung; vorletzter Monat. Sondervorauszahlung separat prüfen.'),
('VAT-Q-DFV','Umsatzsteuer-Voranmeldung quartalsweise mit Dauerfristverlängerung','Steuern','https://www.gesetze-im-internet.de/ustdv_1980/__46.html','quarterly',array[2,5,8,11],10,'Nur bei bestätigter Dauerfristverlängerung.'),
('TRADE-TAX','Gewerbesteuer-Vorauszahlung','Steuern','https://www.gesetze-im-internet.de/gewstg/__19.html','quarterly',array[2,5,8,11],15,'Nur bei festgesetzten Vorauszahlungen; Bescheid maßgeblich.'),
('INCOME-TAX','Einkommensteuer-Vorauszahlung','Steuern','https://www.gesetze-im-internet.de/estg/__37.html','quarterly',array[3,6,9,12],10,'Persönliche Steuer des Inhabers; nur bei Festsetzung; vertraulich.'),
('CORP-TAX','Körperschaftsteuer-Vorauszahlung','Steuern','https://www.gesetze-im-internet.de/kstg_1977/__31.html','quarterly',array[3,6,9,12],10,'Nur bei entsprechender Rechtsform und Festsetzung.'),
('PAYROLL-M','Lohnsteuer-Anmeldung monatlich','Personal','https://www.gesetze-im-internet.de/estg/__41a.html','monthly',array[1,2,3,4,5,6,7,8,9,10,11,12],10,'Nur bei bestätigtem monatlichem Anmeldungszeitraum.'),
('PAYROLL-Q','Lohnsteuer-Anmeldung quartalsweise','Personal','https://www.gesetze-im-internet.de/estg/__41a.html','quarterly',array[1,4,7,10],10,'Nur bei bestätigtem quartalsweisem Anmeldungszeitraum.'),
('PAYROLL-Y','Lohnsteuer-Anmeldung jährlich','Personal','https://www.gesetze-im-internet.de/estg/__41a.html','annual',array[1],10,'Nur bei bestätigtem jährlichem Anmeldungszeitraum.'),
('SOCIAL','Sozialversicherungsbeiträge und Beitragsnachweis','Personal','https://www.gesetze-im-internet.de/sgb_4/__23.html','manual','{}',null,'Drittletzter Bankarbeitstag; Beitragsnachweis früher; offiziellen Kalender der Einzugsstelle übernehmen.'),
('ANNUAL-TAX','Jahressteuererklärungen','Steuern','https://www.gesetze-im-internet.de/ao_1977/__149.html','manual','{}',null,'Abgabefrist nach Steuerjahr, Beratung und Bescheid prüfen.'),
('TRADE-REGISTER','Gewerbeanmeldung oder Ummeldung','Behörden','https://www.gesetze-im-internet.de/gewo/__14.html','manual','{}',null,'Anlassbezogen; vor/bei Tätigkeitsaufnahme bzw. Änderung klären.'),
('TAX-REGISTER','Fragebogen steuerliche Erfassung','Behörden','https://www.gesetze-im-internet.de/ao_1977/__138.html','manual','{}',null,'Anlassbezogen; Beginn und Monatsfrist prüfen.'),
('BG','Berufsgenossenschaft Anmeldung und Meldungen','Behörden','https://www.gesetze-im-internet.de/sgb_7/__192.html','manual','{}',null,'Zuständigkeit, Aufnahmefrist und jährliche Meldungen prüfen.'),
('IHK','IHK Beitragsbescheid und Rückfragen','Behörden','https://www.ihk.de/','manual','{}',null,'Bescheidabhängig; tatsächliche Frist erfassen.'),
('DISCLOSURE','Jahresabschluss Offenlegung oder Hinterlegung','Behörden','https://www.gesetze-im-internet.de/hgb/__325.html','manual','{}',null,'Nur bei entsprechender Rechtsform; Geschäftsjahr und Sonderregeln prüfen.'),
('INSURANCE','Versicherungsprüfung und Verlängerung','Betrieb','SOP 22 / Versicherungspolice','manual','{}',null,'Vertragsdatum und Kündigungsfrist übernehmen.'),
('MONTH-END','Monatsabschluss Lexware','Betrieb','FIN-04','monthly',array[1,2,3,4,5,6,7,8,9,10,11,12],5,'Interne Planfrist, keine gesetzliche Frist.'),
('KPI','Monatlicher Geschäftsbericht','Betrieb','CTRL-02','monthly',array[1,2,3,4,5,6,7,8,9,10,11,12],7,'Interne Planfrist.'),
('PRIVACY','Lösch- und Aufbewahrungsprüfung','Betrieb','OPS-16','monthly',array[1,2,3,4,5,6,7,8,9,10,11,12],15,'Keine automatische Löschung.'),
('SAFETY','Arbeitsschutz und Unterweisungsprüfung','Personal','SAFE-01 / SAFE-02','manual','{}',null,'Bei Einstellung, Änderung und erforderlicher Wiederholung.'),
('NOTICE','Individuelle Behörden- oder Bescheidfrist','Behörden','Bescheid / Schreiben','manual','{}',null,'Konkrete Frist aus Originalschreiben übernehmen.')
on conflict(code) do nothing;
create table if not exists public.sc_calendar_config(code text primary key references public.sc_calendar_rules(code),confirmed_by uuid references auth.users(id),confirmed_at timestamptz not null default now(),active boolean not null default true);
create table if not exists public.sc_calendar_items(id uuid primary key default gen_random_uuid(),title text not null check(length(trim(title)) between 3 and 200),category text not null check(category in ('Steuern','Behörden','Betrieb','Personal','Kunden','Persönlich')),due date not null,assigned_to uuid references auth.users(id) on delete cascade,created_by uuid references auth.users(id),rule_code text references public.sc_calendar_rules(code),nominal_date date,confirmed boolean not null default false,done boolean not null default false,evidence text not null default '',created_at timestamptz not null default now(),updated_at timestamptz not null default now(),unique(rule_code,nominal_date));
do $$ declare t text; begin foreach t in array array['sc_calendar_rules','sc_calendar_config','sc_calendar_items'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public,anon,authenticated',t);
 execute format('grant select on public.%I to authenticated',t);
 execute format('drop policy if exists sc_calendar_read on public.%I',t);
 end loop; end $$;
create policy sc_calendar_read on public.sc_calendar_rules for select to authenticated using(public.sc_is_admin());
create policy sc_calendar_read on public.sc_calendar_config for select to authenticated using(public.sc_is_admin());
create policy sc_calendar_read on public.sc_calendar_items for select to authenticated using(public.sc_role() is not null and ((category='Persönlich' and assigned_to=auth.uid()) or (category<>'Persönlich' and (public.sc_is_admin() or assigned_to=auth.uid()))));
create or replace function public.sc_calendar_add(p_title text,p_category text,p_due date,p_assigned uuid) returns uuid language plpgsql security definer set search_path='' as $$ declare v uuid; begin
 if public.sc_role() is null then raise exception 'Kein Zugriff'; end if;
 if p_category='Persönlich' then p_assigned=auth.uid(); elsif not public.sc_is_admin() then raise exception 'Nur Geschäftsführung'; end if;
 if p_assigned is not null and p_assigned<>auth.uid() and not exists(select 1 from public.sc_staff where user_id=p_assigned and active) then raise exception 'Ungültige Zuweisung'; end if;
 insert into public.sc_calendar_items(title,category,due,assigned_to,created_by,confirmed) values(p_title,p_category,p_due,p_assigned,auth.uid(),true) returning id into v; return v;
end $$;
create or replace function public.sc_calendar_complete(p_id uuid,p_done boolean,p_evidence text) returns void language plpgsql security definer set search_path='' as $$ declare r public.sc_calendar_items; begin
 select * into r from public.sc_calendar_items where id=p_id for update;
 if not found or public.sc_role() is null or not ((r.category='Persönlich' and r.assigned_to=auth.uid()) or (r.category<>'Persönlich' and (public.sc_is_admin() or r.assigned_to=auth.uid()))) then raise exception 'Kein Zugriff'; end if;
 if p_done and not r.confirmed then raise exception 'Frist zuerst bestätigen'; end if;
 if p_done and r.category in ('Steuern','Behörden','Personal') and length(trim(coalesce(p_evidence,'')))<3 then raise exception 'Nachweis erforderlich'; end if;
 update public.sc_calendar_items set done=p_done,evidence=left(coalesce(p_evidence,''),2000),updated_at=now() where id=p_id;
end $$;
create or replace function public.sc_calendar_activate(p_code text,p_active boolean) returns void language plpgsql security definer set search_path='' as $$ begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsführung'; end if;
 if p_active and exists(select 1 from public.sc_calendar_config where active and code<>p_code and ((code like 'VAT-%' and p_code like 'VAT-%') or (code like 'PAYROLL-%' and p_code like 'PAYROLL-%') or (code in ('INCOME-TAX','CORP-TAX') and p_code in ('INCOME-TAX','CORP-TAX')))) then raise exception 'Widersprüchliche Regel zuerst deaktivieren'; end if;
 insert into public.sc_calendar_config(code,active,confirmed_by) values(p_code,p_active,auth.uid()) on conflict(code) do update set active=excluded.active,confirmed_by=auth.uid(),confirmed_at=now();
end $$;
create or replace function public.sc_calendar_generate(p_year integer) returns integer language plpgsql security definer set search_path='' as $$ declare n integer; begin
 if not public.sc_is_admin() or p_year not between 2025 and 2100 then raise exception 'Nicht erlaubt'; end if;
 insert into public.sc_calendar_items(title,category,due,rule_code,nominal_date,created_by,confirmed)
 select r.title,r.category,make_date(p_year,m,r.day_of_month),r.code,make_date(p_year,m,r.day_of_month),auth.uid(),r.category='Betrieb'
 from public.sc_calendar_rules r join public.sc_calendar_config c on c.code=r.code and c.active cross join lateral unnest(r.months) m
 where r.day_of_month is not null and make_date(p_year,m,r.day_of_month)>=(now() at time zone 'Europe/Berlin')::date
 on conflict(rule_code,nominal_date) do nothing;
 get diagnostics n=row_count; return n;
end $$;
create or replace function public.sc_calendar_confirm(p_id uuid,p_due date) returns void language plpgsql security definer set search_path='' as $$ begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsführung'; end if;
 update public.sc_calendar_items set due=p_due,confirmed=true,updated_at=now() where id=p_id and category<>'Persönlich' and not done;
 if not found then raise exception 'Offener Unternehmenstermin fehlt'; end if;
end $$;
revoke all on function public.sc_calendar_add(text,text,date,uuid),public.sc_calendar_complete(uuid,boolean,text),public.sc_calendar_activate(text,boolean),public.sc_calendar_generate(integer),public.sc_calendar_confirm(uuid,date) from public;
grant execute on function public.sc_calendar_add(text,text,date,uuid),public.sc_calendar_complete(uuid,boolean,text),public.sc_calendar_activate(text,boolean),public.sc_calendar_generate(integer),public.sc_calendar_confirm(uuid,date) to authenticated;

-- Owner-controlled staff access. Authentication accounts must already exist.
alter table public.sc_staff add column if not exists case_work boolean not null default true;
alter table public.sc_staff add column if not exists contractor_read boolean not null default false;
create table if not exists public.sc_staff_audit(id bigint generated always as identity primary key, actor uuid not null, target uuid not null, settings jsonb not null, happened_at timestamptz not null default now());
alter table public.sc_staff_audit enable row level security;
revoke all on public.sc_staff_audit from public,anon,authenticated;
grant select on public.sc_staff_audit to authenticated;
drop policy if exists sc_staff_audit_owner on public.sc_staff_audit;
create policy sc_staff_audit_owner on public.sc_staff_audit for select to authenticated using(public.sc_is_admin());
create or replace function public.sc_permission(p_key text) returns boolean language sql stable security definer set search_path='' as $$
 select public.sc_is_admin() or coalesce((select case p_key when 'case_work' then case_work and role in ('mediator','lead') when 'contractor_read' then contractor_read else false end from public.sc_staff where user_id=auth.uid() and active),false)
$$;
revoke all on function public.sc_permission(text) from public;
grant execute on function public.sc_permission(text) to authenticated;
create or replace function public.sc_case_access(p_id uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.sc_requests where id=p_id and (public.sc_is_admin() or (public.sc_permission('case_work') and assigned_to=auth.uid())))
$$;
drop policy if exists sc_owner_read on public.sc_contractors;
create policy sc_owner_read on public.sc_contractors for select to authenticated using(public.sc_permission('contractor_read'));
create or replace function public.sc_staff_save(p_email text,p_name text,p_role text,p_active boolean,p_case_work boolean,p_contractor_read boolean) returns uuid language plpgsql security definer set search_path='' as $$
declare v uuid;
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 if length(trim(coalesce(p_name,''))) not between 2 and 200 or p_role not in ('mediator','lead','finance') or p_active is null or p_case_work is null or p_contractor_read is null then raise exception 'Ungültige Einstellungen'; end if;
 select id into v from auth.users where lower(email)=lower(trim(p_email));
 if v is null then raise exception 'Auth-Konto zuerst in Supabase anlegen'; end if;
 if exists(select 1 from public.sc_admins where user_id=v) then raise exception 'Geschäftsleitung kann hier nicht geändert werden'; end if;
 insert into public.sc_staff(user_id,display_name,role,active,case_work,contractor_read) values(v,trim(p_name),p_role,p_active,p_case_work,p_contractor_read) on conflict(user_id) do update set display_name=excluded.display_name,role=excluded.role,active=excluded.active,case_work=excluded.case_work,contractor_read=excluded.contractor_read;
 insert into public.sc_staff_audit(actor,target,settings) values(auth.uid(),v,jsonb_build_object('role',p_role,'active',p_active,'case_work',p_case_work,'contractor_read',p_contractor_read));
 return v;
end $$;
create or replace function public.sc_staff_list() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(s)||jsonb_build_object('email',u.email) order by s.display_name),'[]'::jsonb) from public.sc_staff s join auth.users u on u.id=s.user_id where public.sc_is_admin()
$$;
revoke all on function public.sc_staff_save(text,text,text,boolean,boolean,boolean),public.sc_staff_list() from public;
grant execute on function public.sc_staff_save(text,text,text,boolean,boolean,boolean),public.sc_staff_list() to authenticated;

-- Enterprise work registers. Separate module grants; sensitive records remain owner-only by default.
create table if not exists public.sc_module_catalog(code text primary key,title text not null,description text not null,delegable boolean not null default true);
insert into public.sc_module_catalog values
('sales','Vertrieb und Leads','Potenzielle Aufträge und nächste Schritte',true),
('communication','Kommunikationshistorie','Manuell dokumentierte Kontakte und Vereinbarungen',true),
('contracts','Vertragsregister','Vertragsreferenzen, Versionen und Fristen; keine digitale Signatur',true),
('tickets','Ticket-System','Beschwerden, interne Probleme und Eskalationen',true),
('procurement','Einkauf und Lieferanten','Bestellungen, Anbieter und Ausgaben',true),
('subscriptions','Abonnements und Lizenzen','Verlängerungen, Kündigungsfristen und Kosten',true),
('quality','Qualitätsmanagement','Prüfungen und Verbesserungen',true),
('privacy','Datenschutz','Anfragen und Vorfälle; keine automatische Löschung',false),
('authority','Behördenmanagement','Bescheide und Nachweise',false),
('hr','Personalorganisation','Organisatorische Aufgaben, keine Lohnabrechnung oder Gesundheitsakten',false),
('coverage','Vertretungsmanagement','Übergaben und Zuständigkeiten; keine automatische Rechteübertragung',true),
('knowledge','Wissensmanagement','Freigegebene SOP-Referenzen',true),
('automation','Automatisierungsregister','Manuelle Betriebsnachweise und Fehlerbehandlung',false),
('monitoring','Systemüberwachung','Manuelle Prüfungen, Störungen und Wiederherstellung',false),
('controlling','Controlling','Manuell erfasste Plan- und Istwerte',false),
('receivables','Forderungsmanagement','Lexware-Referenzen und Zahlungskontrolle',false),
('documents','Dokumentenregister','Versions- und Ablagereferenzen',true),
('marketing','Marketing','Kampagnen und Auswertung',true),
('risk','Risiko und Notfallmanagement','Risiken, Notfalltests und Maßnahmen',false)
on conflict(code) do nothing;
create table if not exists public.sc_module_grants(user_id uuid references public.sc_staff(user_id) on delete cascade,module text references public.sc_module_catalog(code),level integer not null check(level between 1 and 2),primary key(user_id,module));
create table if not exists public.sc_business_records(id uuid primary key default gen_random_uuid(),module text not null references public.sc_module_catalog(code),title text not null check(length(trim(title)) between 3 and 200),details text not null default '' check(length(details)<=12000),status text not null default 'open' check(status in ('open','working','review','done','cancelled')),due date,request_id uuid references public.sc_requests(id) on delete set null,assigned_to uuid references auth.users(id) on delete set null,reference text not null default '' check(length(reference)<=500),amount numeric(14,2),created_by uuid references auth.users(id),created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table if not exists public.sc_approvals(id uuid primary key default gen_random_uuid(),record_id uuid not null references public.sc_business_records(id) on delete restrict,requested_by uuid references auth.users(id),reason text not null check(length(trim(reason)) between 3 and 2000),state text not null default 'pending' check(state in ('pending','approved','rejected')),decision_note text,decided_by uuid references auth.users(id),created_at timestamptz not null default now(),decided_at timestamptz);
create unique index if not exists sc_one_pending_approval on public.sc_approvals(record_id) where state='pending';
create table if not exists public.sc_record_audit(id bigint generated always as identity primary key,record_id uuid references public.sc_business_records(id),actor uuid references auth.users(id),action text not null,happened_at timestamptz not null default now());
do $$ declare t text; begin foreach t in array array['sc_module_catalog','sc_module_grants','sc_business_records','sc_approvals','sc_record_audit'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public,anon,authenticated',t);
 execute format('grant select on public.%I to authenticated',t);
 execute format('drop policy if exists sc_enterprise_read on public.%I',t);
 end loop; end $$;
create or replace function public.sc_module_level(p_module text) returns integer language sql stable security definer set search_path='' as $$ select case when public.sc_is_admin() then 4 else coalesce((select g.level from public.sc_module_grants g join public.sc_staff s on s.user_id=g.user_id join public.sc_module_catalog c on c.code=g.module where g.user_id=auth.uid() and g.module=p_module and s.active and c.delegable),0) end $$;
create or replace function public.sc_record_access(p_id uuid,p_level integer) returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.sc_business_records r where r.id=p_id and public.sc_module_level(r.module)>=p_level and (public.sc_is_admin() or (r.assigned_to=auth.uid() and (r.request_id is null or public.sc_case_access(r.request_id))))) $$;
create policy sc_enterprise_read on public.sc_module_catalog for select to authenticated using(public.sc_module_level(code)>0);
create policy sc_enterprise_read on public.sc_module_grants for select to authenticated using(public.sc_is_admin() or (user_id=auth.uid() and public.sc_role() is not null));
create policy sc_enterprise_read on public.sc_business_records for select to authenticated using(public.sc_record_access(id,1));
create policy sc_enterprise_read on public.sc_approvals for select to authenticated using(public.sc_is_admin() or (requested_by=auth.uid() and public.sc_record_access(record_id,1)));
create policy sc_enterprise_read on public.sc_record_audit for select to authenticated using(public.sc_is_admin());
create or replace function public.sc_grant_module(p_user uuid,p_module text,p_level integer) returns void language plpgsql security definer set search_path='' as $$ begin
 if not public.sc_is_admin() or p_level is null or p_level not between 0 and 2 or not exists(select 1 from public.sc_module_catalog where code=p_module and delegable) or not exists(select 1 from public.sc_staff where user_id=p_user) then raise exception 'Ungültige Freigabe'; end if;
 if p_level=0 then delete from public.sc_module_grants where user_id=p_user and module=p_module; else insert into public.sc_module_grants values(p_user,p_module,p_level) on conflict(user_id,module) do update set level=excluded.level; end if;
 insert into public.sc_staff_audit(actor,target,settings) values(auth.uid(),p_user,jsonb_build_object('module',p_module,'level',p_level));
end $$;
create or replace function public.sc_record_save(p_id uuid,p_module text,p_title text,p_details text,p_status text,p_due date,p_request uuid,p_assigned uuid,p_reference text,p_amount numeric) returns uuid language plpgsql security definer set search_path='' as $$ declare v uuid; begin
 if public.sc_module_level(p_module)<2 then raise exception 'Kein Bearbeitungsrecht'; end if;
 if p_status not in ('open','working','review','done','cancelled') then raise exception 'Ungültiger Status'; end if;
 if not public.sc_is_admin() then
  p_assigned=auth.uid();
  if p_status in ('review','done','cancelled') then raise exception 'Geschäftsleitung entscheidet'; end if;
  if p_request is not null and not public.sc_case_access(p_request) then raise exception 'Kein Auftragszugriff'; end if;
 end if;
 if p_assigned is not null and not exists(select 1 from public.sc_staff where user_id=p_assigned and active) and p_assigned<>auth.uid() then raise exception 'Ungültige Zuweisung'; end if;
 if p_id is null then
 insert into public.sc_business_records(module,title,details,status,due,request_id,assigned_to,reference,amount,created_by) values(p_module,p_title,coalesce(p_details,''),p_status,p_due,p_request,p_assigned,coalesce(p_reference,''),p_amount,auth.uid()) returning id into v;
 else
 perform 1 from public.sc_business_records where id=p_id and module=p_module and public.sc_record_access(id,2) for update;
 if not found then raise exception 'Kein Zugriff'; end if;
 if exists(select 1 from public.sc_approvals where record_id=p_id and state='pending') then raise exception 'Offene Freigabe zuerst entscheiden'; end if;
 update public.sc_business_records set title=p_title,details=coalesce(p_details,''),status=p_status,due=p_due,request_id=p_request,assigned_to=p_assigned,reference=coalesce(p_reference,''),amount=p_amount,updated_at=now() where id=p_id; v=p_id;
 end if;
 insert into public.sc_record_audit(record_id,actor,action) values(v,auth.uid(),'Datensatz gespeichert');
 return v;
end $$;
create or replace function public.sc_approval_request(p_id uuid,p_reason text) returns uuid language plpgsql security definer set search_path='' as $$ declare v uuid; begin
 if not public.sc_record_access(p_id,2) then raise exception 'Kein Zugriff'; end if;
 perform 1 from public.sc_business_records where id=p_id and status in ('open','working') for update;
 if not found then raise exception 'Vorgang nicht offen'; end if;
 insert into public.sc_approvals(record_id,requested_by,reason) values(p_id,auth.uid(),p_reason) returning id into v;
 update public.sc_business_records set status='review',updated_at=now() where id=p_id;
 insert into public.sc_record_audit(record_id,actor,action) values(p_id,auth.uid(),'Freigabe beantragt'); return v;
end $$;
create or replace function public.sc_approval_decide(p_id uuid,p_approve boolean,p_note text) returns void language plpgsql security definer set search_path='' as $$ declare v uuid; begin
 if not public.sc_is_admin() or p_approve is null or length(trim(coalesce(p_note,''))) not between 3 and 2000 then raise exception 'Geschäftsleitung und Begründung erforderlich'; end if;
 update public.sc_approvals set state=case when p_approve then 'approved' else 'rejected' end,decision_note=p_note,decided_by=auth.uid(),decided_at=now() where id=p_id and state='pending' returning record_id into v;
 if not found then raise exception 'Keine offene Freigabe'; end if;
 update public.sc_business_records set status=case when p_approve then 'done' else 'working' end,updated_at=now() where id=v;
 insert into public.sc_record_audit(record_id,actor,action) values(v,auth.uid(),case when p_approve then 'Freigabe genehmigt' else 'Freigabe abgelehnt' end);
end $$;
revoke all on function public.sc_module_level(text),public.sc_record_access(uuid,integer),public.sc_grant_module(uuid,text,integer),public.sc_record_save(uuid,text,text,text,text,date,uuid,uuid,text,numeric),public.sc_approval_request(uuid,text),public.sc_approval_decide(uuid,boolean,text) from public;
grant execute on function public.sc_module_level(text),public.sc_record_access(uuid,integer),public.sc_grant_module(uuid,text,integer),public.sc_record_save(uuid,text,text,text,text,date,uuid,uuid,text,numeric),public.sc_approval_request(uuid,text),public.sc_approval_decide(uuid,boolean,text) to authenticated;

-- Executive cockpit: verified manual finance inputs, not inferred from commission amounts.
create table if not exists public.sc_finance_snapshot(id bigint generated always as identity primary key,as_of date not null,cash_balance numeric(14,2) not null,reserve_floor numeric(14,2) not null check(reserve_floor>=0),invoiced_net numeric(14,2) not null check(invoiced_net>=0),paid_net numeric(14,2) not null check(paid_net>=0),outstanding_gross numeric(14,2) not null check(outstanding_gross>=0),ad_spend numeric(14,2) not null check(ad_spend>=0),source text not null check(length(trim(source)) between 3 and 500),created_by uuid references auth.users(id),created_at timestamptz not null default now());
alter table public.sc_finance_snapshot enable row level security;
revoke all on public.sc_finance_snapshot from public,anon,authenticated;
grant select on public.sc_finance_snapshot to authenticated;
drop policy if exists sc_snapshot_read on public.sc_finance_snapshot;
create policy sc_snapshot_read on public.sc_finance_snapshot for select to authenticated using(public.sc_is_admin());
create or replace function public.sc_snapshot_add(p_as_of date,p_cash numeric,p_reserve numeric,p_invoiced numeric,p_paid numeric,p_outstanding numeric,p_ads numeric,p_source text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 if p_as_of>(now() at time zone 'Europe/Berlin')::date then raise exception 'Kein zukünftiger Iststand'; end if;
 insert into public.sc_finance_snapshot(as_of,cash_balance,reserve_floor,invoiced_net,paid_net,outstanding_gross,ad_spend,source,created_by) values(p_as_of,p_cash,p_reserve,p_invoiced,p_paid,p_outstanding,p_ads,p_source,auth.uid());
end $$;
create or replace function public.sc_executive_metrics() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare d date:=(now() at time zone 'Europe/Berlin')::date; result jsonb;
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 select jsonb_build_object(
 'requests',(select count(*) from public.sc_requests),
 'new',(select count(*) from public.sc_requests where status='Neu'),
 'qualified',(select count(*) from public.sc_progress where code='qualify' and done),
 'fee_agreed',(select count(*) from public.sc_progress where code='fee' and done),
 'handover',(select count(*) from public.sc_progress where code='handover' and done),
 'contract',(select count(*) from public.sc_progress where code='contract' and done),
 'claim_count',(select count(*) from public.sc_progress where code='claim' and done),
 'claim_net',(select coalesce(sum(r.commission),0) from public.sc_requests r where exists(select 1 from public.sc_progress p where p.request_id=r.id and p.code='claim' and p.done)),
 'commission_recorded',(select coalesce(sum(commission),0) from public.sc_requests),
 'pending_approvals',(select count(*) from public.sc_approvals where state='pending'),
 'overdue_tasks',(select count(*) from public.sc_tasks where not done and due<d),
 'overdue_cases',(select count(*) from public.sc_requests where follow_up<d and status not in ('Abgeschlossen','Abgelehnt')),
 'overdue_calendar',(select count(*) from public.sc_calendar_items where not done and due<d and category<>'Persönlich'),
 'unconfirmed_deadlines',(select count(*) from public.sc_calendar_items where not confirmed and not done and category<>'Persönlich'),
 'overdue_records',(select count(*) from public.sc_business_records where due<d and status not in ('done','cancelled')),
 'overdue_processes',(select count(*) from public.sc_process_runs where due<d and completed_at is null),
 'snapshot',(select to_jsonb(f) - 'created_by' from public.sc_finance_snapshot f order by as_of desc,created_at desc,id desc limit 1)
 ) into result; return result;
end $$;
revoke all on function public.sc_snapshot_add(date,numeric,numeric,numeric,numeric,numeric,numeric,text),public.sc_executive_metrics() from public;
grant execute on function public.sc_snapshot_add(date,numeric,numeric,numeric,numeric,numeric,numeric,text),public.sc_executive_metrics() to authenticated;
-- All register deadlines available for authorized users; no cross-user personal records.
create or replace function public.sc_register_deadlines(p_until date) returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'module',r.module,'title',r.title,'due',r.due,'status',r.status) order by r.due),'[]'::jsonb) from public.sc_business_records r where r.due<=p_until and r.status not in ('done','cancelled') and public.sc_record_access(r.id,1)
$$;
revoke all on function public.sc_register_deadlines(date) from public;
grant execute on function public.sc_register_deadlines(date) to authenticated;
-- Reject status/amount changes to cases with a queued invoice until a separately audited correction is implemented.
create or replace function public.sc_invoice_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if (new.commission is distinct from old.commission or new.customer_id is distinct from old.customer_id or (new.status is distinct from old.status and new.status not in ('Vermittelt','Abgeschlossen'))) and exists(select 1 from public.sc_invoice_queue where request_id=old.id and state<>'cancelled') then raise exception 'Rechnungswarteschlange vorhanden; Korrektur durch Geschäftsleitung außerhalb des Standardprozesses klären'; end if;
 return new;
end $$;
drop trigger if exists sc_invoice_guard on public.sc_requests;
create trigger sc_invoice_guard before update on public.sc_requests for each row execute function public.sc_invoice_guard();

alter table public.sc_requests add column if not exists is_test boolean not null default false;
update public.sc_requests set is_test=true where payload->>'email'='test@example.invalid' and payload->>'name'='TEST - Musterbau GmbH';
create or replace function public.sc_test_request(p_kind text) returns jsonb language plpgsql security definer set search_path='' as $$
declare r public.sc_requests;
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 if p_kind is null or p_kind not in ('project','sos','contact') then raise exception 'Ungültiger Typ'; end if;
 perform pg_catalog.pg_advisory_xact_lock(862314);
 if (select count(*) from public.sc_requests where is_test and created_at>now()-interval '1 hour')>=10 then raise exception 'Testlimit erreicht'; end if;
 insert into public.sc_requests(kind,is_test,payload) values(p_kind,true,jsonb_build_object('name','TEST - Musterbau GmbH','email','test@example.invalid','trade','Trockenbau','zip','56068','title','TEST - Bürogebäude','description','Fiktiver Testvorgang, keine Kontaktaufnahme','budget','25000','privacy','yes')) returning * into r;
 return jsonb_build_object('id',r.id,'token',r.tracking_token);
end $$;
create or replace function public.sc_test_invoice_block() returns trigger language plpgsql set search_path='' as $$
begin
 if exists(select 1 from public.sc_requests where id=new.request_id and is_test) then raise exception 'Testvorgang: keine echte Rechnung oder Nachricht'; end if;
 return new;
end $$;
drop trigger if exists sc_test_invoice_block on public.sc_invoice_queue;
create trigger sc_test_invoice_block before insert or update on public.sc_invoice_queue for each row execute function public.sc_test_invoice_block();
drop trigger if exists sc_test_outbox_block on public.sc_outbox;
create trigger sc_test_outbox_block before insert or update on public.sc_outbox for each row execute function public.sc_test_invoice_block();
create table if not exists public.sc_portal_access(request_id uuid references public.sc_requests(id) on delete cascade,user_id uuid references auth.users(id) on delete cascade,granted_at timestamptz not null default now(),primary key(request_id,user_id));
alter table public.sc_portal_access enable row level security;
revoke all on public.sc_portal_access from public,anon,authenticated;
create or replace function public.sc_portal_grant(p_case uuid,p_user uuid,p_allow boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.sc_is_admin() or p_allow is null then raise exception 'Nur Geschäftsleitung'; end if;
 if p_allow then
 if not exists(select 1 from public.sc_requests where id=p_case and not is_test) or not exists(select 1 from auth.users where id=p_user and email_confirmed_at is not null) then raise exception 'Echter Vorgang und bestätigtes Konto erforderlich'; end if;
 insert into public.sc_portal_access(request_id,user_id) values(p_case,p_user) on conflict do nothing;
 else delete from public.sc_portal_access where request_id=p_case and user_id=p_user; end if;
end $$;
create or replace function public.sc_portal_cases() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'status',r.status,'created_at',r.created_at,'title',r.payload->>'title') order by r.created_at desc),'[]'::jsonb) from public.sc_requests r join public.sc_portal_access a on a.request_id=r.id where a.user_id=auth.uid() and not r.is_test
$$;
create table if not exists public.sc_special_entries(id uuid primary key default gen_random_uuid(),category text not null check(category in ('communication','contract','document','hr','knowledge')),request_id uuid references public.sc_requests(id) on delete restrict,title text not null check(length(trim(title)) between 3 and 200),body text not null check(length(body) between 1 and 12000),metadata jsonb not null default '{}' check(jsonb_typeof(metadata)='object' and octet_length(metadata::text)<=4000),previous_id uuid references public.sc_special_entries(id) on delete restrict,created_by uuid references auth.users(id),created_at timestamptz not null default now());
alter table public.sc_special_entries enable row level security;
revoke all on public.sc_special_entries from public,anon,authenticated;
grant select on public.sc_special_entries to authenticated;
drop policy if exists sc_special_owner on public.sc_special_entries;
create policy sc_special_owner on public.sc_special_entries for select to authenticated using(public.sc_is_admin());
create or replace function public.sc_special_add(p_category text,p_case uuid,p_title text,p_body text,p_metadata jsonb,p_previous uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare v uuid;
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 if p_category in ('communication','contract','document') and p_case is null then raise exception 'Vorgang erforderlich'; end if;
 if p_category in ('hr','knowledge') and p_case is not null then raise exception 'Kein Kundenvorgang zulässig'; end if;
 if p_previous is not null and not exists(select 1 from public.sc_special_entries where id=p_previous and category=p_category and request_id is not distinct from p_case) then raise exception 'Ungültige Vorversion'; end if;
 insert into public.sc_special_entries(category,request_id,title,body,metadata,previous_id,created_by) values(p_category,p_case,p_title,p_body,coalesce(p_metadata,'{}'),p_previous,auth.uid()) returning id into v;
 return v;
end $$;
revoke all on function public.sc_test_request(text),public.sc_portal_grant(uuid,uuid,boolean),public.sc_portal_cases(),public.sc_special_add(text,uuid,text,text,jsonb,uuid) from public,anon;
grant execute on function public.sc_test_request(text),public.sc_portal_grant(uuid,uuid,boolean),public.sc_portal_cases(),public.sc_special_add(text,uuid,text,text,jsonb,uuid) to authenticated;
commit;
-- Only after legal review, production spam protection and testing:
-- update public.sc_launch_control set intake_enabled=true where singleton;
-- This switch does NOT implement rate limiting. Public submission RPC must be protected by a trusted server before enabling intake.
-- Create your own account in Authentication > Users, then run:
-- insert into public.sc_admins(user_id) select id from auth.users where email='YOUR_ADMIN_EMAIL' on conflict do nothing;
-- Public intake RPC requires production rate limiting / CAPTCHA at a trusted server endpoint before launch.
-- Email outbox requires a trusted worker with provider credentials; never put service_role in frontend.
