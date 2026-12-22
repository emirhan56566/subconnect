-- Isolated versioned management workspaces; no external delivery, real contracts or tenant switching.
create table gewerkora_erp.management_records(
 id bigint generated always as identity primary key,
 record_id uuid not null, kind text not null check(kind in ('campaign','membership_tariff','membership','organisation','mail_template','incident','workflow','studio_field')),
 actor_id uuid not null references auth.users(id), label text not null check(length(btrim(label)) between 2 and 160),
 data jsonb not null check(jsonb_typeof(data)='object' and length(data::text)<=12000),
 created_at timestamptz not null default now()
);
create index management_latest on gewerkora_erp.management_records(kind,record_id,id desc);
create table gewerkora_erp.studio_values(
 id bigint generated always as identity primary key,job_id uuid not null references gewerkora_v2.jobs(id),
 field_id uuid not null,field_revision bigint not null references gewerkora_erp.management_records(id),
 actor_id uuid not null references auth.users(id),value text not null check(length(value)<=500),created_at timestamptz not null default now()
);
create index studio_value_latest on gewerkora_erp.studio_values(job_id,field_id,id desc);
do $gw$ declare t text;begin
 foreach t in array array['management_records','studio_values'] loop
 execute format('alter table gewerkora_erp.%I enable row level security',t);
 execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated,service_role',t);
 execute format('create trigger immutable_management_history before update or delete on gewerkora_erp.%I for each row execute function gewerkora_admin_security.reject_mutation()',t);
 end loop;
end $gw$;
revoke all on all sequences in schema gewerkora_erp from public,anon,authenticated,service_role;
create function gewerkora_erp.management_latest(p_kind text) returns setof gewerkora_erp.management_records language sql stable security invoker set search_path=pg_catalog as $gw$
select distinct on (record_id) * from gewerkora_erp.management_records where kind=p_kind order by record_id,id desc
$gw$;
create function gewerkora_erp.management_read(p_kind text,p_job uuid default null) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); v jsonb;
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 if p_kind not in ('campaign','membership_tariff','membership','organisation','mail_template','incident','workflow','studio_field','studio_case') then raise exception 'Unsupported module';end if;
 if p_kind='studio_case' then
 if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Case not found' using errcode='42501';end if;
 v:=(select coalesce(jsonb_agg(to_jsonb(x) order by x.label),'[]'::jsonb) from (select f.record_id,f.id::text revision,f.label,f.data,coalesce(s.id,0)::text value_revision,s.value from gewerkora_erp.management_latest('studio_field') f left join lateral(select z.id,z.value from gewerkora_erp.studio_values z where z.job_id=p_job and z.field_id=f.record_id order by z.id desc limit 1)s on true where f.data->>'active'='true' order by f.label limit 30)x);
 else
 v:=(select coalesce(jsonb_agg(to_jsonb(x) order by x.label,x.record_id),'[]'::jsonb) from (select record_id,id::text revision,label,data,created_at from gewerkora_erp.management_latest(p_kind) order by label,record_id limit 100)x);
 end if;
 return jsonb_build_object('locked',false,'test_only',true,'data',v);
end $gw$;
create function gewerkora_erp.management_write(p_kind text,p_id uuid,p_expected bigint,p_label text,p_data jsonb,p_test boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); old gewerkora_erp.management_records%rowtype; target uuid:=coalesce(p_id,gen_random_uuid()); v jsonb; dt date; enddt date; tar gewerkora_erp.management_records%rowtype; st text; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>12000 then raise exception 'Test-only guard';end if;
 if p_kind not in ('campaign','membership_tariff','membership','organisation','mail_template','incident','workflow','studio_field') then raise exception 'Unsupported module';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-management:'||p_kind,0));
 select * into old from gewerkora_erp.management_records where record_id=target order by id desc limit 1;
 if coalesce(old.id,0) is distinct from p_expected or (p_id is not null and old.id is null) or (old.id is not null and old.kind<>p_kind) then raise exception 'Record changed' using errcode='40001';end if;
 if old.id is null and (select count(*) from gewerkora_erp.management_latest(p_kind))>=(case when p_kind='studio_field' then 30 else 100 end) then raise exception 'Module record limit';end if;
 if p_kind='campaign' then
 st:=p_data->>'state';dt:=(p_data->>'start_on')::date;enddt:=(p_data->>'end_on')::date;
 if st is null or st not in ('draft','planned','completed','cancelled') or p_data->>'channel' is null or p_data->>'channel' not in ('newsletter','website','social','reactivation') or dt is null or enddt is null or enddt<dt or (p_data->>'budget_cents') is null or (p_data->>'budget_cents')::bigint not between 0 and 100000000 or nullif(btrim(p_data->>'goal'),'') is null or length(p_data->>'goal')>2000 then raise exception 'Invalid campaign';end if;
 v:=jsonb_build_object('state',st,'channel',p_data->>'channel','start_on',dt,'end_on',enddt,'budget_cents',(p_data->>'budget_cents')::bigint::text,'goal',p_data->>'goal');
 elsif p_kind='membership_tariff' then
 if p_data->>'audience' is null or p_data->>'audience' not in ('customer','supplier','both') or p_data->>'interval' is null or p_data->>'interval' not in ('month','year') or (p_data->>'gross_cents') is null or (p_data->>'gross_cents')::bigint not between 0 and 100000000 or nullif(btrim(p_data->>'scope'),'') is null or length(p_data->>'scope')>2000 or jsonb_typeof(p_data->'active') is distinct from 'boolean' then raise exception 'Invalid test tariff';end if;
 v:=jsonb_build_object('audience',p_data->>'audience','interval',p_data->>'interval','gross_cents',(p_data->>'gross_cents')::bigint::text,'scope',p_data->>'scope','active',p_data->'active');
 elsif p_kind='membership' then
 st:=p_data->>'state';dt:=(p_data->>'start_on')::date;enddt:=nullif(p_data->>'end_on','')::date;
 if p_label is null or p_label !~ '^TEST-[A-Za-z0-9_-]{1,60}$' or st is null or st not in ('draft','test_active','cancelled','ended') or dt is null or (enddt is not null and enddt<dt) or (st in ('cancelled','ended') and enddt is null) then raise exception 'Invalid fictional membership';end if;
 if old.id is null then
 select * into strict tar from gewerkora_erp.management_latest('membership_tariff') where record_id=(p_data->>'tariff_id')::uuid and data->>'active'='true';
 if st<>'draft' then raise exception 'Create draft first';end if;
 v:=jsonb_build_object('tariff_id',tar.record_id,'tariff_revision',tar.id::text,'tariff_label',tar.label,'tariff_snapshot',tar.data,'state',st,'start_on',dt,'end_on',enddt);
 else
 if p_label<>old.label or dt is distinct from (old.data->>'start_on')::date or (p_data->>'tariff_id')::uuid is distinct from (old.data->>'tariff_id')::uuid or not ((old.data->>'state'='draft' and st in ('draft','test_active','cancelled')) or (old.data->>'state'='test_active' and st in ('test_active','cancelled','ended')) or (old.data->>'state'=st and st in ('cancelled','ended') and enddt is not distinct from (old.data->>'end_on')::date)) then raise exception 'Invalid membership transition';end if;
 v:=old.data||jsonb_build_object('state',st,'end_on',enddt);
 end if;
 elsif p_kind='organisation' then
 if p_label is null or p_label !~ '^TEST-' or p_data->>'country' is null or p_data->>'country' not in ('DE','AT','FR','OTHER') or nullif(btrim(p_data->>'note'),'') is null or length(p_data->>'note')>1000 then raise exception 'Fictional organisation required';end if;
 v:=jsonb_build_object('country',p_data->>'country','note',p_data->>'note');
 elsif p_kind='mail_template' then
 if p_data->>'category' is null or p_data->>'category' not in ('intake','followup','support','newsletter','reactivation') or nullif(btrim(p_data->>'subject'),'') is null or length(p_data->>'subject')>180 or (p_data->>'subject')~'[[:cntrl:]]' or nullif(btrim(p_data->>'body'),'') is null or length(p_data->>'body')>5000 then raise exception 'Invalid template';end if;
 v:=jsonb_build_object('category',p_data->>'category','subject',p_data->>'subject','body',p_data->>'body');
 elsif p_kind='incident' then
 if p_data->>'state' is null or p_data->>'state' not in ('open','review','resolved') or p_data->>'severity' is null or p_data->>'severity' not in ('low','medium','high','critical') or nullif(btrim(p_data->>'note'),'') is null or length(p_data->>'note')>2000 then raise exception 'Invalid incident';end if;
 v:=jsonb_build_object('state',p_data->>'state','severity',p_data->>'severity','note',p_data->>'note');
 elsif p_kind='workflow' then
 if p_data->>'trigger' is null or p_data->>'trigger' not in ('new_case','urgent','followup','support') or nullif(btrim(p_data->>'step1'),'') is null or length(p_data->>'step1')>160 or nullif(btrim(p_data->>'step2'),'') is null or length(p_data->>'step2')>160 or nullif(btrim(p_data->>'step3'),'') is null or length(p_data->>'step3')>160 then raise exception 'Invalid workflow';end if;
 v:=jsonb_build_object('trigger',p_data->>'trigger','step1',p_data->>'step1','step2',p_data->>'step2','step3',p_data->>'step3');
 elsif p_kind='studio_field' then
 if p_data->>'type' is null or p_data->>'type' not in ('text','number','date','boolean') or jsonb_typeof(p_data->'active') is distinct from 'boolean' or (old.id is not null and old.data->>'type' is distinct from p_data->>'type') then raise exception 'Invalid field definition';end if;
 v:=jsonb_build_object('type',p_data->>'type','active',p_data->'active');
 end if;
 insert into gewerkora_erp.management_records(record_id,kind,actor_id,label,data) values(target,p_kind,auth.uid(),btrim(p_label),v);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'id',target);
end $gw$;
create function gewerkora_erp.studio_write(p_job uuid,p_field uuid,p_field_revision bigint,p_expected bigint,p_value text,p_test boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); f gewerkora_erp.management_records%rowtype; rev bigint;
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or p_value is null or length(p_value)>500 then raise exception 'Test-only guard';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-management:studio_field',0));
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case not found';end if;
 select * into strict f from gewerkora_erp.management_latest('studio_field') where record_id=p_field and data->>'active'='true';
 if f.id is distinct from p_field_revision then raise exception 'Field changed' using errcode='40001';end if;
 select coalesce(max(id),0) into rev from gewerkora_erp.studio_values where job_id=p_job and field_id=p_field;
 if rev is distinct from p_expected then raise exception 'Value changed' using errcode='40001';end if;
 if p_value<>'' then
 if f.data->>'type'='number' and p_value !~ '^-?[0-9]{1,12}([.][0-9]{1,6})?$' then raise exception 'Invalid number';end if;
 if f.data->>'type'='date' then if p_value !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'Invalid date';end if;perform p_value::date;end if;
 if f.data->>'type'='boolean' and p_value not in ('true','false') then raise exception 'Invalid boolean';end if;
 end if;
 insert into gewerkora_erp.studio_values(job_id,field_id,field_revision,actor_id,value) values(p_job,p_field,f.id,auth.uid(),p_value);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.management_latest(text),gewerkora_erp.management_read(text,uuid),gewerkora_erp.management_write(text,uuid,bigint,text,jsonb,boolean),gewerkora_erp.studio_write(uuid,uuid,bigint,bigint,text,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.management_read(text,uuid),gewerkora_erp.management_write(text,uuid,bigint,text,jsonb,boolean),gewerkora_erp.studio_write(uuid,uuid,bigint,bigint,text,boolean) to authenticated;
create function public.gw_erp_management_read(p_kind text,p_job uuid default null) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.management_read(p_kind,p_job) $gw$;
create function public.gw_erp_management_write(p_kind text,p_id uuid,p_expected bigint,p_label text,p_data jsonb,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.management_write(p_kind,p_id,p_expected,p_label,p_data,p_test) $gw$;
create function public.gw_erp_studio_write(p_job uuid,p_field uuid,p_field_revision bigint,p_expected bigint,p_value text,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.studio_write(p_job,p_field,p_field_revision,p_expected,p_value,p_test) $gw$;
revoke all on function public.gw_erp_management_read(text,uuid),public.gw_erp_management_write(text,uuid,bigint,text,jsonb,boolean),public.gw_erp_studio_write(uuid,uuid,bigint,bigint,text,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_management_read(text,uuid),public.gw_erp_management_write(text,uuid,bigint,text,jsonb,boolean),public.gw_erp_studio_write(uuid,uuid,bigint,bigint,text,boolean) to authenticated;
