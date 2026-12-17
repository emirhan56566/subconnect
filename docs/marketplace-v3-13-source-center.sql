-- Gewerkora 3.13: source policy gate (isolated staging only).
-- No partner credentials, paid services or production release.
create table gewerkora_v2.source_policies (
 source_id uuid primary key references gewerkora_v2.sources(id),
 policy_version integer not null default 1 check(policy_version>0),
 state text not null default 'draft' check(state in ('draft','active','paused')),
 mode text not null default 'blocked' check(mode in ('metadata','restricted','blocked')),
 publisher text not null, license_name text not null, terms_url text not null,
 attribution text not null, data_url text not null default '',
 requirements text not null, original_url_pattern text not null default '^$',
 requires_provenance boolean not null default false,
 requires_recipient_terms boolean not null default false,
 requires_unmodified boolean not null default false,
 embargo_local_hour smallint check(embargo_local_hour between 0 and 23),
 embargo_timezone text,
 allow_email boolean not null default false,
 monthly_cost_limit_cents integer not null default 0 check(monthly_cost_limit_cents=0),
 checked_at timestamptz, review_due_at timestamptz,
 review_note text not null default '',
 constraint active_metadata_policy check(state<>'active' or (
 mode='metadata' and not requires_recipient_terms and not requires_unmodified
 and embargo_local_hour is null and checked_at is not null and review_due_at is not null
 and original_url_pattern<>'^$' and length(attribution)>0))
);
alter table gewerkora_v2.source_policies enable row level security;
revoke all on gewerkora_v2.source_policies from public,anon,authenticated,service_role;
grant select on gewerkora_v2.source_policies to service_role;
alter table gewerkora_v2.jobs add column source_file_name text;
alter table gewerkora_v2.jobs add column source_file_date date;
create table gewerkora_v2.source_job_holds (
 job_id uuid primary key references gewerkora_v2.jobs(id),
 held_at timestamptz not null default now(), reason text not null,
 actor uuid not null
);
alter table gewerkora_v2.source_job_holds enable row level security;
revoke all on gewerkora_v2.source_job_holds from public,anon,authenticated,service_role;
grant select on gewerkora_v2.source_job_holds to service_role;
create table gewerkora_v2.source_policy_events (
 id bigint generated always as identity primary key,
 source_id uuid not null references gewerkora_v2.sources(id),
 operation text not null, actor uuid, note text not null,
 policy_version int not null, created_at timestamptz not null default now()
);
alter table gewerkora_v2.source_policy_events enable row level security;
revoke all on gewerkora_v2.source_policy_events from public,anon,authenticated,service_role;

insert into gewerkora_v2.source_policies(source_id,state,mode,publisher,license_name,terms_url,attribution,data_url,requirements,original_url_pattern,requires_provenance,requires_recipient_terms,requires_unmodified,embargo_local_hour,embargo_timezone,checked_at,review_due_at,review_note)
select s.id,v.state,v.mode,v.publisher,v.license_name,v.terms_url,v.attribution,v.data_url,v.requirements,v.pattern,v.provenance,v.recipient_terms,v.unmodified,v.hour,v.zone,
 case when v.state='active' then now() end,case when v.state='active' then now()+interval '90 days' end,
 'Staging-Regelprofil; Quellenprüfung 17.12.2026. Keine Produktivfreigabe.'
from gewerkora_v2.sources s join (values
 ('TED','active','metadata','Europäische Union','TED – rechtlicher Hinweis','https://ted.europa.eu/de/legal-notice','© Europäische Union – TED, Auszug/normalisierte Metadaten. Maßgeblich ist die Originalbekanntmachung.','https://api.ted.europa.eu/v3/notices/search','Kommerzielle Nachnutzung der amtlichen Bekanntmachungen grundsätzlich erlaubt; Ausnahmen, Rechte Dritter und personenbezogene Daten beachten. Keine Logos oder Anlagen.','^https://ted[.]europa[.]eu/en/notice/-/detail/[0-9]+-[0-9]{4}$',false,false,false,null::smallint,null::text),
 ('BKMS','active','metadata','Datenservice Öffentlicher Einkauf','CC0 1.0','https://oeffentlichevergabe.de/ui/de/publicationPolicy','Datenservice Öffentlicher Einkauf – Bekanntmachungsservice (CC0 1.0), Auszug. Maßgeblich ist die Originalbekanntmachung.','https://oeffentlichevergabe.de/api/notice-exports','Nur offizieller Open-Data-Export (eForms); keine privaten Vergabeunterlagen.','^https://oeffentlichevergabe[.]de/ui/de/search/details[?]noticeId=[0-9a-fA-F-]{36}&noticeVersion=[0-9]{2}$',false,false,false,null,null),
 ('TenderNed','active','metadata','PIANOo / TenderNed','CC0 1.0','https://data.overheid.nl/dataset/aankondigingen-van-overheidsopdrachten---tenderned','TenderNed / PIANOo – CC0 1.0. Auszug, Originalbekanntmachung maßgeblich.','https://www.tenderned.nl/papi/tenderned-rs-tns/v2/publicaties','Nur öffentlich dokumentierter TNS-Feed; Schemaänderungen möglich.','^https://www[.]tenderned[.]nl/aankondigingen/overzicht/[0-9]{1,12}$',false,false,false,null,null),
 ('UK FTS','active','metadata','UK Find a Tender','Open Government Licence v3.0','https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/','Contains public sector information licensed under the Open Government Licence v3.0. Source: Find a Tender; extract/normalised metadata.','https://www.find-tender.service.gov.uk/api/1.0/ocdsReleasePackages','Quellenangabe und Lizenzlink; keine personenbezogenen Daten, Logos oder Drittinhalte; keine amtliche Gewähr.','^https://www[.]find-tender[.]service[.]gov[.]uk/Notice/[0-9]+-[0-9]{4}$',false,false,false,null,null),
 ('BOAMP','active','metadata','DILA – BOAMP','Licence Ouverte 2.0','https://www.boamp.fr/pages/donnees-ouvertes-et-api/','Source : DILA – BOAMP, Licence Ouverte 2.0. Extrait; consulter l''avis original.','https://boamp-datadila.opendatasoft.com/explore/dataset/boamp/api/','DILA, Download-URL, Originaldateiname sowie Dateidatum erforderlich; DILA-Korrekturhinweise berücksichtigen. Bis vollständige Herkunftsdaten vorliegen, keine Anzeige.','^https://www[.]boamp[.]fr/pages/avis/[?]q=idweb:[0-9]{2}-[0-9]+$',true,false,false,null,null),
 ('AT Kerndaten','draft','blocked','Österreichische Kerndatenquellen','Je Teilquelle – z.B. CC BY 4.0','https://www.data.gv.at/info/ausschreibungen-laut-bvergg2018','', '','Je Feed gesonderte Rechte, Herausgeber, Lizenzlink, Änderungen, Frist und zugelassener Abruf. Kein globaler Freigabeschalter.','^$',false,false,false,null,null),
 ('simap.ch','draft','restricted','Verein simap.ch','API-AGB simap.ch','https://www.simap.ch/de/about/legal','Dies ist keine amtliche Veröffentlichung. Massgebend sind die auf der Plattform www.simap.ch veröffentlichten Daten.','https://www.simap.ch/api/publications/v2/project/project-search','Nur unveränderte Originalinhalte mit separaten Zusätzen; ab 08:00 Uhr Ortszeit; Nutzungsbedingungen bindend an befugte Empfänger weitergeben und durchsetzen; Korrekturen und Qualitätsmeldungen publizieren; Gebührenänderungen prüfen. Öffentlicher anonymer Katalog derzeit unzulässig.','^$',false,true,true,8,'Europe/Zurich'),
 ('CanadaBuys','draft','blocked','Public Services and Procurement Canada','Open Government Licence – Canada (zu bestätigen)','https://open.canada.ca/data/en/dataset/6abd20d4-7a1c-4b38-baa2-9525d0bb2fd2','','https://canadabuys.canada.ca/opendata/pub/openTenderNotice-ouvertAvisAppelOffres.csv','Lizenznachweis, Referenz, Original-URL, Frist/Zeitzone und Status-Updates vor Freigabe prüfen.','^$',false,false,false,null,null)
) as v(name,state,mode,publisher,license_name,terms_url,attribution,data_url,requirements,pattern,provenance,recipient_terms,unmodified,hour,zone) on s.name=v.name;

-- DTVP deliberately not enabled or imported; keep a visible blocked partner record.
insert into gewerkora_v2.sources(name,source_type,enabled,allow_display,allow_offer_forwarding,allow_commission)
select 'DTVP','information',false,false,false,false where not exists(select 1 from gewerkora_v2.sources where name='DTVP');
insert into gewerkora_v2.source_policies(source_id,publisher,license_name,terms_url,attribution,requirements)
select id,'DTVP GmbH','Separate Vereinbarung erforderlich','https://dtvp.de/agb-unternehmen/','','Systematische Abrufe zur Anreicherung eigener kommerzieller Angebote sind laut AGB nicht gestattet.' from gewerkora_v2.sources where name='DTVP';

-- Automatically record source-driven or cron-driven changes. Only metadata (not raw notices).
create table gewerkora_v2.source_lifecycle_events (
 id bigint generated always as identity primary key,
 source_id uuid not null references gewerkora_v2.sources(id),
 job_id uuid not null, external_id text,
 old_status text,new_status text,old_deadline timestamptz,new_deadline timestamptz,
 old_version integer,new_version integer,changed_at timestamptz not null default now()
);
alter table gewerkora_v2.source_lifecycle_events enable row level security;
revoke all on gewerkora_v2.source_lifecycle_events from public,anon,authenticated,service_role;
create index source_lifecycle_recent on gewerkora_v2.source_lifecycle_events(changed_at desc);
create function gewerkora_v2.record_lifecycle_change() returns trigger
language plpgsql security definer set search_path=pg_catalog as $$
begin
 if new.kind='information' and new.source_id is not null and
 (old.status,old.deadline,old.notice_version,old.source_url) is distinct from
 (new.status,new.deadline,new.notice_version,new.source_url) then
 insert into gewerkora_v2.source_lifecycle_events(source_id,job_id,external_id,old_status,new_status,old_deadline,new_deadline,old_version,new_version)
 values(new.source_id,new.id,new.external_id,old.status,new.status,old.deadline,new.deadline,old.notice_version,new.notice_version);
 end if;
 return new;
end $$;
revoke all on function gewerkora_v2.record_lifecycle_change() from public,anon,authenticated,service_role;
create trigger gw_source_lifecycle_audit after update of status,deadline,notice_version,source_url on gewerkora_v2.jobs
for each row execute function gewerkora_v2.record_lifecycle_change();

-- One private, row-level release decision shared by all downstream channels.
create view gewerkora_v2.publication_decisions with (security_invoker=true) as
select j.id as job_id,j.source_id,s.name as source,
 p.publisher,p.license_name,p.terms_url,p.attribution,p.data_url,p.allow_email,
 j.source_file_name,j.source_file_date,
 case
  when p.source_id is null then 'no_policy'
  when not coalesce(s.enabled and s.allow_display and not s.allow_commission and not s.allow_offer_forwarding,false) then 'source_disabled'
  when p.state<>'active' then 'policy_'||p.state
  when p.mode<>'metadata' or p.requires_recipient_terms or p.requires_unmodified or p.embargo_local_hour is not null then 'restricted_channel'
  when p.review_due_at is null or p.review_due_at<=now() then 'review_due'
  when j.status<>'open' or j.deadline is null or j.deadline<=now() then 'not_open'
  when h.job_id is not null then 'withdrawn_or_hold'
  when j.notice_uuid is not null and j.notice_version is not null and exists (
    select 1 from gewerkora_v2.jobs newer where newer.kind='information'
    and newer.notice_uuid=j.notice_uuid and newer.notice_version>j.notice_version
  ) then 'superseded'
  when j.fee_bps<>0 then 'commission_forbidden'
  when j.source_url is null or j.source_url !~ p.original_url_pattern then 'invalid_original_link'
  when nullif(btrim(j.title),'') is null then 'missing_title'
  when concat_ws(' ',j.title,j.public_description) ~* '[A-Z0-9._%+-]+@[A-Z0-9.-]+[.][A-Z]{2,}' then 'possible_personal_data'
  when p.requires_provenance and (nullif(btrim(j.source_file_name),'') is null or j.source_file_date is null or j.source_file_date>current_date) then 'missing_provenance'
  else 'allowed'
 end as decision
from gewerkora_v2.jobs j left join gewerkora_v2.sources s on s.id=j.source_id
left join gewerkora_v2.source_policies p on p.source_id=j.source_id
left join gewerkora_v2.source_job_holds h on h.job_id=j.id
where j.kind='information';
revoke all on gewerkora_v2.publication_decisions from public,anon,authenticated,service_role;
grant select on gewerkora_v2.publication_decisions to service_role;

-- Fixed, reviewed terms pages only: candidate change detection, not a legal interpretation.
alter table gewerkora_v2.source_policies add column watch_digest text;
alter table gewerkora_v2.source_policies add column watch_checked_at timestamptz;
alter table gewerkora_v2.source_policies add column watch_state text not null default 'not_checked';

create function gewerkora_erp.source_center(p_action text,p_data jsonb)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare sid uuid; pol gewerkora_v2.source_policies%rowtype; note text; nm text; jobid uuid; ev text;
begin
 perform gewerkora_admin_security.require_lease();
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 if p_action='read' then
 return jsonb_build_object('test_only',true,'sources',(
  select coalesce(jsonb_agg(to_jsonb(x) order by x.name),'[]') from (
   select s.id,s.name,s.enabled,s.allow_display,p.policy_version,coalesce(p.state,'draft') state,coalesce(p.mode,'blocked') mode,
    p.publisher,p.license_name,p.terms_url,p.attribution,p.data_url,p.requirements,p.checked_at,p.review_due_at,p.review_note,
    p.watch_checked_at,p.watch_state,p.requires_provenance,p.requires_recipient_terms,p.requires_unmodified,p.embargo_local_hour,p.embargo_timezone,p.allow_email,p.monthly_cost_limit_cents,
    coalesce(c.open_count,0) open_count,coalesce(c.allowed,0) allowed,
    coalesce(c.open_count,0)-coalesce(c.allowed,0) blocked,
    (select max(created_at) from gewerkora_v2.import_runs i where i.source_id=s.id) last_import,
    (select max(created_at) from gewerkora_v2.international_runs i where i.source=s.name) last_international_import
   from gewerkora_v2.sources s left join gewerkora_v2.source_policies p on p.source_id=s.id
   left join lateral(select count(*) open_count,count(*) filter(where d.decision='allowed') allowed from gewerkora_v2.jobs j join gewerkora_v2.publication_decisions d on d.job_id=j.id where j.source_id=s.id and j.status='open' and j.deadline>now())c on true
   where s.source_type='information'
  )x),'reasons',(
  select coalesce(jsonb_agg(to_jsonb(x) order by x.source,x.decision),'[]') from (
   select d.source,d.decision,count(*) as count from gewerkora_v2.publication_decisions d join gewerkora_v2.jobs j on j.id=d.job_id
   where j.status='open' and j.deadline>now() and d.decision<>'allowed' group by 1,2
  )x),'lifecycle',(
   select coalesce(jsonb_agg(to_jsonb(x) order by x.changed_at desc),'[]') from (
    select s.name,e.external_id,e.old_status,e.new_status,e.old_deadline,e.new_deadline,e.old_version,e.new_version,e.changed_at
    from gewerkora_v2.source_lifecycle_events e join gewerkora_v2.sources s on s.id=e.source_id order by e.id desc limit 50
   )x),'history',(
   select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]') from (
    select s.name,e.operation,e.note,e.policy_version,e.created_at from gewerkora_v2.source_policy_events e join gewerkora_v2.sources s on s.id=e.source_id order by e.id desc limit 50
   )x));
 end if;
 if jsonb_typeof(p_data) is distinct from 'object' or octet_length(p_data::text)>10000 then raise exception 'Invalid data';end if;
 note:=btrim(coalesce(p_data->>'note',''));
 if length(note) not between 5 and 1500 then raise exception 'Nachweis erforderlich';end if;
 if p_action='create_draft' then
  nm:=btrim(coalesce(p_data->>'name',''));
  if length(nm) not between 2 and 100 or length(btrim(coalesce(p_data->>'publisher',''))) not between 2 and 200 or
    length(coalesce(p_data->>'terms_url',''))>500 or coalesce(p_data->>'terms_url','') !~ '^https://[^[:space:]<>]+$' or
    length(btrim(coalesce(p_data->>'license',''))) not between 2 and 160 or length(coalesce(p_data->>'requirements','')) not between 5 and 2000
    or length(coalesce(p_data->>'attribution',''))>500 then raise exception 'Invalid source profile';end if;
  perform pg_advisory_xact_lock(hashtextextended('gw-source-center',0));
  if exists(select 1 from gewerkora_v2.sources where lower(name)=lower(nm)) or (select count(*) from gewerkora_v2.sources)>=100 then raise exception 'Source exists or limit';end if;
  insert into gewerkora_v2.sources(name,source_type) values(nm,'information') returning id into sid;
  insert into gewerkora_v2.source_policies(source_id,publisher,license_name,terms_url,attribution,requirements,review_note)
  values(sid,btrim(p_data->>'publisher'),btrim(p_data->>'license'),p_data->>'terms_url',coalesce(p_data->>'attribution',''),p_data->>'requirements',note) returning * into pol;
 else
  sid:=(p_data->>'id')::uuid;
  select * into pol from gewerkora_v2.source_policies where source_id=sid for update;
  if not found or pol.policy_version::text is distinct from p_data->>'version' then raise exception 'Source or stale version';end if;
  if p_action='save_draft' then
   if pol.mode='metadata' or exists(select 1 from gewerkora_v2.sources where id=sid and enabled) then raise exception 'Only inactive draft';end if;
   if length(btrim(coalesce(p_data->>'publisher',''))) not between 2 and 200 or
    length(coalesce(p_data->>'terms_url',''))>500 or coalesce(p_data->>'terms_url','') !~ '^https://[^[:space:]<>]+$' or
    length(btrim(coalesce(p_data->>'license',''))) not between 2 and 160 or length(coalesce(p_data->>'requirements','')) not between 5 and 2000
    or length(coalesce(p_data->>'attribution',''))>500 then raise exception 'Invalid source profile';end if;
   update gewerkora_v2.source_policies set publisher=btrim(p_data->>'publisher'),license_name=btrim(p_data->>'license'),terms_url=p_data->>'terms_url',attribution=coalesce(p_data->>'attribution',''),requirements=p_data->>'requirements',review_note=note,policy_version=policy_version+1 where source_id=sid returning * into pol;
  elsif p_action='pause' or p_action='terms_changed' then
   update gewerkora_v2.source_policies set state='paused',policy_version=policy_version+1,review_note=note where source_id=sid returning * into pol;
  elsif p_action='review' then
   if pol.mode<>'metadata' or pol.requires_recipient_terms or pol.requires_unmodified or pol.embargo_local_hour is not null or
     not exists(select 1 from gewerkora_v2.sources where id=sid and enabled and allow_display and not allow_commission and not allow_offer_forwarding) or p_data->>'confirm' is distinct from 'true'
   then raise exception 'Source not technically approved';end if;
   update gewerkora_v2.source_policies set state='active',policy_version=policy_version+1,checked_at=now(),review_due_at=now()+interval '90 days',review_note=note,watch_state=case when watch_state='changed' then 'reviewed' else watch_state end where source_id=sid returning * into pol;
  elsif p_action='hold_notice' then
   select id into jobid from gewerkora_v2.jobs where source_id=sid and kind='information' and external_id=p_data->>'external_id';
   if not found then raise exception 'Notice not found';end if;
   insert into gewerkora_v2.source_job_holds(job_id,actor,reason) values(jobid,auth.uid(),note) on conflict(job_id) do update set reason=excluded.reason,held_at=now(),actor=excluded.actor;
   note:='Auftrag '||jobid::text||': '||note;
  else raise exception 'Unknown operation';end if;
 end if;
 insert into gewerkora_v2.source_policy_events(source_id,operation,actor,note,policy_version) values(sid,p_action,auth.uid(),note,pol.policy_version);
 return jsonb_build_object('recorded',true,'test_only',true,'source_id',sid,'policy_version',pol.policy_version,'state',pol.state);
end $$;
revoke all on function gewerkora_erp.source_center(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.source_center(text,jsonb) to authenticated;
create function public.gw_erp_source_center(p_action text,p_data jsonb default '{}'::jsonb) returns jsonb
language sql security invoker set search_path=pg_catalog as $$ select gewerkora_erp.source_center(p_action,p_data) $$;
revoke all on function public.gw_erp_source_center(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_source_center(text,jsonb) to authenticated;

create function gewerkora_v2.watch_source_terms(p_name text) returns text
language plpgsql set search_path=pg_catalog,gewerkora_v2 as $$
declare u text; sid uuid; pol source_policies%rowtype; r extensions.http_response; body text; fingerprint text; outcome text;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then return 'staging_disabled';end if;
 -- Never fetch a URL supplied by an ERP user or the content of a partner's payload.
 u:=case p_name when 'TED' then 'https://ted.europa.eu/de/legal-notice'
 when 'TenderNed' then 'https://data.overheid.nl/dataset/aankondigingen-van-overheidsopdrachten---tenderned'
 when 'UK FTS' then 'https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/'
 when 'BOAMP' then 'https://www.boamp.fr/pages/donnees-ouvertes-et-api/'
 when 'BKMS' then 'https://oeffentlichevergabe.de/ui/de/publicationPolicy'
 else null end;
 if u is null then raise exception 'Unsupported watch';end if;
 select p.* into pol from source_policies p join sources s on s.id=p.source_id where s.name=p_name for update of p;
 if not found or pol.terms_url<>u then return 'no_policy';end if;
 begin
  perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS','12000');
  perform extensions.http_set_curlopt('CURLOPT_FOLLOWLOCATION','0');
  select * into r from extensions.http_get(u);
  if r.status<>200 or octet_length(r.content)>2000000 then raise exception 'HTTP/content error';end if;
  body:=regexp_replace(r.content,'<(script|style|noscript)[^>]*>.*?</\1>',' ','gis');
  body:=btrim(regexp_replace(regexp_replace(body,'<[^>]*>',' ','g'),'[[:space:]]+',' ','g'));
  -- A client-rendered shell (such as BKMS) is not evidence of unchanged terms.
  if length(body)<500 or body ilike '%doesn''t work properly without JavaScript%' then raise exception 'Unreadable policy';end if;
  fingerprint:=encode(sha256(convert_to(body,'UTF8')),'hex');
  outcome:=case when pol.watch_digest is null then 'baseline' when pol.watch_digest=fingerprint then 'unchanged' else 'changed' end;
  update source_policies set watch_digest=fingerprint,watch_checked_at=now(),
    watch_state=case when watch_state='changed' or outcome='changed' then 'changed' else outcome end,
    state=case when outcome='changed' and state='active' then 'paused' else state end,
    policy_version=policy_version+case when outcome='changed' then 1 else 0 end
    where source_id=pol.source_id;
  if outcome='changed' then insert into source_policy_events(source_id,operation,actor,note,policy_version)
    values(pol.source_id,'watch_changed',null,'Potenzielle Änderung der Webseite; manuelle Lizenzprüfung erforderlich.',pol.policy_version+1);end if;
  return outcome;
 exception when others then
  update source_policies set watch_checked_at=now(),watch_state=case when watch_state='changed' then 'changed' else 'needs_manual_check' end where source_id=pol.source_id;
  return 'needs_manual_check';
 end;
end $$;
revoke all on function gewerkora_v2.watch_source_terms(text) from public,anon,authenticated,service_role;
-- Conservative staggering, fixed free pages; fail closed at review expiry regardless of crawler state.
select cron.schedule('gw-source-terms-ted','12 3 * * *', $cron$select gewerkora_v2.watch_source_terms('TED')$cron$);
select cron.schedule('gw-source-terms-tenderned','17 3 * * *', $cron$select gewerkora_v2.watch_source_terms('TenderNed')$cron$);
select cron.schedule('gw-source-terms-uk','22 3 * * *', $cron$select gewerkora_v2.watch_source_terms('UK FTS')$cron$);
select cron.schedule('gw-source-terms-boamp','27 3 * * *', $cron$select gewerkora_v2.watch_source_terms('BOAMP')$cron$);
select cron.schedule('gw-source-terms-bkms','32 3 * * *', $cron$select gewerkora_v2.watch_source_terms('BKMS')$cron$);

-- gw_v32_catalog
CREATE OR REPLACE FUNCTION public.gw_v32_catalog(p_actor uuid, p_page integer, p_filters jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare page_no integer := greatest(1,least(coalesce(p_page,1),10000)); result jsonb;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) or not coalesce(valid_filters(p_filters),false) then raise exception 'Invalid catalog request';end if;
 -- Filter the entire eligible public catalog, then paginate; never include private mediation jobs.
 with matched as materialized (
  select j.id,j.title,j.sector,j.region,j.public_description as description,j.deadline,j.source_url,j.cpv_codes,j.country_codes,j.performance_city as city,j.location_quality,s.name as source,j.published_at,d.publisher,d.license_name,d.terms_url,d.attribution,d.data_url,d.source_file_name,d.source_file_date
  from jobs j join sources s on s.id=j.source_id join publication_decisions d on d.job_id=j.id and d.decision='allowed'
  where j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission and catalog_matches(j,p_filters)
 ), paged as (
  select * from matched order by published_at desc nulls last,id limit 50 offset (page_no-1)*50
 )
 select jsonb_build_object('items',coalesce((select jsonb_agg(to_jsonb(p)-'published_at' order by p.published_at desc nulls last,p.id) from paged p),'[]'::jsonb),
 'total',(select count(*) from matched),'locked',0,'access','free','page',page_no,'page_size',50) into result;
 return result;
end $function$
;


-- gw_v32_account
CREATE OR REPLACE FUNCTION public.gw_v32_account(p_actor uuid, p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare result jsonb; f jsonb; own boolean; eid uuid;
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 select exists(select 1 from owner_identity where user_id=p_actor) into own;
 if p_action='account' then return jsonb_build_object('catalog_access','free','owner',own);end if;
 if p_action in ('subscribers','grant_test_basic','revoke_test_basic') then raise exception 'Subscription retired';end if;
 if p_action='delete_search' then delete from saved_searches where id=(p_data->>'id')::uuid and user_id=p_actor;return '{"ok":true}';end if;
 if p_action='searches' then select coalesce(jsonb_agg(to_jsonb(x)-'user_id'),'[]') into result from (select * from saved_searches where user_id=p_actor order by created_at desc limit 20)x;return result;end if;
 if p_action='save_search' then
 f:=p_data->'filters';if not coalesce(valid_filters(f),false) then raise exception 'Invalid filters';end if;
 if not exists(select 1 from jsonb_each_text(f) x where x.key in ('sector','query','cpv','country','city','radius') and coalesce(x.value,'')<>'') then raise exception 'At least one filter';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw_search:'||p_actor,0));
 if (select count(*) from saved_searches where user_id=p_actor)>=20 then raise exception 'Search limit';end if;
 insert into saved_searches(user_id,name,filters) values(p_actor,left(p_data->>'name',80),f) returning id into eid;return jsonb_build_object('id',eid);
 end if;
 if p_action='tender_alerts' then
 select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from (select a.id,a.created_at,a.read_at,j.title,j.region,j.deadline,j.source_url,s.name as source,d.publisher,d.license_name,d.terms_url,d.attribution,d.data_url,d.source_file_name,d.source_file_date from tender_alerts a join jobs j on j.id=a.job_id join sources s on s.id=j.source_id join publication_decisions d on d.job_id=j.id and d.decision='allowed' where a.user_id=p_actor and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission order by a.created_at desc limit 100)x;return result;
 end if;
 if p_action='read_tender_alert' then update tender_alerts set read_at=now() where id=(p_data->>'id')::uuid and user_id=p_actor;return '{"ok":true}';end if;
 raise exception 'Unknown action';
end $function$
;


-- gw_v34_customer
CREATE OR REPLACE FUNCTION public.gw_v34_customer(p_actor uuid, p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare out jsonb; target uuid;
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 if p_action='remove_favorite' then
 delete from favorites where user_id=p_actor and job_id=(p_data->>'id')::uuid;return '{"ok":true}';
 end if;
 if p_action='add_favorite' then
 target:=(p_data->>'id')::uuid;
 if not exists(select 1 from jobs j join sources s on s.id=j.source_id join publication_decisions d on d.job_id=j.id and d.decision='allowed' where j.id=target and j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission) then raise exception 'Unavailable';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw_fav:'||p_actor,0));
 if (select count(*) from favorites where user_id=p_actor)>=200 then raise exception 'Favorite limit';end if;
 insert into favorites(user_id,job_id) values(p_actor,target) on conflict do nothing;
 return '{"ok":true}';
 end if;
 if p_action='favorites' then
 select coalesce(jsonb_agg(to_jsonb(x)),'[]') into out from (select j.id,j.title,j.region,j.sector,j.public_description description,j.deadline,j.source_url,j.cpv_codes,s.name source,d.publisher,d.license_name,d.terms_url,d.attribution,d.data_url,d.source_file_name,d.source_file_date from favorites f join jobs j on j.id=f.job_id join sources s on s.id=j.source_id join publication_decisions d on d.job_id=j.id and d.decision='allowed' where f.user_id=p_actor and j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission order by f.created_at desc limit 200)x;
 return out;end if;
 if p_action='alert_count' then return jsonb_build_object('unread',(select count(*) from tender_alerts a join jobs j on j.id=a.job_id join sources s on s.id=j.source_id join publication_decisions d on d.job_id=j.id and d.decision='allowed' where a.user_id=p_actor and a.read_at is null and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission));end if;
 raise exception 'Unknown action';
end $function$
;


-- generate_tender_alerts
CREATE OR REPLACE FUNCTION gewerkora_v2.generate_tender_alerts()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare n int;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then return 0;end if;
 insert into tender_alerts(user_id,job_id)
 select distinct a.user_id,j.id from saved_searches a join jobs j on j.kind='information' and j.status='open' and j.deadline>now() and j.published_at>=a.created_at join sources s on s.id=j.source_id join publication_decisions d on d.job_id=j.id and d.decision='allowed'
 where a.enabled and public.gw_v2_cloud_allowed(a.user_id) and s.enabled and s.allow_display and not s.allow_commission and catalog_matches(j,a.filters) and not exists(select 1 from tender_alerts old where old.user_id=a.user_id and old.job_id=j.id)
 order by a.user_id,j.id limit 1000 on conflict(user_id,job_id) do nothing;
 get diagnostics n=row_count;return n;
end $function$
;


-- gw_mail_route
CREATE OR REPLACE FUNCTION public.gw_mail_route(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare q gewerkora_mail.outbox%rowtype; j gewerkora_v2.jobs%rowtype; buyer uuid; buyer_company uuid; supplier uuid; actor uuid; msgid uuid; tuser uuid; roles jsonb:='[]'; k text;
begin
 select * into q from gewerkora_mail.outbox where id=p_id and state='processing';
 if not found or not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) then return jsonb_build_object('status','blocked');end if;
 if q.job_id is null then
  return jsonb_build_object('status',case when q.event_key like 'routing-smoke-v1/%' then 'fixture' else 'blocked' end);
 end if;
 select * into j from gewerkora_v2.jobs where id=q.job_id;
 if not found then return jsonb_build_object('status','blocked');end if;
 k:=q.event_kind;
 if k in ('internal_sos','internal_request') then
  if (k='internal_sos' and j.kind='sos') or (k='internal_request' and j.kind='request') then
   return jsonb_build_object('status','resolved','targets',jsonb_build_array(jsonb_build_object('role',case when k='internal_sos' then 'team_sos' else 'team_intake' end)));
  end if;
  return jsonb_build_object('status','blocked');
 end if;
 if k in ('invoice_issued','payment_confirmed') then return jsonb_build_object('status','blocked');end if;
 if k in ('customer_message','internal_message','company_message','offer_received','tender_alert') then
  if q.event_key !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return jsonb_build_object('status','blocked');end if;
  msgid:=q.event_key::uuid;
 end if;
 if k='tender_alert' then
  if not exists(select 1 from gewerkora_v2.publication_decisions d where d.job_id=j.id and d.decision='allowed' and d.allow_email) then return jsonb_build_object('status','blocked');end if;
  select a.user_id into tuser from gewerkora_v2.tender_alerts a join gewerkora_v2.alert_preferences p on p.user_id=a.user_id
   where a.id=msgid and a.job_id=j.id and p.email_digest_requested and j.kind='information' and j.status='open' and j.deadline>now()
   and public.gw_v2_cloud_allowed(a.user_id);
  if tuser is not null and public.gw_v2_cloud_allowed(tuser) then
   return jsonb_build_object('status','resolved','targets',jsonb_build_array(jsonb_build_object('role','tender_subscriber','user_id',tuser)));
  end if;return jsonb_build_object('status','blocked');
 end if;
 if k in ('internal_message','company_message') then
  if k='internal_message' and (exists(select 1 from gewerkora_v2.customer_messages m where m.id=msgid and m.job_id=j.id and not m.from_owner)
      or exists(select 1 from gewerkora_v2.messages m where m.id=msgid and m.job_id=j.id and m.recipient_company is null)) then
   return jsonb_build_object('status','resolved','targets',jsonb_build_array(jsonb_build_object('role','team_support')));
  elsif k='company_message' then
   select c.user_id into supplier from gewerkora_v2.messages m join gewerkora_v2.companies c on c.id=m.recipient_company
    where m.id=msgid and m.job_id=j.id and c.review_status='approved' and c.user_id<>m.sender
    and exists(select 1 from gewerkora_v2.owner_identity oi where oi.user_id=m.sender)
    and (c.id=j.company_id or exists(select 1 from gewerkora_v2.offers o where o.job_id=j.id and o.company_id=c.id));
   if supplier is not null and public.gw_v2_cloud_allowed(supplier) then
    return jsonb_build_object('status','resolved','targets',jsonb_build_array(jsonb_build_object('role','supplier','user_id',supplier)));
   end if;
  end if;return jsonb_build_object('status','blocked');
 end if;
 if j.kind not in ('request','sos','direct') then return jsonb_build_object('status','blocked');end if;
 select d.actor into actor from gewerkora_v2.test_request_details d where d.job_id=j.id;
 if j.company_id is not null then
  select c.user_id into buyer_company from gewerkora_v2.companies c where c.id=j.company_id and c.review_status='approved';
  if buyer_company is null or (actor is not null and actor<>buyer_company) then return jsonb_build_object('status','blocked');end if;
  buyer:=buyer_company;
 else buyer:=actor;end if;
 if buyer is null or not public.gw_v2_cloud_allowed(buyer) then return jsonb_build_object('status','blocked');end if;
 if (k='request_received' and j.kind<>'request') or (k='sos_received' and j.kind<>'sos') then return jsonb_build_object('status','blocked');end if;
 if k='customer_message' and not exists(select 1 from gewerkora_v2.customer_messages m where m.id=msgid and m.job_id=j.id and m.from_owner and m.sender<>buyer) then return jsonb_build_object('status','blocked');end if;
 if k='offer_received' and not exists(select 1 from gewerkora_v2.offers o where o.id=msgid and o.job_id=j.id) then return jsonb_build_object('status','blocked');end if;
 if k='case_completed' and not exists(select 1 from gewerkora_v2.case_work w where w.job_id=j.id and w.stage='done') then return jsonb_build_object('status','blocked');end if;
 if k not in ('request_received','sos_received','status_changed','customer_message','offer_received','case_completed','mediation_confirmed') then return jsonb_build_object('status','blocked');end if;
 roles:=jsonb_build_array(jsonb_build_object('role','buyer','user_id',buyer));
 if k='mediation_confirmed' then
  select c.user_id into supplier from gewerkora_v2.awards a join gewerkora_v2.offers o on o.id=a.offer_id and o.job_id=a.job_id join gewerkora_v2.companies c on c.id=o.company_id
  where a.job_id=j.id and a.approved_at is not null and a.buyer_confirmed_at is not null and a.supplier_confirmed_at is not null
   and j.status in ('contracted','paid','released') and c.review_status='approved' and c.user_id<>buyer;
  if supplier is null or not public.gw_v2_cloud_allowed(supplier) then return jsonb_build_object('status','blocked');end if;
  roles:=roles||jsonb_build_array(jsonb_build_object('role','supplier','user_id',supplier));
 end if;
 return jsonb_build_object('status','resolved','targets',roles);
end $function$
;


-- gw_v2_dispatch
CREATE OR REPLACE FUNCTION public.gw_v2_dispatch(p_actor uuid, p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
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
   if j.kind='information' and not own then raise exception 'Use public catalogue';end if;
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
end $function$
;


-- run_boamp
CREATE OR REPLACE FUNCTION gewerkora_v2.run_boamp(p_offset integer DEFAULT 0)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare response extensions.http_response; sid uuid; n integer;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) or p_offset not between 0 and 9000 then return 0;end if;
 select id into sid from sources where name='BOAMP' and enabled and allow_display and not allow_commission;
 if sid is null then return 0;end if;
 perform pg_advisory_xact_lock(hashtextextended('gw_international:BOAMP',0));
 perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS','25000');
 select * into response from extensions.http_get('https://boamp-datadila.opendatasoft.com/api/explore/v2.1/catalog/datasets/boamp/records?limit=50&offset='||p_offset||'&where=nature%3D%22APPEL_OFFRE%22%20AND%20famille%3D%22MAPA%22%20AND%20etat%3D%22INITIAL%22%20AND%20datelimitereponse%3E%22'||current_date::text||'%22&order_by=dateparution%20desc%2Cidweb%20desc');
 if response.status<>200 then insert into international_runs(source,outcome) values('BOAMP','http_'||response.status); return 0;end if;
 if length(response.content)>16000000 then raise exception 'Response limit';end if;
 insert into jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,country_codes,location_quality,source_updated_at,status,published_at,source_file_name,source_file_date)
 select 'information',sid,r->>'idweb','https://www.boamp.fr/pages/avis/?q=idweb:'||(r->>'idweb'),left(r->>'objet',120),case when r->'type_marche' ? 'TRAVAUX' then 'construction' else 'other' end,'France'||case when r->>'code_departement_prestation' ~ '^[0-9A-Z, ]{1,20}$' then ' · '||(r->>'code_departement_prestation') else '' end,'Source : DILA – BOAMP, Licence Ouverte 2.0. Vérifier l’avis original.',0,(r->>'datelimitereponse')::timestamptz,array['FRA'],'source_country',(r->>'dateparution')::date::timestamptz,'open',now(),left(r->>'filename',240),case when r->>'filedate' ~ '^\d{4}-\d{2}-\d{2}$' then (r->>'filedate')::date else null end
 from jsonb_array_elements(response.content::jsonb->'results') r
 where r->>'idweb' ~ '^[0-9]{2}-[0-9]{1,10}$' and r->>'famille'='MAPA' and r->>'nature'='APPEL_OFFRE' and r->>'etat'='INITIAL' and (r->>'datelimitereponse')::timestamptz>now() and nullif(btrim(r->>'objet'),'') is not null
 on conflict(source_id,external_id) do update set source_file_name=coalesce(excluded.source_file_name,jobs.source_file_name),source_file_date=coalesce(excluded.source_file_date,jobs.source_file_date) where jobs.source_file_name is distinct from coalesce(excluded.source_file_name,jobs.source_file_name) or jobs.source_file_date is distinct from coalesce(excluded.source_file_date,jobs.source_file_date);
 get diagnostics n=row_count;
 insert into international_runs(source,imported,outcome) values('BOAMP',n,'ok');
 return n;
end $function$
;


-- gw_v34_cockpit
CREATE OR REPLACE FUNCTION public.gw_v34_cockpit(p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
begin
 perform require_owner(p_actor);
 return jsonb_build_object(
 'catalog',(select count(*) from jobs j join sources s on s.id=j.source_id join publication_decisions d on d.job_id=j.id and d.decision='allowed' where j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display),
 'with_cpv',(select count(*) from jobs where kind='information' and status='open' and deadline>now() and cardinality(cpv_codes)>0),
 'with_location',(select count(*) from jobs where kind='information' and status='open' and deadline>now() and lat is not null and lon is not null),
 'centers',(select count(*) from city_centers),
 'pending_premium',(select count(*) from jobs where kind in ('direct','request','sos') and status='pending'),
 'pending_sos',(select count(*) from jobs where kind='sos' and status='pending'),
 'pending_companies',(select count(*) from companies where review_status='pending'),
 'pending_awards',(select count(*) from jobs where kind in ('direct','request','sos') and status='selection'),
 'commission_by_status',(select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select status,currency,count(*) as count,sum(amount_cents) as cents from commissions group by status,currency)x),
 'sources',(select coalesce(jsonb_agg(to_jsonb(x) order by x.name),'[]') from (select s.name,s.enabled,count(j.id) filter(where j.status='open' and j.deadline>now()) as active from sources s left join jobs j on j.source_id=s.id group by s.id,s.name,s.enabled)x),
 'runs',(select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]') from (select source,created_at,outcome,imported from international_runs order by created_at desc limit 15)x),
 'alerts',(select count(*) from tender_alerts),
 'searches',(select count(*) from saved_searches));
end $function$
;

