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
create or replace function public.sc_set_closed_at() returns trigger language plpgsql set search_path='' as $
begin
 if new.status in ('Abgeschlossen','Abgelehnt') then
   if old.status not in ('Abgeschlossen','Abgelehnt') or new.closed_at is null then new.closed_at=now(); end if;
 else new.closed_at=null; end if;
 return new;
end $;
drop trigger if exists sc_closed_at on public.sc_requests;
create trigger sc_closed_at before update of status on public.sc_requests for each row execute function public.sc_set_closed_at();
-- No automatic deletion until storage, backups, tax retention and legal holds are coordinated.
-- Review candidates privately using SQL Editor, excluding commissioned and potentially contract-related requests:
-- select id,closed_at from public.sc_requests where status='Abgelehnt' and commission=0 and not legal_hold and closed_at < now()-interval '6 months' and (retain_until is null or retain_until < now());
commit;
-- Only after legal review, production spam protection and testing:
-- update public.sc_launch_control set intake_enabled=true where singleton;
-- This switch does NOT implement rate limiting. Public submission RPC must be protected by a trusted server before enabling intake.
-- Create your own account in Authentication > Users, then run:
-- insert into public.sc_admins(user_id) select id from auth.users where email='YOUR_ADMIN_EMAIL' on conflict do nothing;
-- Public intake RPC requires production rate limiting / CAPTCHA at a trusted server endpoint before launch.
-- Email outbox requires a trusted worker with provider credentials; never put service_role in frontend.
