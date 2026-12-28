create table gewerkora_v2.postal_places(
 postal_code text not null, city text not null, lat double precision not null,lon double precision not null,
 primary key(postal_code,city),check(lat between 47 and 56 and lon between 5 and 16)
);
create table gewerkora_v2.research_terms(
 trade text primary key, keyword text not null, sector text not null, next_page integer not null default 1, last_run timestamptz, last_outcome text
);
insert into gewerkora_v2.research_terms(trade,keyword,sector) values
('Rohbau','Bau','construction'),('Trockenbau','Trockenbau','construction'),('Malerarbeiten','Maler','construction'),('Fliesen & Boden','Fliesen','construction'),('Elektro','Elektro','construction'),('Sanitär & Heizung','Heizung','construction'),('Klima & Lüftung','Klima','construction'),('Tiefbau & Glasfaser','Tiefbau','construction'),('Photovoltaik','Solar','construction'),('Dach & Fassade','Dach','construction'),('Gerüstbau','Geruestbau','construction'),('Gebäudereinigung','Reinigung','cleaning'),('Hausmeisterservice','Hausmeister','services'),('Leckageortung & Trocknung','Trocknung','construction'),('Sanierung','Sanierung','construction'),('Abbruch & Entsorgung','Abbruch','construction'),('Garten & Landschaft','Garten','garden'),('Sonstige','Dienstleistung','other');
create table gewerkora_v2.external_firms(
 lei text primary key check(lei ~ '^[A-Z0-9]{20}$'),name text not null check(length(name) between 1 and 250),country text not null default 'DE',postal_code text,city text,lat double precision,lon double precision,
 source text not null default 'GLEIF',license text not null default 'CC0-1.0',last_seen timestamptz not null default now(),registration_status text not null
);
create table gewerkora_v2.external_firm_trades(
 lei text references gewerkora_v2.external_firms(lei) on delete cascade,trade text references gewerkora_v2.research_terms(trade),primary key(lei,trade)
);
create index ext_firm_postal_idx on gewerkora_v2.external_firms(postal_code);
create table gewerkora_v2.research_runs(
 id bigint generated always as identity primary key, trade text not null, page integer not null, outcome text not null, imported int not null default 0, created_at timestamptz not null default now()
);
create table gewerkora_v2.case_preparation(
 job_id uuid primary key references gewerkora_v2.jobs(id) on delete cascade,trade text,postal_code text,created_at timestamptz not null default now(),task_id uuid references gewerkora_v2.case_tasks(id) on delete set null
);
create table gewerkora_v2.external_candidate_links(
 job_id uuid references gewerkora_v2.jobs(id) on delete cascade,lei text references gewerkora_v2.external_firms(lei),candidate_id uuid references gewerkora_v2.case_candidates(id) on delete cascade,primary key(job_id,lei)
);
alter table gewerkora_v2.postal_places enable row level security;
alter table gewerkora_v2.research_terms enable row level security;
alter table gewerkora_v2.external_firms enable row level security;
alter table gewerkora_v2.external_firm_trades enable row level security;
alter table gewerkora_v2.research_runs enable row level security;
alter table gewerkora_v2.case_preparation enable row level security;
alter table gewerkora_v2.external_candidate_links enable row level security;
revoke all on gewerkora_v2.postal_places,gewerkora_v2.research_terms,gewerkora_v2.external_firms,gewerkora_v2.external_firm_trades,gewerkora_v2.research_runs,gewerkora_v2.case_preparation,gewerkora_v2.external_candidate_links from public,anon,authenticated;
grant select on gewerkora_v2.postal_places,gewerkora_v2.research_terms,gewerkora_v2.external_firms,gewerkora_v2.external_firm_trades,gewerkora_v2.research_runs,gewerkora_v2.case_preparation,gewerkora_v2.external_candidate_links to service_role;
grant insert on gewerkora_v2.external_candidate_links to service_role;
create function gewerkora_v2.load_postal_places() returns integer language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2,extensions as $$
declare r extensions.http_response;n int;
begin
 r:=extensions.http_get('https://symerio.github.io/postal-codes-data/data/geonames/DE.txt');
 if r.status<>200 or octet_length(r.content)>5000000 or octet_length(r.content)<100000 then raise exception 'Postal data unavailable';end if;
 with lines as(select string_to_array(line,E'\t') f from regexp_split_to_table(r.content,E'\n') line),valid as(
 select f[2] postal_code,left(btrim(f[3]),180) city,f[10]::float8 lat,f[11]::float8 lon from lines where f[1]='DE' and f[2]~'^[0-9]{5}$' and length(btrim(f[3])) between 1 and 180 and f[10]~'^[0-9]{2}(\.[0-9]+)?$' and f[11]~'^[0-9]{1,2}(\.[0-9]+)?$'
 )
 insert into postal_places select postal_code,city,avg(lat),avg(lon) from valid where lat between 47 and 56 and lon between 5 and 16 group by postal_code,city on conflict(postal_code,city) do update set lat=excluded.lat,lon=excluded.lon;
 get diagnostics n=row_count;return n;
end $$;
create function gewerkora_v2.research_geo_refresh() returns integer language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare n int;
begin
 with p as(select postal_code,avg(lat) lat,avg(lon) lon from postal_places group by postal_code having max(lat)-min(lat)<0.3 and max(lon)-min(lon)<0.3)
 update external_firms f set lat=p.lat,lon=p.lon from p where f.postal_code=p.postal_code and f.country='DE';
 with cities as(select lower(city) city,min(city) label,avg(lat) lat,avg(lon) lon from postal_places group by lower(city) having max(lat)-min(lat)<0.3 and max(lon)-min(lon)<0.3)
 insert into city_centers(country,city,lat,lon) select 'DEU',c.label,c.lat,c.lon from cities c where exists(select 1 from jobs j where j.kind='information' and cardinality(j.country_codes)=1 and j.country_codes[1]='DEU' and lower(btrim(j.performance_city))=c.city and j.location_quality in ('performance_reported','performance_city')) and not exists(select 1 from city_centers x where x.country='DEU' and lower(x.city)=c.city) on conflict do nothing;
 get diagnostics n=row_count;
 perform refresh_catalog_locations();return n;
end $$;
create function gewerkora_v2.run_gleif(p_trade text default null) returns jsonb language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2,extensions as $$
declare t research_terms%rowtype;r extensions.http_response;v jsonb;e jsonb;l text;nm text;z text;ct text;n int:=0; pg int;lastpage int; outcome text:='ok';
begin
 if not pg_try_advisory_xact_lock(hashtext('gw38_gleif')) then return '{"outcome":"busy"}';end if;
 select * into t from research_terms where (p_trade is null or trade=p_trade) order by last_run nulls first,trade limit 1 for update;
 if not found then raise exception 'Unknown trade';end if;
 if t.last_run>now()-interval '30 minutes' then return '{"outcome":"cooldown"}';end if;
 pg:=t.next_page;
 begin
 r:=extensions.http_get('https://api.gleif.org/api/v1/lei-records?filter%5Bentity.legalAddress.country%5D=DE&filter%5Bentity.legalName%5D='||t.keyword||'&filter%5Bentity.status%5D=ACTIVE&page%5Bsize%5D=50&page%5Bnumber%5D='||pg);
 if r.status<>200 or octet_length(r.content)>2500000 then raise exception 'HTTP %',r.status;end if;
 if jsonb_typeof(r.content::jsonb->'data') is distinct from 'array' then raise exception 'Invalid data';end if;
 lastpage:=greatest(1,least(100,coalesce((r.content::jsonb->'meta'->'pagination'->>'lastPage')::int,1)));
 for v in select value from jsonb_array_elements(r.content::jsonb->'data') limit 50 loop
  e:=v->'attributes'->'entity';l:=v->>'id';nm:=btrim(e->'legalName'->>'name');z:=e->'legalAddress'->>'postalCode';ct:=e->'legalAddress'->>'city';
  if l~'^[A-Z0-9]{20}$' and length(nm) between 1 and 250 and nm~*'\m(GmbH|AG|KG|UG|SE|mbH)\M' and position(lower(t.keyword) in lower(nm))>0 and e->>'status'='ACTIVE' and e->'legalAddress'->>'country'='DE' and v->'attributes'->'registration'->>'status'='ISSUED' then
   insert into external_firms(lei,name,postal_code,city,registration_status) values(l,nm,case when z~'^[0-9]{5}$' then z end,left(ct,180),'ISSUED') on conflict(lei) do update set name=excluded.name,postal_code=excluded.postal_code,city=excluded.city,registration_status=excluded.registration_status,last_seen=now(),lat=null,lon=null;
   insert into external_firm_trades values(l,t.trade) on conflict do nothing;n:=n+1;
  end if;
 end loop;
 update research_terms set next_page=case when pg>=lastpage then 1 else pg+1 end,last_run=now(),last_outcome='ok' where trade=t.trade;
 exception when others then n:=0;outcome:=left(SQLERRM,180);update research_terms set last_run=now(),last_outcome=outcome where trade=t.trade;end;
 insert into research_runs(trade,page,outcome,imported) values(t.trade,pg,outcome,n);
 perform research_geo_refresh();
 return jsonb_build_object('trade',t.trade,'page',pg,'imported',n,'outcome',outcome);
end $$;
create function gewerkora_v2.prepare_cases() returns int language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare j record;o uuid;tid uuid;n int:=0;
begin
 if not pg_try_advisory_xact_lock(hashtext('gw38_prepare')) then return 0;end if;
 select user_id into o from owner_identity limit 1;if o is null then return 0;end if;
 for j in select x.id,x.kind,d.trade,d.postal_code from jobs x left join test_request_details d on d.job_id=x.id where x.kind in ('request','sos','direct') and x.status='pending' and not exists(select 1 from case_preparation p where p.job_id=x.id) order by (x.kind='sos') desc,x.created_at limit 50 loop
 tid:=null;
 if not exists(select 1 from case_tasks t where t.job_id=j.id) then
 insert into case_tasks(job_id,title,due_on,created_by) values(j.id,'Automatisch vorbereitet: Bedarf und Recherchevorschläge prüfen',(now() at time zone 'Europe/Berlin')::date+case when j.kind='sos' then 0 else 1 end,o) returning id into tid;
 end if;
 insert into case_preparation(job_id,trade,postal_code,task_id) values(j.id,j.trade,j.postal_code,tid);
 insert into audit_log(actor,action,entity_id) values(o,'automation.prepared',j.id);n:=n+1;
 end loop;return n;
end $$;
revoke all on function gewerkora_v2.load_postal_places(),gewerkora_v2.research_geo_refresh(),gewerkora_v2.run_gleif(text),gewerkora_v2.prepare_cases() from public,anon,authenticated,service_role;
create function public.gw_v38_research(p_actor uuid,p_action text,p_data jsonb default '{}') returns jsonb language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare j uuid;l text;q text;tr text;pg int;z text;la float8;lo float8;rad int;ci uuid;f record;
begin
 perform require_owner(p_actor);
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Invalid data';end if;
 if p_action='summary' then return jsonb_build_object('firms',(select count(*) from external_firms),'postcodes',(select count(distinct postal_code) from postal_places),'geocoded',(select count(*) from external_firms where lat is not null),'prepared',(select count(*) from case_preparation),'runs',(select coalesce(jsonb_agg(to_jsonb(x)),'[]') from(select trade,page,outcome,imported,created_at from research_runs order by created_at desc limit 20)x),'trades',(select coalesce(jsonb_agg(trade order by trade),'[]') from research_terms));end if;
 j:=nullif(p_data->>'job_id','')::uuid;
 if j is not null and not exists(select 1 from jobs where id=j and kind in ('request','sos','direct')) then raise exception 'Not a case';end if;
 if p_action='add' then
  if j is null then raise exception 'Case required';end if;
  l:=p_data->>'lei';
  select * into strict f from external_firms where lei=l and last_seen>now()-interval '90 days';
  perform pg_advisory_xact_lock(hashtextextended(j::text||l,0));
  if exists(select 1 from external_candidate_links where job_id=j and lei=l) then return '{"added":false}';end if;
  insert into case_candidates(job_id,name,website,notes,created_by) values(j,left(f.name,160),'https://api.gleif.org/api/v1/lei-records/'||l,'GLEIF CC0 · LEI '||l||' · '||coalesce(f.postal_code,'')||' '||coalesce(f.city,'')||'. Namenshinweis, keine bestätigte Eignung oder Verfügbarkeit.',p_actor) returning id into ci;
  insert into external_candidate_links values(j,l,ci);insert into audit_log(actor,action,entity_id) values(p_actor,'research.add',j);return '{"added":true}';
 end if;
 if p_action not in ('directory','suggestions') then raise exception 'Unknown action';end if;
 q:=lower(left(coalesce(p_data->>'query',''),100));tr:=nullif(p_data->>'trade','');z:=nullif(p_data->>'postal_code','');rad:=greatest(1,least(500,coalesce((p_data->>'radius')::int,100)));pg:=greatest(1,least(10000,coalesce((p_data->>'page')::int,1)));
 if p_action='suggestions' then
  if j is null then raise exception 'Case required';end if;
  select trade,postal_code into tr,z from case_preparation where job_id=j;
  if tr is null then select trade,postal_code into tr,z from test_request_details where job_id=j;end if;
  if tr is null then return jsonb_build_object('items','[]'::jsonb,'total',0,'page',1,'reason','trade_unknown');end if;
 end if;
 if z is not null then
  select avg(lat),avg(lon) into la,lo from postal_places where postal_code=z having max(lat)-min(lat)<0.3 and max(lon)-min(lon)<0.3;
  if la is null then return jsonb_build_object('items','[]'::jsonb,'total',0,'page',pg,'reason','postal_unknown');end if;
 end if;
 return (with matches as(select f.lei,f.name,f.postal_code,f.city,f.source,f.license,f.last_seen,(select jsonb_agg(t.trade order by t.trade) from external_firm_trades t where t.lei=f.lei) trades,case when la is not null and f.lat is not null then round(6371 * acos(least(1.0, greatest(-1.0, sin(radians(la))*sin(radians(f.lat)) + cos(radians(la))*cos(radians(f.lat))*cos(radians(f.lon-lo)))) ))::int end distance_km from external_firms f where f.last_seen>now()-interval '90 days' and (q='' or position(q in lower(f.name||' '||coalesce(f.city,'')||' '||coalesce(f.postal_code,'')))>0) and (tr is null or exists(select 1 from external_firm_trades t where t.lei=f.lei and t.trade=tr))),filtered as(select * from matches where la is null or distance_km<=rad),rows as(select * from filtered order by distance_km nulls last,name,lei limit 40 offset (pg-1)*40) select jsonb_build_object('total',(select count(*) from filtered),'page',pg,'items',coalesce((select jsonb_agg(to_jsonb(x)) from rows x),'[]'),'postal_code',z,'trade',tr,'radius',rad,'prepared',exists(select 1 from case_preparation where job_id=j)));
end $$;
revoke all on function public.gw_v38_research(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.gw_v38_research(uuid,text,jsonb) to service_role;
