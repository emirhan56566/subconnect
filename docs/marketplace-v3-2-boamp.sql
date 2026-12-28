create or replace function gewerkora_v2.run_boamp(p_offset integer default 0) returns integer
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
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
 insert into jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,country_codes,location_quality,source_updated_at,status,published_at)
 select 'information',sid,r->>'idweb','https://www.boamp.fr/pages/avis/?q=idweb:'||(r->>'idweb'),left(r->>'objet',120),case when r->'type_marche' ? 'TRAVAUX' then 'construction' else 'other' end,'France'||case when r->>'code_departement_prestation' ~ '^[0-9A-Z, ]{1,20}$' then ' · '||(r->>'code_departement_prestation') else '' end,'Source : DILA – BOAMP, Licence Ouverte 2.0. Vérifier l’avis original.',0,(r->>'datelimitereponse')::timestamptz,array['FRA'],'source_country',(r->>'dateparution')::date::timestamptz,'open',now()
 from jsonb_array_elements(response.content::jsonb->'results') r
 where r->>'idweb' ~ '^[0-9]{2}-[0-9]{1,10}$' and r->>'famille'='MAPA' and r->>'nature'='APPEL_OFFRE' and r->>'etat'='INITIAL' and (r->>'datelimitereponse')::timestamptz>now() and nullif(btrim(r->>'objet'),'') is not null
 on conflict(source_id,external_id) do nothing;
 get diagnostics n=row_count;
 insert into international_runs(source,imported,outcome) values('BOAMP',n,'ok');
 return n;
end $$;
revoke all on function gewerkora_v2.run_boamp(integer) from public,anon,authenticated,service_role;
