create or replace function public.gw_v2_import_ted(p_items jsonb) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare sid uuid; item jsonb; n integer:=0; s integer:=0; jid uuid; codes text[]; nid uuid; ver integer; countries text[]; city text; quality text;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 select id into sid from sources where name='TED' and source_type='information' and enabled and allow_display and not allow_commission;
 if sid is null then raise exception 'TED disabled'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)>100 then raise exception 'Invalid batch';end if;
 for item in select value from jsonb_array_elements(p_items) loop
   if item->>'external_id' is null or item->>'external_id' !~ '^[0-9]{1,9}-[0-9]{4}$' or item->>'deadline' is null or (item->>'deadline')::timestamptz<=now() then s:=s+1;continue;end if;
   jid:=null;
   nid:=case when item->>'notice_id' ~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then (item->>'notice_id')::uuid end;
   ver:=case when item->>'notice_version' ~ '^[0-9]{1,3}$' then (item->>'notice_version')::integer end;
   select coalesce(array_agg(distinct v),'{}'::text[]) into codes from jsonb_array_elements_text(case when jsonb_typeof(item->'cpv_codes')='array' then item->'cpv_codes' else '[]'::jsonb end) v where v ~ '^[0-9]{8}$';
   select coalesce(array_agg(distinct v),'{}'::text[]) into countries from jsonb_array_elements_text(case when jsonb_typeof(item->'country_codes')='array' then item->'country_codes' else '[]'::jsonb end) v where v ~ '^[A-Z]{3}$';
   quality:=case when item->>'location_quality' in ('performance_reported','country_hint','unknown') then item->>'location_quality' else null end;
   city:=case when quality='performance_reported' and cardinality(countries)=1 then nullif(left(btrim(item->>'performance_city'),150),'') end;
   insert into jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,cpv_codes,notice_uuid,notice_version,country_codes,performance_city,location_quality)
   values('information',sid,item->>'external_id','https://ted.europa.eu/en/notice/-/detail/'||(item->>'external_id'),left(item->>'title',120),left(item->>'sector',100),left(item->>'region',150),'TED: Original notice / verify submission deadline and conditions at source.',0,(item->>'deadline')::timestamptz,codes,nid,ver,countries,city,quality)
   on conflict(source_id,external_id) do nothing returning id into jid;
   if jid is null then update jobs set cpv_codes=case when cardinality(codes)>0 then codes else cpv_codes end,notice_uuid=coalesce(nid,notice_uuid),notice_version=coalesce(ver,notice_version),region=case when quality='performance_reported' then left(item->>'region',150) else region end,country_codes=case when quality='performance_reported' or (cardinality(country_codes)=0 and cardinality(countries)>0) then countries else country_codes end,performance_city=case when quality='performance_reported' then city else performance_city end,location_quality=case when quality='performance_reported' or location_quality is null then quality else location_quality end,lat=case when quality='performance_reported' and performance_city is distinct from city then null else lat end,lon=case when quality='performance_reported' and performance_city is distinct from city then null else lon end where source_id=sid and external_id=item->>'external_id'; s:=s+1;else n:=n+1;insert into audit_log(action,entity_id) values('ted.imported',jid);end if;
 end loop;
 insert into import_runs(source_id,imported,skipped) values(sid,n,s);
 return jsonb_build_object('imported',n,'skipped',s);
end $$;
revoke all on function public.gw_v2_import_ted(jsonb) from public,anon,authenticated;
grant execute on function public.gw_v2_import_ted(jsonb) to service_role;
revoke all on function public.gw_v2_import_ted(jsonb) from public,anon,authenticated;
grant execute on function public.gw_v2_import_ted(jsonb) to service_role;
