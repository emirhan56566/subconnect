create function public.gw_v3_import_bkms(p_items jsonb) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare sid uuid; item jsonb; n integer:=0; s integer:=0; jid uuid; codes text[]; nid uuid; ver integer; dl timestamptz;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 select id into sid from sources where name='BKMS' and source_type='information' and enabled and allow_display and not allow_commission;
 if sid is null then raise exception 'BKMS disabled'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)>100 then raise exception 'Invalid batch';end if;
 for item in select value from jsonb_array_elements(p_items) loop
   if coalesce(item->>'notice_id','') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' or coalesce(item->>'notice_version','') !~ '^[0-9]{2}$' or item->>'deadline' is null or item->>'subtype' is distinct from 'E3' then s:=s+1;continue;end if;
   nid:=(item->>'notice_id')::uuid; ver:=(item->>'notice_version')::integer; dl:=(item->>'deadline')::timestamptz;
   if dl<=now() then s:=s+1;continue;end if;
   jid:=null;
   select coalesce(array_agg(distinct v),'{}'::text[]) into codes from jsonb_array_elements_text(case when jsonb_typeof(item->'cpv_codes')='array' then item->'cpv_codes' else '[]'::jsonb end) v where v ~ '^[0-9]{8}$';
   insert into jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,cpv_codes,notice_uuid,notice_version)
   values('information',sid,nid::text||':'||lpad(ver::text,2,'0'),'https://oeffentlichevergabe.de/ui/de/search/details?noticeId='||nid::text||'&noticeVersion='||lpad(ver::text,2,'0'),left(item->>'title',120),left(item->>'sector',100),left(item->>'region',150),'BKMS / CC0: Originalbekanntmachung und Frist auf der Quellplattform prüfen.',0,dl,codes,nid,ver)
   on conflict(source_id,external_id) do nothing returning id into jid;
   if jid is null then s:=s+1;else n:=n+1;insert into audit_log(action,entity_id) values('bkms.imported',jid);end if;
 end loop;
 insert into import_runs(source_id,imported,skipped) values(sid,n,s);
 return jsonb_build_object('imported',n,'skipped',s);
end $$;
revoke all on function public.gw_v3_import_bkms(jsonb) from public,anon,authenticated;
grant execute on function public.gw_v3_import_bkms(jsonb) to service_role;
create function public.gw_v3_bkms_worker_ok(p_secret text) returns boolean
language sql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
 select length(p_secret)=64 and exists(select 1 from cloud_worker_config where singleton and secret_hash=extensions.digest(p_secret,'sha256'))
 and exists(select 1 from settings where singleton and staging_enabled)
 and exists(select 1 from sources where name='BKMS' and enabled and allow_display and not allow_commission)
$$;
revoke all on function public.gw_v3_bkms_worker_ok(text) from public,anon,authenticated;
grant execute on function public.gw_v3_bkms_worker_ok(text) to service_role;
create function gewerkora_v2.auto_publish_bkms() returns integer
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare n integer;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then return 0;end if;
 update jobs j set status='open',published_at=now() from sources s where j.source_id=s.id and s.name='BKMS' and s.enabled and s.allow_display and not s.allow_commission and j.kind='information' and j.status='pending' and j.fee_bps=0 and j.deadline>now();
 get diagnostics n=row_count;return n;
end $$;
revoke all on function gewerkora_v2.auto_publish_bkms() from public,anon,authenticated,service_role;
