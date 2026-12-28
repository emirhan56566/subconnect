alter table gewerkora_v2.jobs add column if not exists country_codes text[] not null default '{}', add column if not exists performance_city text, add column if not exists location_quality text, add column if not exists lat double precision, add column if not exists lon double precision;
alter table gewerkora_v2.jobs add column if not exists source_updated_at timestamptz;
create table gewerkora_v2.international_runs(id bigint generated always as identity primary key, source text not null, created_at timestamptz not null default now(), imported integer not null default 0, updated integer not null default 0, outcome text not null);
alter table gewerkora_v2.international_runs enable row level security;
revoke all on gewerkora_v2.international_runs from public,anon,authenticated;
insert into gewerkora_v2.sources(name,source_type,enabled,allow_display) values('UK FTS','information',true,true),('BOAMP','information',true,true);
create function gewerkora_v2.run_international(p_source text,p_offset integer default 0) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare sid uuid; response extensions.http_response; item jsonb; items jsonb; tid text; ref text; title text; dl timestamptz; codes text[]; sector text; region text; city text; country text; stamp timestamptz; n int:=0; u int:=0; affected int; exists_before boolean; base_url text;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 select id into sid from sources where name=p_source and enabled and allow_display and not allow_commission and source_type='information';
 if sid is null or p_source not in ('UK FTS','BOAMP') or p_offset not between 0 and 9000 then raise exception 'Invalid source';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw_international:'||p_source,0));
 perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS','25000');
 if p_source='UK FTS' then
 base_url:='https://www.find-tender.service.gov.uk/api/1.0/ocdsReleasePackages?limit=100&stages=tender';
 else
 base_url:='https://boamp-datadila.opendatasoft.com/api/explore/v2.1/catalog/datasets/boamp/records?limit=50&offset='||p_offset||'&where=nature%3D%22APPEL_OFFRE%22%20AND%20famille%3D%22MAPA%22%20AND%20etat%3D%22INITIAL%22%20AND%20datelimitereponse%3E%22'||current_date::text||'%22&order_by=dateparution%20desc%2Cidweb%20desc';
 end if;
 select * into response from extensions.http_get(base_url);
 if response.status<>200 then insert into international_runs(source,outcome) values(p_source,'http_'||response.status); return jsonb_build_object('status',response.status);end if;
 if length(response.content)>16000000 then raise exception 'Response limit';end if;
 items:=response.content::jsonb->(case when p_source='UK FTS' then 'releases' else 'results' end);
 if jsonb_typeof(items) is distinct from 'array' or jsonb_array_length(items)>100 then raise exception 'Invalid response';end if;
 for item in select value from jsonb_array_elements(items) loop
 begin
 city:=null; codes:='{}';
 if p_source='UK FTS' then
 tid:=item->>'ocid';ref:=item->>'id';title:=item#>>'{tender,title}';stamp:=(item->>'date')::timestamptz;country:='GBR';
 if tid !~ '^ocds-[a-zA-Z0-9-]{5,100}$' or ref !~ '^[0-9]{1,9}-[0-9]{4}$' or stamp is null then continue;end if;
 if item#>>'{tender,status}' is distinct from 'active' then
 update jobs set status='expired',source_updated_at=stamp where source_id=sid and external_id=tid and (source_updated_at is null or source_updated_at<=stamp);
 continue;end if;
 dl:=(item#>>'{tender,tenderPeriod,endDate}')::timestamptz;
 select coalesce(array_agg(distinct v),'{}') into codes from (select x->>'id' v from jsonb_path_query(item,'$.tender.items[*].additionalClassifications[*]') x where x->>'scheme'='CPV' union select x->>'id' from jsonb_path_query(item,'$.tender.items[*].classification') x where x->>'scheme'='CPV' union select x->>'id' from jsonb_path_query(item,'$.tender.classification') x where x->>'scheme'='CPV') q where v ~ '^[0-9]{8}$';
 select case when count(distinct v)=1 then min(v) end into city from (select x->>'locality' v from jsonb_path_query(item,'$.tender.items[*].deliveryAddresses[*]') x) q where nullif(btrim(v),'') is not null;
 region:=coalesce(city,'United Kingdom');
 ref:='https://www.find-tender.service.gov.uk/Notice/'||ref;
 else
 tid:=item->>'idweb'; title:=item->>'objet'; stamp:=(item->>'dateparution')::date::timestamptz; country:='FRA';
 if tid !~ '^[0-9]{2}-[0-9]{1,10}$' or item->>'famille'<>'MAPA' or item->>'nature'<>'APPEL_OFFRE' or item->>'etat'<>'INITIAL' then continue;end if;
 dl:=(item->>'datelimitereponse')::timestamptz;
 region:='France'||case when item->>'code_departement_prestation' ~ '^[0-9A-Z, ]{1,20}$' then ' · '||item->>'code_departement_prestation' else '' end;
 ref:='https://www.boamp.fr/pages/avis/?q=idweb:'||tid;
 end if;
 if nullif(btrim(title),'') is null or dl is null or dl<=now() then continue;end if;
 sector:=case when exists(select 1 from unnest(codes)c where c like '45%') or (p_source='BOAMP' and item->'type_marche' ? 'TRAVAUX') then 'construction' when exists(select 1 from unnest(codes)c where c like '90%') then 'cleaning' when exists(select 1 from unnest(codes)c where c like '72%') then 'it' when exists(select 1 from unnest(codes)c where c like '60%') then 'transport' else 'other' end;
 select exists(select 1 from jobs where source_id=sid and external_id=tid) into exists_before;
 insert into jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,cpv_codes,country_codes,performance_city,location_quality,source_updated_at,status,published_at)
 values('information',sid,tid,ref,left(title,120),sector,left(region,150),case when p_source='UK FTS' then 'Contains public sector information licensed under the Open Government Licence v3.0. Find a Tender / Cabinet Office. Verify original notice.' else 'Source : DILA – BOAMP, Licence Ouverte 2.0. Vérifier l’avis original.' end,0,dl,codes,array[country],city,case when city is not null then 'performance_city' else 'source_country' end,stamp,'open',now())
 on conflict(source_id,external_id) do update set source_url=excluded.source_url,title=excluded.title,sector=excluded.sector,region=excluded.region,deadline=excluded.deadline,cpv_codes=excluded.cpv_codes,performance_city=excluded.performance_city,location_quality=excluded.location_quality,source_updated_at=excluded.source_updated_at,status='open'
 where jobs.source_updated_at is null or jobs.source_updated_at<excluded.source_updated_at;
 get diagnostics affected=row_count;
 if affected>0 then if exists_before then u:=u+1;else n:=n+1;end if;end if;
 exception when invalid_datetime_format or datetime_field_overflow or invalid_text_representation or not_null_violation or check_violation then continue;
 end;
 end loop;
 insert into international_runs(source,imported,updated,outcome) values(p_source,n,u,'ok');
 return jsonb_build_object('status',200,'received',jsonb_array_length(items),'imported',n,'updated',u);
end $$;
revoke all on function gewerkora_v2.run_international(text,integer) from public,anon,authenticated,service_role;
