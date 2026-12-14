do $$
declare t uuid; b uuid; n uuid:=gen_random_uuid(); a uuid; z uuid;
begin
 select id into t from gewerkora_v2.sources where name='TED';
 select id into b from gewerkora_v2.sources where name='BKMS';
 begin
 insert into gewerkora_v2.jobs(kind,source_id,external_id,title,sector,region,public_description,fee_bps,deadline,status,published_at,notice_uuid,notice_version)
 values('information',t,'999999994-2026','Synthetic TED','it','DE','test',0,now()+interval '10 days','open',now(),n,1) returning id into a;
 insert into gewerkora_v2.jobs(kind,source_id,external_id,title,sector,region,public_description,fee_bps,deadline,status,published_at,notice_uuid,notice_version)
 values('information',b,n::text||':01','Synthetic BKMS','it','DE','test',0,now()+interval '10 days','open',now(),n,1) returning id into z;
 perform gewerkora_v2.reconcile_open_catalog();
 if not exists(select 1 from gewerkora_v2.jobs where id=a and status='open') or not exists(select 1 from gewerkora_v2.jobs where id=z and status='expired') then raise exception 'cross-source duplicate failure';end if;
 raise sqlstate 'PZ001' using message='rollback test';
 exception when sqlstate 'PZ001' then null;
 end;
end $$;
select 'exact_cross_source_duplicate_test_passed' as result;