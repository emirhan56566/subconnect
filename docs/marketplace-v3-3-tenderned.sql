insert into gewerkora_v2.sources(name,source_type,enabled,allow_display) values('TenderNed','information',true,true),('AT Kerndaten','information',false,false),('simap.ch','information',false,false) on conflict(name) do nothing;
create function gewerkora_v2.run_tenderned(p_page integer default 0) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare sid uuid; response extensions.http_response; items jsonb; n integer;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) or p_page not between 0 and 5 then return '{"disabled":true}';end if;
 select id into sid from sources where name='TenderNed' and enabled and allow_display and not allow_commission;
 if sid is null then return '{"disabled":true}';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw_tenderned',0));
 perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS','20000');
 select * into response from extensions.http_get('https://www.tenderned.nl/papi/tenderned-rs-tns/v2/publicaties?page='||p_page||'&size=100');
 if response.status<>200 then insert into international_runs(source,outcome) values('TenderNed','http_'||response.status);return jsonb_build_object('status',response.status);end if;
 if length(response.content)>4000000 then raise exception 'Response limit';end if;
 items:=response.content::jsonb->'content';
 if jsonb_typeof(items) is distinct from 'array' or jsonb_array_length(items)>100 then raise exception 'Invalid response';end if;
 -- Store one entry per procurement reference. Do not revive an older publication.
 with valid as (
 select distinct on (r->>'kenmerk') r
 from jsonb_array_elements(items) r where r->>'kenmerk' ~ '^[0-9]{1,12}$' and r->>'publicatieId' ~ '^[0-9]{1,12}$'
 order by r->>'kenmerk',(r->>'publicatieId')::bigint desc
 )
 update jobs j set status='expired',source_updated_at=now()
 from valid v where j.source_id=sid and j.external_id=v.r->>'kenmerk'
 and v.r#>>'{typePublicatie,code}' in ('AGO','VBE') and (v.r->>'publicatieId')::bigint >= substring(j.source_url from '[0-9]+$')::bigint;
 with valid as (
 select distinct on (r->>'kenmerk') r
 from jsonb_array_elements(items) r where r->>'kenmerk' ~ '^[0-9]{1,12}$' and r->>'publicatieId' ~ '^[0-9]{1,12}$'
 order by r->>'kenmerk',(r->>'publicatieId')::bigint desc
 )
 insert into jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,country_codes,location_quality,source_updated_at,status,published_at)
 select 'information',sid,r->>'kenmerk','https://www.tenderned.nl/aankondigingen/overzicht/'||(r->>'publicatieId'),left(r->>'aanbestedingNaam',120),case when r#>>'{typeOpdracht,code}'='W' then 'construction' else 'other' end,'Niederlande','Quelle: TenderNed (CC0 1.0). Auszug; Originalbekanntmachung und Frist prüfen.',0,(r->>'sluitingsDatum')::timestamp at time zone 'Europe/Amsterdam',array['NLD'],'source_country',(r->>'publicatieDatum')::date::timestamp at time zone 'Europe/Amsterdam','open',now()
 from valid
 where r->>'europees'='false' and r#>>'{typePublicatie,code}'='AAO' and r#>>'{publicatiestatus,code}'='PUB'
 and r->>'isVroegtijdigeBeeindiging'='false' and r->>'isEformsWijziging'='false'
 and r->>'sluitingsDatum' ~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$' and (r->>'sluitingsDatum')::timestamp at time zone 'Europe/Amsterdam'>now()
 and nullif(btrim(r->>'aanbestedingNaam'),'') is not null
 on conflict(source_id,external_id) do update set source_url=excluded.source_url,title=excluded.title,deadline=excluded.deadline,source_updated_at=excluded.source_updated_at,status='open'
 where substring(jobs.source_url from '[0-9]+$')::bigint < substring(excluded.source_url from '[0-9]+$')::bigint and jobs.status='open';
 get diagnostics n=row_count;
 insert into international_runs(source,imported,outcome) values('TenderNed',n,'ok');
 return jsonb_build_object('status',200,'received',jsonb_array_length(items),'written',n);
end $$;
revoke all on function gewerkora_v2.run_tenderned(integer) from public,anon,authenticated,service_role;
