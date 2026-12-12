-- Staging extension; apply AFTER marketplace-v2-schema-draft.sql in an isolated database.
-- Never run in production until backup and release gates are satisfied.
begin;
create table gewerkora_v2.settings(
 singleton boolean primary key default true check(singleton),
 staging_enabled boolean not null default false,
 terms_version text not null default 'STAGING-v1'
);
insert into gewerkora_v2.settings default values;
create table gewerkora_v2.notifications(
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references gewerkora_v2.companies(id),
 job_id uuid not null references gewerkora_v2.jobs(id),
 kind text not null check(kind in ('match','message')),
 event_key text not null,
 created_at timestamptz not null default now(), read_at timestamptz,
 unique(company_id,event_key)
);
create table gewerkora_v2.messages(
 id uuid primary key default gen_random_uuid(),
 job_id uuid not null references gewerkora_v2.jobs(id),
 sender uuid not null references auth.users(id),
 recipient_company uuid references gewerkora_v2.companies(id),
 body text not null check(length(btrim(body)) between 1 and 2000),
 created_at timestamptz not null default now()
);
create table gewerkora_v2.owner_notifications(
 id uuid primary key default gen_random_uuid(),
 job_id uuid not null references gewerkora_v2.jobs(id),
 kind text not null check(kind in ('message','match')),
 event_key text unique not null,
 created_at timestamptz not null default now(), read_at timestamptz
);
alter table gewerkora_v2.owner_notifications enable row level security;
revoke all on gewerkora_v2.owner_notifications from public,anon,authenticated;
grant select,insert on gewerkora_v2.owner_notifications to service_role;
grant update(read_at) on gewerkora_v2.owner_notifications to service_role;
create table gewerkora_v2.import_runs(
 id uuid primary key default gen_random_uuid(),
 source_id uuid not null references gewerkora_v2.sources(id),
 imported integer not null check(imported>=0),
 skipped integer not null check(skipped>=0),
 created_at timestamptz not null default now()
);
alter table gewerkora_v2.notifications enable row level security;
alter table gewerkora_v2.messages enable row level security;
alter table gewerkora_v2.settings enable row level security;
alter table gewerkora_v2.import_runs enable row level security;
revoke all on gewerkora_v2.notifications,gewerkora_v2.messages,gewerkora_v2.settings,gewerkora_v2.import_runs from public,anon,authenticated;
grant select on gewerkora_v2.settings,gewerkora_v2.notifications,gewerkora_v2.messages,gewerkora_v2.import_runs to service_role;
grant insert on gewerkora_v2.notifications,gewerkora_v2.messages,gewerkora_v2.import_runs to service_role;
grant update(read_at) on gewerkora_v2.notifications to service_role;
create index on gewerkora_v2.notifications(company_id,created_at desc);
create index on gewerkora_v2.messages(job_id,created_at);
-- Match exact sector or general category; region equal or explicitly remote/international.
-- No emails or push costs; inbox-only, deduplicated.
create function gewerkora_v2.match_jobs(p_job uuid default null) returns integer
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare n integer;
begin
 insert into notifications(company_id,job_id,kind,event_key)
 select c.id,j.id,'match','match:'||j.id
 from jobs j join companies c on c.review_status='approved'
 where j.status='open' and j.kind in ('direct','request','sos')
 and (j.deadline is null or j.deadline>now())
 and (p_job is null or j.id=p_job)
 and c.id is distinct from j.company_id
 and lower(c.sector)=lower(j.sector)
 and (lower(c.region)=lower(j.region) or lower(j.region) in ('remote','international'))
 on conflict(company_id,event_key) do nothing;
 get diagnostics n=row_count; return n;
end $$;
-- Public API entry point callable exclusively by the trusted Edge Function.
-- p_actor is derived from /auth/v1/user, not accepted from browser input.
-- No direct table exposure, no client payment-confirmation endpoint.
create function public.gw_v2_dispatch(p_actor uuid,p_action text,p_data jsonb)
returns jsonb language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare own boolean; c companies%rowtype; j jobs%rowtype; a awards%rowtype; oid uuid; jid uuid; result jsonb; msgid uuid; target uuid; ver text; b text; is_party boolean;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled'; end if;
 if p_actor is null then raise exception 'Authentication required'; end if;
 select exists(select 1 from owner_identity where user_id=p_actor) into own;
 select * into c from companies where user_id=p_actor;
 if p_action='me' then return jsonb_build_object('owner',own,'company',case when c.id is null then null else to_jsonb(c)-'user_id'-'reviewed_by' end,'terms_version',(select terms_version from settings where singleton)); end if;
 if p_action='register' then
   if own or c.id is not null then raise exception 'Profile already exists'; end if;
   oid:=register_company(p_actor,p_data->>'name',p_data->>'sector',p_data->>'region',p_data->>'email');
   return jsonb_build_object('id',oid);
 end if;
 if not own and c.review_status is distinct from 'approved' then raise exception 'Approved company required'; end if;
 if p_action='market' then select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from (select * from public_jobs() limit 200) x; return result; end if;
 if p_action='submit' then
   jid:=submit_direct(p_actor,p_data->>'title',p_data->>'sector',p_data->>'region',p_data->>'description',(p_data->>'budget_cents')::bigint);
   return jsonb_build_object('id',jid);
 end if;
 if p_action='owner_intake' then
   perform require_owner(p_actor);
   if p_data->>'legacy_reference' is null or length(btrim(p_data->>'legacy_reference')) not between 1 and 150 then raise exception 'Legacy reference required'; end if;
   perform pg_advisory_xact_lock(hashtextextended('legacy:'||(p_data->>'legacy_reference'),0));
   if exists(select 1 from audit_log where action='legacy:'||(p_data->>'legacy_reference')) then raise exception 'Already transferred'; end if;
   jid:=submit_guest(p_data->>'kind',p_data->>'title',p_data->>'sector',p_data->>'region',p_data->>'description',(p_data->>'budget_cents')::bigint,p_data->>'name',p_data->>'email');
   insert into audit_log(actor,action,entity_id) values(p_actor,'legacy:'||(p_data->>'legacy_reference'),jid);
   return jsonb_build_object('id',jid);
 end if;
 if p_action='owner_companies' then perform require_owner(p_actor); select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from (select id,name,sector,region,review_status,created_at from companies order by created_at desc limit 200)x; return result; end if;
 if p_action='owner_jobs' then perform require_owner(p_actor); select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from (select jobrow.id,jobrow.kind,jobrow.title,jobrow.sector,jobrow.region,jobrow.public_description,jobrow.budget_cents,jobrow.fee_bps,jobrow.status,jobrow.deadline,l.legacy_id,(l.legacy_id is not null and l.reviewed_at is null) as legacy_review_required from jobs jobrow left join legacy_links l on l.job_id=jobrow.id order by jobrow.created_at desc limit 200)x; return result; end if;
 if p_action='approve_company' then perform approve_company(p_actor,(p_data->>'id')::uuid); perform match_jobs(); return '{"ok":true}'; end if;
 if p_action='publish' then jid:=(p_data->>'id')::uuid; perform publish_job(p_actor,jid,(p_data->>'fee_bps')::int); perform match_jobs(jid); return '{"ok":true}'; end if;
 if p_action='reject' then
   perform require_owner(p_actor); jid:=(p_data->>'id')::uuid;
   update jobs set status='rejected' where id=jid and status='pending';
   if not found then raise exception 'Not pending'; end if;
   insert into audit_log(actor,action,entity_id) values(p_actor,'job.rejected',jid); return '{"ok":true}';
 end if;
 if p_action='offer' then
   select terms_version into ver from settings where singleton;
   if p_data->>'terms_version' is distinct from ver then raise exception 'Terms changed'; end if;
   oid:=submit_offer(p_actor,(p_data->>'id')::uuid,(p_data->>'amount_cents')::bigint,p_data->>'description',ver,(p_data->>'accept')::boolean);
   return jsonb_build_object('id',oid);
 end if;
 if p_action='my_jobs' then
   select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from
   (select jobrow.id,jobrow.kind,jobrow.title,jobrow.sector,jobrow.region,jobrow.public_description,jobrow.budget_cents,jobrow.fee_bps,jobrow.status,jobrow.deadline from jobs jobrow where jobrow.company_id=c.id or exists(select 1 from offers o where o.job_id=jobrow.id and o.company_id=c.id) order by jobrow.created_at desc limit 200)x;
   return result;
 end if;
 if p_action='notifications' and own then
   select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from (select n.id,n.job_id,n.kind,n.created_at,n.read_at,jobrow.title from owner_notifications n join jobs jobrow on jobrow.id=n.job_id order by n.created_at desc limit 100)x; return result;
 end if;
 if p_action='read_notification' and own then
   update owner_notifications set read_at=now() where id=(p_data->>'id')::uuid; if not found then raise exception 'Not found';end if;return '{"ok":true}';
 end if;
 if p_action='notifications' then select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from (select n.id,n.job_id,n.kind,n.created_at,n.read_at,jobrow.title from notifications n join jobs jobrow on jobrow.id=n.job_id where n.company_id=c.id order by n.created_at desc limit 100)x; return result; end if;
 if p_action='read_notification' then update notifications set read_at=now() where id=(p_data->>'id')::uuid and company_id=c.id; if not found then raise exception 'Not found';end if;return '{"ok":true}'; end if;
 jid:=(p_data->>'id')::uuid;
 select * into j from jobs where id=jid;
 if not found then raise exception 'Not available'; end if;
 select * into a from awards where job_id=jid;
 is_party:=own or (c.id is not null and (coalesce(j.company_id=c.id,false) or exists(select 1 from offers o where o.job_id=jid and o.company_id=c.id)));
 if p_action='detail' then
   if not is_party and not exists(select 1 from public_jobs() x where x.id=jid) then raise exception 'Not available'; end if;
   return jsonb_build_object('job',jsonb_build_object('id',j.id,'kind',j.kind,'title',j.title,'sector',j.sector,'region',j.region,'description',j.public_description,'budget_cents',j.budget_cents,'fee_bps',j.fee_bps,'status',j.status,'source_url',case when j.kind='information' then j.source_url else null end),
   'is_buyer',coalesce(j.company_id=c.id,false),'is_guest_request',j.company_id is null and j.kind in ('request','sos'),
   'is_selected_supplier',exists(select 1 from offers o where o.id=a.offer_id and o.company_id=c.id),
   'offers',(select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'amount_cents',o.amount_cents,'description',o.description,'fee_cents',o.fee_cents,'own',o.company_id=c.id,'selected',o.id=a.offer_id)),'[]') from offers o where o.job_id=jid and (own or j.company_id=c.id or o.company_id=c.id)),
   'buyer_confirmed',a.buyer_confirmed_at is not null,'supplier_confirmed',a.supplier_confirmed_at is not null,
   'buyer_name',case when j.status in ('approved','contracted','paid','released') and (own or (c.id is not null and (j.company_id=c.id or exists(select 1 from offers o where o.id=a.offer_id and o.company_id=c.id)))) then coalesce((select name from companies where id=j.company_id),(select contact_name from request_contacts where job_id=jid)) end,
   'supplier_name',case when j.status in ('approved','contracted','paid','released') and (own or (c.id is not null and (j.company_id=c.id or exists(select 1 from offers o where o.id=a.offer_id and o.company_id=c.id)))) then (select z.name from companies z join offers o on o.company_id=z.id where o.id=a.offer_id) end,
   'contact',case when j.status='released' and exists(select 1 from commissions f where f.job_id=jid and f.status='paid') then case when c.id is not null and j.company_id=c.id then (select cc.email from company_contacts cc join offers o on o.company_id=cc.company_id where o.id=a.offer_id) when c.id is not null and exists(select 1 from offers o where o.id=a.offer_id and o.company_id=c.id) then coalesce((select email from company_contacts where company_id=j.company_id),(select coalesce(contact_email,contact_phone) from request_contacts where job_id=jid)) end end,
   'commission',(select jsonb_build_object('id',f.id,'amount_cents',f.amount_cents,'status',f.status) from commissions f where f.job_id=jid and (own or f.debtor_company_id=c.id)));
 end if;
 if p_action='select' then perform select_offer(p_actor,jid,(p_data->>'offer_id')::uuid,p_data->>'evidence');return '{"ok":true}';end if;
 if p_action='approve_award' then perform approve_award(p_actor,jid);return '{"ok":true}';end if;
 if p_action='confirm' then perform confirm_contract(p_actor,jid,p_data->>'side',p_data->>'evidence');return '{"ok":true}';end if;
 if p_action='release' then perform release_contacts(p_actor,jid);return '{"ok":true}';end if;
 -- Moderated message model: company <-> owner only; never direct company-to-company before release.
 if not is_party then raise exception 'Not available'; end if;
 if p_action='messages' then
   select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from
   (select m.id,m.body,m.created_at,(m.sender=p_actor) as own,m.recipient_company from messages m where m.job_id=jid and (own or m.sender=p_actor or m.recipient_company=c.id) order by m.created_at desc limit 100)x;
   return result;
 end if;
 if p_action='send_message' then
   b:=btrim(p_data->>'body');
   if b is null or length(b) not between 1 and 2000 then raise exception 'Invalid message'; end if;
   if own then
     target:=(p_data->>'company_id')::uuid;
     if not exists(select 1 from companies z where z.id=target and z.review_status='approved' and (z.id=j.company_id or exists(select 1 from offers o where o.job_id=jid and o.company_id=z.id))) then raise exception 'Invalid recipient';end if;
   else target:=null; end if;
   insert into messages(job_id,sender,recipient_company,body) values(jid,p_actor,target,b) returning id into msgid;
   if target is not null then insert into notifications(company_id,job_id,kind,event_key) values(target,jid,'message','message:'||msgid); else insert into owner_notifications(job_id,kind,event_key) values(jid,'message','message:'||msgid); end if;
   insert into audit_log(actor,action,entity_id) values(p_actor,'message.sent',msgid);
   return jsonb_build_object('id',msgid);
 end if;
 if p_action='owner_participants' then
   perform require_owner(p_actor);
   select coalesce(jsonb_agg(jsonb_build_object('id',z.id,'name',z.name)),'[]') into result from companies z where z.review_status='approved' and (z.id=j.company_id or exists(select 1 from offers o where o.job_id=jid and o.company_id=z.id)); return result;
 end if;
 raise exception 'Unknown action';
end $$;
revoke all on function public.gw_v2_dispatch(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.gw_v2_dispatch(uuid,text,jsonb) to service_role;
revoke all on function gewerkora_v2.match_jobs(uuid) from public,anon,authenticated;
grant execute on function gewerkora_v2.match_jobs(uuid) to service_role;
-- Limited public staging projection, without private contacts or offers.
create function public.gw_v2_public_jobs() returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare result jsonb;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from (select * from public_jobs() limit 200)x;return result;
end $$;
revoke all on function public.gw_v2_public_jobs() from public,anon,authenticated;
grant execute on function public.gw_v2_public_jobs() to service_role;
-- Import one bounded batch, one transaction. Explicit source authorization, no automatic publication.
create function public.gw_v2_import_ted(p_items jsonb) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare sid uuid; item jsonb; n integer:=0; s integer:=0; jid uuid;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 select id into sid from sources where name='TED' and source_type='information' and enabled and allow_display and not allow_commission;
 if sid is null then raise exception 'TED disabled'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)>100 then raise exception 'Invalid batch';end if;
 for item in select value from jsonb_array_elements(p_items) loop
   if item->>'external_id' is null or item->>'external_id' !~ '^[0-9]{1,9}-[0-9]{4}$' or item->>'deadline' is null or (item->>'deadline')::timestamptz<=now() then s:=s+1;continue;end if;
   jid:=null;
   insert into jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline)
   values('information',sid,item->>'external_id','https://ted.europa.eu/en/notice/-/detail/'||(item->>'external_id'),left(item->>'title',120),left(item->>'sector',100),left(item->>'region',150),'TED: Original notice / verify submission deadline and conditions at source.',0,(item->>'deadline')::timestamptz)
   on conflict(source_id,external_id) do nothing returning id into jid;
   if jid is null then s:=s+1;else n:=n+1;insert into audit_log(action,entity_id) values('ted.imported',jid);end if;
 end loop;
 insert into import_runs(source_id,imported,skipped) values(sid,n,s);
 return jsonb_build_object('imported',n,'skipped',s);
end $$;
revoke all on function public.gw_v2_import_ted(jsonb) from public,anon,authenticated;
grant execute on function public.gw_v2_import_ted(jsonb) to service_role;
insert into gewerkora_v2.sources(name,source_type,enabled,allow_display) values('TED','information',false,false);
commit;
