do $$
declare s uuid; n uuid:=gen_random_uuid(); a uuid; b uuid; c uuid; v jsonb;
begin
 select id into s from gewerkora_v2.sources where name='TED';
 begin
 insert into gewerkora_v2.jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,status,published_at,notice_uuid,notice_version)
 values('information',s,'999999991-2026','https://ted.europa.eu/en/notice/-/detail/999999991-2026','Synthetic v1','it','DE','test',0,now()+interval '10 days','open',now(),n,1) returning id into a;
 insert into gewerkora_v2.jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,status,published_at,notice_uuid,notice_version)
 values('information',s,'999999992-2026','https://ted.europa.eu/en/notice/-/detail/999999992-2026','Synthetic v2','it','DE','test',0,now()-interval '1 day','open',now(),n,2) returning id into b;
 insert into gewerkora_v2.jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,status,published_at)
 values('information',s,'999999993-2026','https://ted.europa.eu/en/notice/-/detail/999999993-2026','Synthetic unrelated expired','it','DE','test',0,now()-interval '1 day','open',now()) returning id into c;
 v:=gewerkora_v2.reconcile_open_catalog();
 if (select count(*) from gewerkora_v2.jobs where id in(a,b,c) and status='expired')<>3 then raise exception 'Lifecycle failure';end if;
 if exists(select 1 from jsonb_array_elements(public.gw_v3_catalog()->'items') j where j->>'id' in(a::text,b::text,c::text)) then raise exception 'expired catalog leak';end if;
 raise sqlstate 'PZ001' using message='rollback test';
 exception when sqlstate 'PZ001' then null;
 end;
end $$;
select 'expired_and_superseded_version_hidden; fixture_rollback' as result;