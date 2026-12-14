-- Staging-only legacy bridge; requires v2 schema and server extension, and a
-- compatible copy of public.sc_requests containing ONLY synthetic test data.
-- Do not apply to production or copy actual customer data into staging.
begin;
create table gewerkora_v2.legacy_links(
 legacy_id uuid primary key,
 job_id uuid not null unique references gewerkora_v2.jobs(id),
 reviewed_at timestamptz,
 reviewed_by uuid references auth.users(id),
 created_at timestamptz not null default now()
);
alter table gewerkora_v2.legacy_links enable row level security;
revoke all on gewerkora_v2.legacy_links from public,anon,authenticated;
grant select,insert,update on gewerkora_v2.legacy_links to service_role;
-- Protect against publishing placeholders, including through other server routes.
create function gewerkora_v2.guard_legacy_publication() returns trigger
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
 if new.status='open' and old.status='pending' and exists(
  select 1 from legacy_links l where l.job_id=new.id and l.reviewed_at is null
 ) then raise exception 'Legacy request must be reviewed before publication'; end if;
 return new;
end $$;
create trigger gw_v2_legacy_publication_guard before update of status on gewerkora_v2.jobs
for each row execute function gewerkora_v2.guard_legacy_publication();
-- Automatically map eligible legacy TEST cases. No free-text description,
-- old exact ZIP, telephone, or customer name is copied into public job fields.
create function public.gw_v2_sync_legacy() returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare r record; jid uuid; n integer:=0; e text; p text; nm text; sec text;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 if to_regclass('public.sc_requests') is null then raise exception 'Legacy table missing';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw_v2_legacy_sync',0));
 for r in select s.id,s.kind,s.payload from public.sc_requests s
 where s.is_test is true and s.kind in ('project','sos')
   and s.status in ('Neu','In Recherche') and s.commission=0 and not s.legal_hold
   and s.payload->>'privacy'='yes'
   and not exists(select 1 from legacy_links l where l.legacy_id=s.id)
   and not exists(select 1 from audit_log a where a.action='legacy:'||s.id::text)
 order by s.created_at,s.id limit 100
 loop
   perform pg_advisory_xact_lock(hashtextextended('legacy:'||r.id::text,0));
   if exists(select 1 from legacy_links l where l.legacy_id=r.id) or exists(select 1 from audit_log a where a.action='legacy:'||r.id::text) then continue;end if;
   e:=nullif(btrim(r.payload->>'email'),'');
   if e is not null and (length(e)>254 or e !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$') then e:=null;end if;
   p:=nullif(btrim(r.payload->>'phone'),'');
   if p is not null and length(p) not between 5 and 40 then p:=null;end if;
   nm:=nullif(left(btrim(r.payload->>'name'),150),'');
   if nm is null or (e is null and p is null) then continue;end if;
   sec:=case lower(coalesce(r.payload->>'trade',''))
      when 'gebäudereinigung' then 'cleaning' when 'garten & landschaft' then 'garden'
      when 'rohbau' then 'construction' when 'trockenbau' then 'construction'
      when 'malerarbeiten' then 'construction' when 'fliesen & boden' then 'construction'
      when 'elektro' then 'construction' when 'sanitär & heizung' then 'construction'
      when 'logistik & transport' then 'transport' when 'it & digital' then 'it'
      else 'other' end;
   insert into jobs(kind,title,sector,region,public_description,budget_cents,fee_bps)
   values(case when r.kind='sos' then 'sos' else 'request' end,
    'Altanfrage – Prüfung erforderlich',sec,'Deutschland','Interner Testdatensatz – vor Veröffentlichung prüfen.',null,
    case when r.kind='sos' then 1000 else 500 end) returning id into jid;
   insert into request_contacts(job_id,contact_name,contact_email,contact_phone) values(jid,nm,e,p);
   insert into legacy_links(legacy_id,job_id) values(r.id,jid);
   insert into audit_log(action,entity_id) values('legacy:'||r.id::text,jid);
   n:=n+1;
 end loop;
 return jsonb_build_object('imported',n);
end $$;
-- Owner review replaces all placeholders before approval; budget can remain unknown.
create function public.gw_v2_review_legacy(p_actor uuid,p_job uuid,p_title text,p_sector text,p_region text,p_description text,p_budget bigint) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 perform require_owner(p_actor);
 update jobs set title=p_title,sector=p_sector,region=p_region,public_description=p_description,budget_cents=p_budget
 where id=p_job and status='pending' and exists(select 1 from legacy_links where job_id=p_job);
 if not found then raise exception 'Legacy request not pending';end if;
 update legacy_links set reviewed_at=now(),reviewed_by=p_actor where job_id=p_job;
 insert into audit_log(actor,action,entity_id) values(p_actor,'legacy.reviewed',p_job);
 return '{"ok":true}';
end $$;
revoke all on function public.gw_v2_sync_legacy() from public,anon,authenticated;
revoke all on function public.gw_v2_review_legacy(uuid,uuid,text,text,text,text,bigint) from public,anon,authenticated;
revoke all on function gewerkora_v2.guard_legacy_publication() from public,anon,authenticated;
grant execute on function public.gw_v2_sync_legacy() to service_role;
grant execute on function public.gw_v2_review_legacy(uuid,uuid,text,text,text,text,bigint) to service_role;
grant execute on function gewerkora_v2.guard_legacy_publication() to service_role;
-- Required only in the isolated database, NOT a new grant on production:
grant select on public.sc_requests to service_role;
commit;
