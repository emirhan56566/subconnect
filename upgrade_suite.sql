-- Business Suite extension: install after database.sql. No public intake activation.
begin;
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
