-- Staging only: extended city centers, data quality and account tools.
insert into gewerkora_v2.city_centers(country,city,lat,lon) values
('DEU','Saarbrücken',49.2402,6.9969),('DEU','Kaltenkirchen',53.832,9.958),('DEU','Trier',49.75,6.64),('DEU','Neuwied',50.43,7.47),('DEU','Andernach',50.44,7.40),('DEU','Mayen',50.33,7.22),('DEU','Montabaur',50.44,7.83),('DEU','Limburg an der Lahn',50.39,8.06),('DEU','Wiesbaden',50.08,8.24),('DEU','Dortmund',51.51,7.47),('DEU','Essen',51.46,7.01),('DEU','Bremen',53.08,8.80),('DEU','Hannover',52.37,9.74),('DEU','Leipzig',51.34,12.37),('DEU','Dresden',51.05,13.74),('DEU','Nürnberg',49.45,11.08),('DEU','Mannheim',49.49,8.47),('DEU','Karlsruhe',49.01,8.40),('DEU','Aachen',50.78,6.08),
('FRA','Metz',49.12,6.18),('FRA','Pau',43.30,-0.37),('FRA','Cayenne',4.94,-52.33),('FRA','Mezzavia',41.95,8.77),('FRA','Strasbourg',48.58,7.75),('FRA','Lille',50.63,3.06),('FRA','Bordeaux',44.84,-0.58),('FRA','Nice',43.71,7.26),('FRA','Toulouse',43.60,1.44),('FRA','Nantes',47.22,-1.55),
('AUT','Wien',48.21,16.37),('AUT','Graz',47.07,15.44),('AUT','Linz',48.31,14.29),('AUT','Salzburg',47.80,13.04),('AUT','Innsbruck',47.27,11.39),('CHE','Zürich',47.38,8.54),('CHE','Bern',46.95,7.45),('CHE','Basel',47.56,7.59),('CHE','Genève',46.20,6.15),('CHE','Lausanne',46.52,6.63),('NLD','Rotterdam',51.92,4.48),('NLD','Utrecht',52.09,5.12),('NLD','Den Haag',52.08,4.31),('NLD','Eindhoven',51.44,5.48),('GBR','Birmingham',52.48,-1.89),('GBR','Liverpool',53.41,-2.98),('GBR','Leeds',53.80,-1.55),('GBR','Bristol',51.45,-2.59),('SWE','Lerum',57.77,12.27),('BGR','Пловдив',42.14,24.75),('BGR','Монтана',43.41,23.23),('BGR','Хасково',41.93,25.56),('BGR','гр. Смолян',41.58,24.71)
on conflict(country,city) do nothing;
create table gewerkora_v2.favorites(
 user_id uuid not null references auth.users(id) on delete cascade,
 job_id uuid not null references gewerkora_v2.jobs(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(user_id,job_id)
);
alter table gewerkora_v2.favorites enable row level security;
revoke all on gewerkora_v2.favorites from public,anon,authenticated;
grant select,insert,delete on gewerkora_v2.favorites to service_role;
create function public.gw_v34_customer(p_actor uuid,p_action text,p_data jsonb) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare out jsonb; target uuid;
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 if p_action='remove_favorite' then
 delete from favorites where user_id=p_actor and job_id=(p_data->>'id')::uuid;return '{"ok":true}';
 end if;
 if not basic_active(p_actor) then raise exception 'Basic required';end if;
 if p_action='add_favorite' then
 target:=(p_data->>'id')::uuid;
 if not exists(select 1 from jobs j join sources s on s.id=j.source_id where j.id=target and j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission) then raise exception 'Unavailable';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw_fav:'||p_actor,0));
 if (select count(*) from favorites where user_id=p_actor)>=200 then raise exception 'Favorite limit';end if;
 insert into favorites(user_id,job_id) values(p_actor,target) on conflict do nothing;
 return '{"ok":true}';
 end if;
 if p_action='favorites' then
 select coalesce(jsonb_agg(to_jsonb(x)),'[]') into out from (select j.id,j.title,j.region,j.sector,j.public_description description,j.deadline,j.source_url,j.cpv_codes,s.name source from favorites f join jobs j on j.id=f.job_id join sources s on s.id=j.source_id where f.user_id=p_actor and j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission order by f.created_at desc limit 200)x;
 return out;end if;
 if p_action='alert_count' then return jsonb_build_object('unread',(select count(*) from tender_alerts a join jobs j on j.id=a.job_id join sources s on s.id=j.source_id where a.user_id=p_actor and a.read_at is null and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission));end if;
 raise exception 'Unknown action';
end $$;
revoke all on function public.gw_v34_customer(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.gw_v34_customer(uuid,text,jsonb) to service_role;
create function public.gw_v34_cockpit(p_actor uuid) returns jsonb
language plpgsql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
 perform require_owner(p_actor);
 return jsonb_build_object(
 'catalog',(select count(*) from jobs j join sources s on s.id=j.source_id where j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display),
 'with_cpv',(select count(*) from jobs where kind='information' and status='open' and deadline>now() and cardinality(cpv_codes)>0),
 'with_location',(select count(*) from jobs where kind='information' and status='open' and deadline>now() and lat is not null and lon is not null),
 'centers',(select count(*) from city_centers),
 'pending_premium',(select count(*) from jobs where kind in ('direct','request','sos') and status='pending'),
 'pending_sos',(select count(*) from jobs where kind='sos' and status='pending'),
 'pending_companies',(select count(*) from companies where review_status='pending'),
 'pending_awards',(select count(*) from jobs where kind in ('direct','request','sos') and status='selection'),
 'test_basic',(select count(*) from basic_entitlements where origin='staging_test' and valid_until>now()),
 'paid_basic',(select count(*) from basic_entitlements where origin='verified_billing' and valid_until>now()),
 'commission_by_status',(select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select status,currency,count(*) as count,sum(amount_cents) as cents from commissions group by status,currency)x),
 'sources',(select coalesce(jsonb_agg(to_jsonb(x) order by x.name),'[]') from (select s.name,s.enabled,count(j.id) filter(where j.status='open' and j.deadline>now()) as active from sources s left join jobs j on j.source_id=s.id group by s.id,s.name,s.enabled)x),
 'runs',(select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]') from (select source,created_at,outcome,imported from international_runs order by created_at desc limit 15)x),
 'alerts',(select count(*) from tender_alerts),
 'searches',(select count(*) from saved_searches));
end $$;
revoke all on function public.gw_v34_cockpit(uuid) from public,anon,authenticated;
grant execute on function public.gw_v34_cockpit(uuid) to service_role;
grant select on gewerkora_v2.international_runs to service_role;
