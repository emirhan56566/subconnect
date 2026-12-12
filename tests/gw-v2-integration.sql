\set ON_ERROR_STOP on
-- Run only against a disposable PostgreSQL service, never a production DB.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;
create schema auth;
create table auth.users(id uuid primary key);
grant usage on schema auth to service_role;
grant select on auth.users to service_role;
create table public.sc_requests(
 id uuid primary key, created_at timestamptz not null default now(), kind text not null,
 payload jsonb not null, status text not null default 'Neu', commission numeric not null default 0,
 legal_hold boolean not null default false, is_test boolean not null default false
);
\ir ../docs/marketplace-v2-schema-draft.sql
\ir ../docs/marketplace-v2-server-extension.sql
\ir ../docs/marketplace-v2-legacy-bridge.sql
insert into auth.users values ('00000000-0000-4000-8000-000000000001'),('00000000-0000-4000-8000-000000000002'),('00000000-0000-4000-8000-000000000003'),('00000000-0000-4000-8000-000000000004');
insert into gewerkora_v2.owner_identity(user_id) values ('00000000-0000-4000-8000-000000000001');
update gewerkora_v2.settings set staging_enabled=true;
update gewerkora_v2.sources set enabled=true,allow_display=true where name='TED';
insert into public.sc_requests(id,kind,payload,is_test) values
 ('10000000-0000-4000-8000-000000000001','sos','{"name":"Fictional SOS","phone":"0000000000","trade":"Gebäudereinigung","description":"Private test description","privacy":"yes"}',true),
 ('10000000-0000-4000-8000-000000000002','project','{"name":"Do not copy","email":"private@example.invalid","privacy":"yes"}',false);
set role service_role;
do $$
declare
 o uuid:='00000000-0000-4000-8000-000000000001';
 b uuid:='00000000-0000-4000-8000-000000000002';
 s uuid:='00000000-0000-4000-8000-000000000003';
 x uuid:='00000000-0000-4000-8000-000000000004';
 bc uuid; sc uuid; xc uuid; j uuid; f uuid; l uuid; v jsonb; blocked boolean;
begin
 bc:=(public.gw_v2_dispatch(b,'register','{"name":"Buyer","sector":"cleaning","region":"Koblenz","email":"buyer@example.invalid"}')->>'id')::uuid;
 sc:=(public.gw_v2_dispatch(s,'register','{"name":"Supplier","sector":"cleaning","region":"Koblenz","email":"supplier@example.invalid"}')->>'id')::uuid;
 xc:=(public.gw_v2_dispatch(x,'register','{"name":"Other","sector":"transport","region":"Berlin","email":"other@example.invalid"}')->>'id')::uuid;
 blocked:=false;begin perform public.gw_v2_dispatch(b,'approve_company',jsonb_build_object('id',bc)); exception when others then blocked:=true;end;if not blocked then raise exception 'self approval accepted';end if;
 perform public.gw_v2_dispatch(o,'approve_company',jsonb_build_object('id',bc));
 perform public.gw_v2_dispatch(o,'approve_company',jsonb_build_object('id',sc));
 perform public.gw_v2_dispatch(o,'approve_company',jsonb_build_object('id',xc));
 j:=(public.gw_v2_dispatch(b,'submit','{"title":"Test","sector":"cleaning","region":"Koblenz","description":"Fictional","budget_cents":500000}')->>'id')::uuid;
 if jsonb_array_length(public.gw_v2_public_jobs())<>0 then raise exception 'pending leaked';end if;
 perform public.gw_v2_dispatch(o,'publish',jsonb_build_object('id',j,'fee_bps',500));
 if jsonb_array_length(public.gw_v2_public_jobs())<>1 then raise exception 'published missing';end if;
 if jsonb_array_length(public.gw_v2_dispatch(s,'notifications','{}'))<>1 then raise exception 'match missing';end if;
 if jsonb_array_length(public.gw_v2_dispatch(x,'notifications','{}'))<>0 then raise exception 'wrong match';end if;
 f:=(public.gw_v2_dispatch(s,'offer',jsonb_build_object('id',j,'amount_cents',500000,'description','Offer','terms_version','STAGING-v1','accept',true))->>'id')::uuid;
 if jsonb_array_length(public.gw_v2_dispatch(x,'detail',jsonb_build_object('id',j))->'offers')<>0 then raise exception 'offer leaked';end if;
 perform public.gw_v2_dispatch(s,'send_message',jsonb_build_object('id',j,'body','Fictional private message'));
 if jsonb_array_length(public.gw_v2_dispatch(o,'notifications','{}'))<>1 then raise exception 'owner notification missing';end if;
 blocked:=false;begin perform public.gw_v2_dispatch(x,'messages',jsonb_build_object('id',j));exception when others then blocked:=true;end;if not blocked then raise exception 'message leaked';end if;
 perform public.gw_v2_dispatch(b,'select',jsonb_build_object('id',j,'offer_id',f,'evidence','test selection'));
 perform public.gw_v2_dispatch(o,'approve_award',jsonb_build_object('id',j));
 perform public.gw_v2_dispatch(b,'confirm',jsonb_build_object('id',j,'side','buyer','evidence','test buyer'));
 perform public.gw_v2_dispatch(s,'confirm',jsonb_build_object('id',j,'side','supplier','evidence','test supplier'));
 v:=public.gw_v2_dispatch(s,'detail',jsonb_build_object('id',j));
 if (v->'commission'->>'amount_cents')::int<>25000 then raise exception 'fee incorrect';end if;
 blocked:=false;begin perform public.gw_v2_dispatch(o,'release',jsonb_build_object('id',j));exception when others then blocked:=true;end;if not blocked then raise exception 'unpaid release accepted';end if;
 if v->>'contact' is not null then raise exception 'contact leaked';end if;
 v:=public.gw_v2_import_ted(jsonb_build_array(jsonb_build_object('external_id','123456-2026','title','Fixture','sector','it','region','EU','deadline',now()+interval '10 days')));
 if (v->>'imported')::int<>1 then raise exception 'TED import failed';end if;
 v:=public.gw_v2_import_ted(jsonb_build_array(jsonb_build_object('external_id','123456-2026','title','Fixture','sector','it','region','EU','deadline',now()+interval '10 days')));
 if (v->>'imported')::int<>0 then raise exception 'TED duplicate';end if;
 v:=public.gw_v2_sync_legacy();if (v->>'imported')::int<>1 then raise exception 'legacy filter failed';end if;
 v:=public.gw_v2_sync_legacy();if (v->>'imported')::int<>0 then raise exception 'legacy duplicate';end if;
 select job_id into l from gewerkora_v2.legacy_links where legacy_id='10000000-0000-4000-8000-000000000001';
 if l is null then raise exception 'legacy link missing';end if;
 blocked:=false;begin perform public.gw_v2_dispatch(o,'publish',jsonb_build_object('id',l,'fee_bps',1000));exception when others then blocked:=true;end;if not blocked then raise exception 'legacy published without review';end if;
 perform public.gw_v2_review_legacy(o,l,'Reviewed test SOS','cleaning','Koblenz','Approved fictional description',null);
 perform public.gw_v2_dispatch(o,'publish',jsonb_build_object('id',l,'fee_bps',1000));
 if exists(select 1 from gewerkora_v2.jobs where id=l and public_description like '%Private test description%') then raise exception 'private legacy text leaked';end if;
 raise notice 'SQL integration fixtures passed';
end $$;
reset role;
do $$ begin
 if has_function_privilege('anon','public.gw_v2_dispatch(uuid,text,jsonb)','EXECUTE') or has_function_privilege('authenticated','public.gw_v2_dispatch(uuid,text,jsonb)','EXECUTE') then raise exception 'Browser RPC permission leak';end if;
 if has_schema_privilege('authenticated','gewerkora_v2','USAGE') then raise exception 'Private schema exposed';end if;
end $$;
