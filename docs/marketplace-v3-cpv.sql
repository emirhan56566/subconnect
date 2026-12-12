alter table gewerkora_v2.jobs add column cpv_codes text[] not null default '{}';
create or replace function public.gw_v2_import_ted(p_items jsonb) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare sid uuid; item jsonb; n integer:=0; s integer:=0; jid uuid; codes text[];
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 select id into sid from sources where name='TED' and source_type='information' and enabled and allow_display and not allow_commission;
 if sid is null then raise exception 'TED disabled'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)>100 then raise exception 'Invalid batch';end if;
 for item in select value from jsonb_array_elements(p_items) loop
   if item->>'external_id' is null or item->>'external_id' !~ '^[0-9]{1,9}-[0-9]{4}$' or item->>'deadline' is null or (item->>'deadline')::timestamptz<=now() then s:=s+1;continue;end if;
   jid:=null;
   select coalesce(array_agg(distinct v),'{}'::text[]) into codes from jsonb_array_elements_text(case when jsonb_typeof(item->'cpv_codes')='array' then item->'cpv_codes' else '[]'::jsonb end) v where v ~ '^[0-9]{8}
   insert into jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,cpv_codes)
   values('information',sid,item->>'external_id','https://ted.europa.eu/en/notice/-/detail/'||(item->>'external_id'),left(item->>'title',120),left(item->>'sector',100),left(item->>'region',150),'TED: Original notice / verify submission deadline and conditions at source.',0,(item->>'deadline')::timestamptz,codes)
   on conflict(source_id,external_id) do nothing returning id into jid;
   if jid is null then update jobs set cpv_codes=codes where source_id=sid and external_id=item->>'external_id' and cardinality(codes)>0; s:=s+1;else n:=n+1;insert into audit_log(action,entity_id) values('ted.imported',jid);end if;
 end loop;
 insert into import_runs(source_id,imported,skipped) values(sid,n,s);
 return jsonb_build_object('imported',n,'skipped',s);
end $$;
revoke all on function public.gw_v2_import_ted(jsonb) from public,anon,authenticated;
grant execute on function public.gw_v2_import_ted(jsonb) to service_role;
;
   insert into jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline)
   values('information',sid,item->>'external_id','https://ted.europa.eu/en/notice/-/detail/'||(item->>'external_id'),left(item->>'title',120),left(item->>'sector',100),left(item->>'region',150),'TED: Original notice / verify submission deadline and conditions at source.',0,(item->>'deadline')::timestamptz)
   on conflict(source_id,external_id) do nothing returning id into jid;
   if jid is null then s:=s+1;else n:=n+1;insert into audit_log(action,entity_id) values('ted.imported',jid);end if;
 end loop;
 insert into import_runs(source_id,imported,skipped) values(sid,n,s);
 return jsonb_build_object('imported',n,'skipped',s);
end $$;
revoke all on function public.gw_v2_import_ted(jsonb) from public,anon,authenticated;
grant execute on function public.gw_v2_import_ted(jsonb) to service_role;

create or replace function public.gw_v3_catalog(p_actor uuid default null,p_page integer default 1,p_query text default '',p_sector text default '') returns jsonb
language plpgsql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare paid boolean; total integer; free_n integer; price integer; rows jsonb; page_no integer;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 select free_count,basic_price_cents into free_n,price from catalog_settings where singleton;
 paid:=p_actor is not null and (exists(select 1 from owner_identity where user_id=p_actor)
 or exists(select 1 from basic_entitlements e where e.user_id=p_actor and e.valid_until>now()));
 page_no:=case when paid then greatest(1,least(coalesce(p_page,1),10000)) else 1 end;
 select count(*) into total from jobs j join sources s on s.id=j.source_id where j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission;
 with ranked as (
 select j.id,j.title,j.sector,j.region,j.public_description as description,j.deadline,j.source_url,j.cpv_codes,s.name as source,
 row_number() over(order by j.published_at desc nulls last,j.id) as rn
 from jobs j join sources s on s.id=j.source_id where j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission
 ), allowed as (
 select id,title,sector,region,description,deadline,source_url,source,cpv_codes,rn from ranked
 where (paid or rn<=free_n)
 and (coalesce(p_sector,'')='' or sector=p_sector)
 and (coalesce(p_query,'')='' or position(lower(left(p_query,100)) in lower(title||' '||region||' '||description||' '||array_to_string(cpv_codes,' ')))>0)
 order by rn limit case when paid then 50 else free_n end offset case when paid then (page_no-1)*50 else 0 end
 )
 select coalesce(jsonb_agg(to_jsonb(a)-'rn' order by a.rn),'[]') into rows from allowed a;
 return jsonb_build_object('items',rows,'total',total,'locked',case when paid then 0 else greatest(total-free_n,0) end,'basic',paid,'free_count',free_n,'price_cents',price,'page',page_no,'page_size',case when paid then 50 else free_n end);
end $$;
revoke all on function public.gw_v3_catalog(uuid,integer,text,text) from public,anon,authenticated;
grant execute on function public.gw_v3_catalog(uuid,integer,text,text) to service_role;
