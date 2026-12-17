do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); s uuid; j uuid; ext text; marker text:='gw-free-alert-'||gen_random_uuid(); n int;
begin
 begin
  insert into auth.users(id,email,email_confirmed_at,is_anonymous) values(a,'gw-alert-'||a||'@example.invalid',now(),false),(b,'gw-alert-'||b||'@example.invalid',now(),false);
  insert into gewerkora_v2.cloud_testers(user_id) values(a),(b);
  select id into strict s from gewerkora_v2.sources where name='TED' and enabled and allow_display and not allow_commission;
  perform public.gw_v32_account(a,'save_search',jsonb_build_object('name','Synthetic alert check','filters',jsonb_build_object('query',marker)));
  ext:=(900000000+floor(random()*99999999)::int)::text||'-2026';
  insert into gewerkora_v2.jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,status,published_at,cpv_codes,country_codes,performance_city,lat,lon,location_quality)
  values('information',s,ext,'https://ted.europa.eu/en/notice/-/detail/'||ext,marker,'construction','Koblenz','Synthetic fixture',0,now()+interval '10 days','open',clock_timestamp()+interval '1 second',array['45310000'],array['DEU'],'Koblenz',50.3569,7.5889,'performance_city') returning id into j;
  n:=gewerkora_v2.generate_tender_alerts();
  if not exists(select 1 from gewerkora_v2.tender_alerts where user_id=a and job_id=j) then raise exception 'Missing alert without subscription';end if;
  perform gewerkora_v2.generate_tender_alerts();
  if (select count(*) from gewerkora_v2.tender_alerts where user_id=a and job_id=j)<>1 then raise exception 'Duplicate alert';end if;
  set local role service_role;
  if jsonb_array_length(public.gw_v32_account(a,'tender_alerts','{}'))<>1 or jsonb_array_length(public.gw_v32_account(b,'tender_alerts','{}'))<>0 then raise exception 'Alert privacy or free access failed';end if;
  reset role;
  raise sqlstate 'PZ001' using message='rollback fixture';
 exception when sqlstate 'PZ001' then null;
 end;
end $$;
select 'free automatic internal alerts, deduplication and private isolation passed; rolled back' as result;