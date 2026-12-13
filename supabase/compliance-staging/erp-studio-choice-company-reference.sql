-- Add validated Studio select fields and registered-company references.
CREATE OR REPLACE FUNCTION gewerkora_erp.management_write(p_kind text, p_id uuid, p_expected bigint, p_label text, p_data jsonb, p_test boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); old gewerkora_erp.management_records%rowtype; target uuid:=coalesce(p_id,gen_random_uuid()); v jsonb; dt date; enddt date; tar gewerkora_erp.management_records%rowtype; st text; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>12000 then raise exception 'Test-only guard';end if;
 if p_kind not in ('campaign','membership_tariff','membership','organisation','mail_template','incident','workflow','studio_field','marketing_consent','campaign_metric','membership_charge') then raise exception 'Unsupported module';end if;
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
 elsif p_kind='marketing_consent' then
 if p_label is null or p_label !~ '^TEST-[A-Za-z0-9_-]{1,60}$' or p_data->>'state' is null or p_data->>'state' not in ('granted','withdrawn') or nullif(btrim(p_data->>'evidence'),'') is null or length(p_data->>'evidence')>1000 or (old.id is null and p_data->>'state'<>'granted') or (old.id is not null and old.label<>p_label) then raise exception 'Invalid fictional consent';end if;
 if exists(select 1 from gewerkora_erp.management_latest('marketing_consent') m where m.label=p_label and m.record_id<>target) then raise exception 'Consent already exists';end if;
 v:=jsonb_build_object('state',p_data->>'state','evidence',p_data->>'evidence','recorded_at',now(),'scope','newsletter_test');
 elsif p_kind='campaign_metric' then
 select * into strict tar from gewerkora_erp.management_latest('campaign') where record_id=(p_data->>'campaign_id')::uuid;
 if p_data->>'accepted' is null or p_data->>'opened' is null or p_data->>'clicked' is null or p_data->>'withdrawn' is null or (p_data->>'accepted')::bigint not between 0 and 1000000 or (p_data->>'opened')::bigint not between 0 and (p_data->>'accepted')::bigint or (p_data->>'clicked')::bigint not between 0 and (p_data->>'accepted')::bigint or (p_data->>'withdrawn')::bigint not between 0 and (p_data->>'accepted')::bigint then raise exception 'Invalid synthetic metrics';end if;
 if old.id is not null and old.data->>'campaign_id' is distinct from p_data->>'campaign_id' then raise exception 'Campaign immutable';end if;
 if exists(select 1 from gewerkora_erp.management_latest('campaign_metric') m where m.data->>'campaign_id'=p_data->>'campaign_id' and m.record_id<>target) then raise exception 'Metrics already exist';end if;
 v:=jsonb_build_object('campaign_id',tar.record_id,'campaign_label',tar.label,'accepted',(p_data->>'accepted')::bigint,'opened',(p_data->>'opened')::bigint,'clicked',(p_data->>'clicked')::bigint,'withdrawn',(p_data->>'withdrawn')::bigint);
 elsif p_kind='membership_charge' then
 if old.id is not null or p_data->>'period_index' is null or (p_data->>'period_index')::int not between 0 and 120 then raise exception 'Invalid test billing period';end if;
 select * into strict tar from gewerkora_erp.management_latest('membership') where record_id=(p_data->>'membership_id')::uuid and data->>'state'='test_active';
 dt:=((tar.data->>'start_on')::date+make_interval(months=>(p_data->>'period_index')::int*(case when tar.data->'tariff_snapshot'->>'interval'='year' then 12 else 1 end)))::date;
 if nullif(tar.data->>'end_on','')::date is not null and dt>nullif(tar.data->>'end_on','')::date then raise exception 'Period after membership end';end if;
 if exists(select 1 from gewerkora_erp.management_latest('membership_charge') m where m.data->>'membership_id'=p_data->>'membership_id' and (m.data->>'period_index')::int=(p_data->>'period_index')::int) then raise exception 'Period already recorded';end if;
 v:=jsonb_build_object('membership_id',tar.record_id,'membership_label',tar.label,'membership_revision',tar.id::text,'period_index',(p_data->>'period_index')::int,'due_on',dt,'gross_cents',tar.data->'tariff_snapshot'->>'gross_cents','state','test_forecast');
 elsif p_kind='studio_field' then
 if p_data->>'type' is null or p_data->>'type' not in ('text','number','date','boolean','choice','company') or jsonb_typeof(p_data->'active') is distinct from 'boolean' or (old.id is not null and old.data->>'type' is distinct from p_data->>'type') then raise exception 'Invalid field definition';end if;
 if coalesce(nullif(p_data->>'section',''),'overview') not in ('overview','project','finance','internal') or coalesce(nullif(p_data->>'position','')::int,50) not between 0 and 100 or length(coalesce(p_data->>'help',''))>160 then raise exception 'Invalid field layout';end if;
 v:=jsonb_build_object('type',p_data->>'type','active',p_data->'active','section',coalesce(nullif(p_data->>'section',''),'overview'),'position',coalesce(nullif(p_data->>'position','')::int,50),'help',coalesce(p_data->>'help',''));
 if p_data->>'type'='choice' then
  if length(coalesce(p_data->>'choices',''))>1600 then raise exception 'Choice list too long';end if;
  v:=v||jsonb_build_object('choices',(select coalesce(jsonb_agg(x.val order by x.first_n),'[]'::jsonb) from (select btrim(z.val) val,min(z.n) first_n from regexp_split_to_table(coalesce(p_data->>'choices',''), E'\\r?\\n') with ordinality as z(val,n) where btrim(z.val)<>'' group by btrim(z.val))x));
  if jsonb_array_length(v->'choices') not between 1 and 20 or exists(select 1 from jsonb_array_elements_text(v->'choices') x where length(x)>80) then raise exception 'Invalid choice list';end if;
 end if;
 end if;
 insert into gewerkora_erp.management_records(record_id,kind,actor_id,label,data) values(target,p_kind,auth.uid(),btrim(p_label),v);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'id',target);
end $function$;
CREATE OR REPLACE FUNCTION gewerkora_erp.studio_write(p_job uuid, p_field uuid, p_field_revision bigint, p_expected bigint, p_value text, p_test boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); f gewerkora_erp.management_records%rowtype; rev bigint;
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
 if f.data->>'type'='choice' and not exists(select 1 from jsonb_array_elements_text(f.data->'choices') x where x=p_value) then raise exception 'Invalid selection';end if;
 if f.data->>'type'='company' then
  if p_value !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then raise exception 'Invalid company reference';end if;
  if not exists(select 1 from gewerkora_v2.companies where id=p_value::uuid) then raise exception 'Unknown company reference';end if;
 end if;
 end if;
 insert into gewerkora_erp.studio_values(job_id,field_id,field_revision,actor_id,value) values(p_job,p_field,f.id,auth.uid(),p_value);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;
CREATE OR REPLACE FUNCTION gewerkora_erp.management_read(p_kind text, p_job uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.owner_session(); v jsonb;
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 if p_kind not in ('campaign','membership_tariff','membership','organisation','mail_template','incident','workflow','studio_field','studio_case','studio_company_choices','marketing_consent','campaign_metric','membership_charge') then raise exception 'Unsupported module';end if;
 if p_kind='studio_company_choices' then
 if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Case not found' using errcode='42501';end if;
 v:=(select coalesce(jsonb_agg(to_jsonb(x) order by x.label,x.id),'[]'::jsonb) from (select id,name label from gewerkora_v2.companies order by name,id limit 100)x);
 elsif p_kind='studio_case' then
 if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Case not found' using errcode='42501';end if;
 v:=(select coalesce(jsonb_agg(to_jsonb(x) order by x.label),'[]'::jsonb) from (select f.record_id,f.id::text revision,f.label,f.data,coalesce(s.id,0)::text value_revision,s.value from gewerkora_erp.management_latest('studio_field') f left join lateral(select z.id,z.value from gewerkora_erp.studio_values z where z.job_id=p_job and z.field_id=f.record_id order by z.id desc limit 1)s on true where f.data->>'active'='true' order by f.label limit 30)x);
 else
 v:=(select coalesce(jsonb_agg(to_jsonb(x) order by x.label,x.record_id),'[]'::jsonb) from (select record_id,id::text revision,label,data,created_at from gewerkora_erp.management_latest(p_kind) order by label,record_id limit 100)x);
 end if;
 return jsonb_build_object('locked',false,'test_only',true,'data',v);
end $function$;
