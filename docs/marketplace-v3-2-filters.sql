create table gewerkora_v2.city_centers(country text not null,city text not null,lat double precision not null check(lat between -90 and 90),lon double precision not null check(lon between -180 and 180),primary key(country,city));
alter table gewerkora_v2.city_centers enable row level security;
revoke all on gewerkora_v2.city_centers from public,anon,authenticated;
grant select on gewerkora_v2.city_centers to service_role;
-- Small manually curated approximate city-center pilot, not street-level geocoding.
insert into gewerkora_v2.city_centers values
('DEU','Koblenz',50.3569,7.5889),('DEU','Berlin',52.5200,13.4050),('DEU','Bonn',50.7374,7.0982),('DEU','Köln',50.9375,6.9603),('DEU','Frankfurt am Main',50.1109,8.6821),('DEU','Mainz',49.9929,8.2473),('DEU','Hamburg',53.5511,9.9937),('DEU','München',48.1351,11.5820),('DEU','Düsseldorf',51.2277,6.7735),('DEU','Stuttgart',48.7758,9.1829),('FRA','Paris',48.8566,2.3522),('FRA','Lyon',45.7640,4.8357),('FRA','Marseille',43.2965,5.3698),('FRA','Beauvais',49.4295,2.0807),('GBR','London',51.5074,-0.1278),('GBR','Glasgow',55.8642,-4.2518),('GBR','Edinburgh',55.9533,-3.1883),('GBR','Manchester',53.4808,-2.2426),('IRL','Dublin',53.3498,-6.2603),('NOR','Oslo',59.9139,10.7522),('ITA','Bologna',44.4949,11.3426),('BGR','София',42.6977,23.3219),('NLD','Amsterdam',52.3676,4.9041);
create function gewerkora_v2.refresh_catalog_locations() returns void language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
 update jobs j set country_codes=array['DEU'],location_quality='source_country' from sources s where j.source_id=s.id and s.name='BKMS' and j.kind='information' and cardinality(j.country_codes)=0;
 -- Old TED buyer-country fields are useful as country hints, never as performance cities.
 update jobs j set country_codes=coalesce((select array_agg(distinct v[1]) from regexp_matches(j.region,'\m([A-Z]{3})\M','g') v),'{}'),location_quality=case when region like '% · %' and region not like 'Buyer:%' then 'performance_reported' else 'country_hint' end,
 performance_city=case when region like '% · %' and region not like 'Buyer:%' and split_part(region,' · ',1) not like '%,%' then nullif(btrim(split_part(region,' · ',1)),'') end
 from sources s where j.source_id=s.id and s.name='TED' and j.kind='information' and cardinality(j.country_codes)=0;
 update jobs j set lat=c.lat,lon=c.lon from city_centers c where j.kind='information' and j.performance_city is not null and cardinality(j.country_codes)=1 and j.country_codes[1]=c.country and lower(btrim(j.performance_city))=lower(c.city) and j.location_quality in ('performance_reported','performance_city') and j.lat is null;
end $$;
revoke all on function gewerkora_v2.refresh_catalog_locations() from public,anon,authenticated,service_role;
create function gewerkora_v2.basic_active(p_actor uuid) returns boolean language sql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
select p_actor is not null and (exists(select 1 from owner_identity where user_id=p_actor) or exists(select 1 from basic_entitlements where user_id=p_actor and valid_until>now()))
$$;
revoke all on function gewerkora_v2.basic_active(uuid) from public,anon,authenticated;
grant execute on function gewerkora_v2.basic_active(uuid) to service_role;
create function gewerkora_v2.catalog_matches(j gewerkora_v2.jobs,p jsonb) returns boolean language sql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
 select
 (coalesce(p->>'sector','')='' or j.sector=p->>'sector')
 and (coalesce(p->>'query','')='' or position(lower(left(p->>'query',100)) in lower(concat_ws(' ',j.title,j.region,j.public_description,array_to_string(j.cpv_codes,' '))))>0)
 and (coalesce(p->>'cpv','')='' or exists(select 1 from unnest(j.cpv_codes)c where c like (p->>'cpv')||'%'))
 and (coalesce(p->>'country','')='' or (p->>'country')=any(j.country_codes))
 and (coalesce(p->>'city','')='' or position(lower(left(p->>'city',100)) in lower(coalesce(j.performance_city,'')))>0)
 and (coalesce(p->>'radius','')='' or exists(select 1 from city_centers c where c.country=p->>'center_country' and c.city=p->>'center_city' and j.lat is not null and j.lon is not null and 6371*2*asin(sqrt(least(1.0,power(sin(radians(j.lat-c.lat)/2),2)+cos(radians(c.lat))*cos(radians(j.lat))*power(sin(radians(j.lon-c.lon)/2),2)))) <= (p->>'radius')::numeric))
$$;
revoke all on function gewerkora_v2.catalog_matches(gewerkora_v2.jobs,jsonb) from public,anon,authenticated;
grant execute on function gewerkora_v2.catalog_matches(gewerkora_v2.jobs,jsonb) to service_role;
create function gewerkora_v2.valid_filters(p jsonb) returns boolean language sql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
select jsonb_typeof(p)='object' and length(p::text)<=2000
 and coalesce(p->>'cpv','') ~ '^[0-9]{0,8}$' and coalesce(p->>'country','') ~ '^([A-Z]{3})?$'
 and case when coalesce(p->>'radius','')='' then true when (p->>'radius') ~ '^[0-9]{1,3}$' then (p->>'radius')::integer between 1 and 500 and exists(select 1 from city_centers where country=p->>'center_country' and city=p->>'center_city') else false end
$$;
revoke all on function gewerkora_v2.valid_filters(jsonb) from public,anon,authenticated;
grant execute on function gewerkora_v2.valid_filters(jsonb) to service_role;
create function public.gw_v32_catalog(p_actor uuid,p_page integer,p_filters jsonb) returns jsonb language plpgsql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare paid boolean; total integer; free_n integer; price integer; rows jsonb; page_no integer;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) or not coalesce(valid_filters(p_filters),false) then raise exception 'Invalid catalog request';end if;
 select free_count,basic_price_cents into free_n,price from catalog_settings where singleton;
 paid:=basic_active(p_actor); page_no:=case when paid then greatest(1,least(coalesce(p_page,1),10000)) else 1 end;
 select count(*) into total from jobs j join sources s on s.id=j.source_id where j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission;
 with ranked as (select j as job,s.name as source,row_number() over(order by j.published_at desc nulls last,j.id) rn from jobs j join sources s on s.id=j.source_id where j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission),
 allowed as (select (job).id id,(job).title title,(job).sector sector,(job).region region,(job).public_description description,(job).deadline deadline,(job).source_url source_url,(job).cpv_codes cpv_codes,(job).country_codes country_codes,(job).performance_city city,(job).location_quality location_quality,source,rn from ranked where (paid or rn<=free_n) and catalog_matches(job,p_filters) order by rn limit case when paid then 50 else free_n end offset case when paid then (page_no-1)*50 else 0 end)
 select coalesce(jsonb_agg(to_jsonb(a)-'rn' order by rn),'[]') into rows from allowed a;
 return jsonb_build_object('items',rows,'total',total,'locked',case when paid then 0 else greatest(total-free_n,0) end,'basic',paid,'free_count',free_n,'price_cents',price,'page',page_no,'page_size',case when paid then 50 else free_n end);
end $$;
revoke all on function public.gw_v32_catalog(uuid,integer,jsonb) from public,anon,authenticated;
grant execute on function public.gw_v32_catalog(uuid,integer,jsonb) to service_role;
create function public.gw_v32_centers() returns jsonb language sql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$select coalesce(jsonb_agg(jsonb_build_object('country',country,'city',city) order by country,city),'[]') from city_centers$$;
revoke all on function public.gw_v32_centers() from public,anon,authenticated;
grant execute on function public.gw_v32_centers() to service_role;
