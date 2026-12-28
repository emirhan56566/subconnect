\set ON_ERROR_STOP on
-- Run only after gw-v2-integration.sql in disposable PostgreSQL CI.
\ir ../docs/marketplace-v3-catalog.sql
\ir ../docs/marketplace-v3-cpv.sql
insert into gewerkora_v2.jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,status,published_at)
select 'information',s.id,(800000+g)::text||'-2026','https://ted.europa.eu/en/notice/-/detail/'||(800000+g)::text||'-2026',
'Fixture '||g,'it','DE','Synthetic notice',0,now()+interval '30 days','open',now()-g*interval '1 second'
from gewerkora_v2.sources s cross join generate_series(1,12) g where s.name='TED';
insert into gewerkora_v2.basic_entitlements(user_id,valid_until,origin)
values('00000000-0000-4000-8000-000000000003',now()+interval '1 day','staging_test'),
('00000000-0000-4000-8000-000000000004',now()-interval '1 day','staging_test');
set role service_role;
do $$
declare f jsonb; p jsonb; ex jsonb; hidden uuid;
begin
 f:=public.gw_v3_catalog(null,1,'','');
 p:=public.gw_v3_catalog('00000000-0000-4000-8000-000000000003',1,'','');
 ex:=public.gw_v3_catalog('00000000-0000-4000-8000-000000000004',1,'','');
 if jsonb_array_length(f->'items')<>10 or (f->>'locked')::int<2 then raise exception 'free limit';end if;
 if jsonb_array_length(p->'items')<12 or p->>'basic'<>'true' then raise exception 'basic entitlement';end if;
 if jsonb_array_length(ex->'items')<>10 or ex->>'basic'<>'false' then raise exception 'expired entitlement';end if;
 if jsonb_array_length(public.gw_v3_catalog(null,2,'Fixture 12','')->'items')<>0 then raise exception 'filter/page bypass';end if;
 select id into hidden from gewerkora_v2.jobs where title='Fixture 12';
 if exists(select 1 from gewerkora_v2.public_jobs() where id=hidden) then raise exception 'legacy bypass';end if;
 if jsonb_array_length(public.gw_v3_catalog('00000000-0000-4000-8000-000000000001',1,'','')->'items')<12 then raise exception 'owner full catalog';end if;
 raise notice 'V3 free, Basic, expired, owner, filtering and old projection passed';
end $$;
reset role;
do $$ begin
 if has_function_privilege('authenticated','public.gw_v3_catalog(uuid,integer,text,text)','EXECUTE') then raise exception 'direct RPC leak';end if;
 if has_table_privilege('authenticated','gewerkora_v2.basic_entitlements','INSERT') then raise exception 'self activation';end if;
end $$;
