alter table gewerkora_v2.jobs add column notice_uuid uuid, add column notice_version integer;
create index gw_notice_uuid on gewerkora_v2.jobs(notice_uuid,notice_version) where notice_uuid is not null;
create table gewerkora_v2.ted_cursor(singleton boolean primary key default true check(singleton), next_page integer not null default 1 check(next_page between 1 and 150));
insert into gewerkora_v2.ted_cursor default values;
alter table gewerkora_v2.ted_cursor enable row level security;
revoke all on gewerkora_v2.ted_cursor from public,anon,authenticated;
create or replace function public.gw_v2_import_ted(p_items jsonb) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare sid uuid; item jsonb; n integer:=0; s integer:=0; jid uuid; codes text[]; nid uuid; ver integer;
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
   insert into jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,cpv_codes,notice_uuid,notice_version)
   values('information',sid,item->>'external_id','https://ted.europa.eu/en/notice/-/detail/'||(item->>'external_id'),left(item->>'title',120),left(item->>'sector',100),left(item->>'region',150),'TED: Original notice / verify submission deadline and conditions at source.',0,(item->>'deadline')::timestamptz,codes,nid,ver)
   on conflict(source_id,external_id) do nothing returning id into jid;
   if jid is null then update jobs set cpv_codes=case when cardinality(codes)>0 then codes else cpv_codes end,notice_uuid=coalesce(nid,notice_uuid),notice_version=coalesce(ver,notice_version) where source_id=sid and external_id=item->>'external_id'; s:=s+1;else n:=n+1;insert into audit_log(action,entity_id) values('ted.imported',jid);end if;
 end loop;
 insert into import_runs(source_id,imported,skipped) values(sid,n,s);
 return jsonb_build_object('imported',n,'skipped',s);
end $$;
revoke all on function public.gw_v2_import_ted(jsonb) from public,anon,authenticated;
grant execute on function public.gw_v2_import_ted(jsonb) to service_role;

-- Hide exact duplicate notices, not merely similar titles. Prefer newest known version,
-- then TED for identical version. Never affect Premium. No destructive deletes.
create function gewerkora_v2.reconcile_open_catalog() returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare e integer; d integer;
begin
 update jobs set status='expired' where kind='information' and status='open' and deadline<=now();
 get diagnostics e=row_count;
 with ranked as (
 select j.id,row_number() over(partition by notice_uuid order by notice_version desc nulls last,(s.name='TED') desc,j.published_at desc nulls last,j.id) rn
 from jobs j join sources s on s.id=j.source_id where j.kind='information' and j.status='open' and j.notice_uuid is not null and s.enabled and s.allow_display)
 update jobs j set status='expired' from ranked r where j.id=r.id and r.rn>1;
 get diagnostics d=row_count;
 return jsonb_build_object('expired',e,'duplicate_versions_hidden',d);
end $$;
revoke all on function gewerkora_v2.reconcile_open_catalog() from public,anon,authenticated,service_role;
