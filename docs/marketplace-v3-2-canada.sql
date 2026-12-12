insert into gewerkora_v2.sources(name,source_type,enabled,allow_display) values('CanadaBuys','information',true,true);
create function public.gw_v32_canada_worker_ok(p_secret text) returns boolean language sql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
 select length(p_secret)=64 and exists(select 1 from cloud_worker_config where singleton and secret_hash=extensions.digest(p_secret,'sha256')) and exists(select 1 from settings where singleton and staging_enabled) and exists(select 1 from sources where name='CanadaBuys' and enabled and allow_display and not allow_commission)
$$;
revoke all on function public.gw_v32_canada_worker_ok(text) from public,anon,authenticated;
grant execute on function public.gw_v32_canada_worker_ok(text) to service_role;
create function public.gw_v32_import_canada(p_items jsonb) returns jsonb language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare sid uuid; n integer;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 select id into sid from sources where name='CanadaBuys' and enabled and allow_display and not allow_commission;
 if sid is null or jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items)>100 then raise exception 'Invalid batch';end if;
 insert into jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,country_codes,location_quality,source_updated_at,status,published_at)
 select 'information',sid,r->>'id',r->>'url',left(r->>'title',120),case when r->>'sector'='construction' then 'construction' else 'other' end,left(coalesce(nullif(r->>'region',''),'Canada'),150),'Contains information licensed under the Open Government Licence – Canada. Source: CanadaBuys / PSPC. Check the original notice.',0,(r->>'deadline')::timestamptz,array['CAN'],'source_country',(r->>'updated')::timestamptz,'open',now()
 from jsonb_array_elements(p_items)r
 where r->>'id' ~ '^[A-Za-z0-9._/-]{1,100}$' and r->>'url' ~ '^https://canadabuys\.canada\.ca/en/tender-opportunities/tender-notice/[A-Za-z0-9._%-]+/?$' and (r->>'deadline')::timestamptz>now() and nullif(btrim(r->>'title'),'') is not null
 on conflict(source_id,external_id) do update set source_url=excluded.source_url,title=excluded.title,region=excluded.region,sector=excluded.sector,deadline=excluded.deadline,source_updated_at=excluded.source_updated_at,status='open' where jobs.source_updated_at<excluded.source_updated_at;
 get diagnostics n=row_count;
 insert into international_runs(source,imported,outcome) values('CanadaBuys',n,'ok');
 return jsonb_build_object('written',n);
end $$;
revoke all on function public.gw_v32_import_canada(jsonb) from public,anon,authenticated;
grant execute on function public.gw_v32_import_canada(jsonb) to service_role;
