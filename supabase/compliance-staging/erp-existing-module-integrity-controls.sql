-- Integrity improvements for the existing modules, without enabling external processing.
create function gewerkora_erp.validate_studio_value(p_definition jsonb,p_value text) returns void
language plpgsql stable set search_path=pg_catalog as $gw$
begin
 if p_value is null or length(p_value)>500 then raise exception 'Invalid field value';end if;
 if p_value<>'' then
 if p_definition->>'type'='number' and p_value !~ '^-?[0-9]{1,12}([.][0-9]{1,6})?$' then raise exception 'Invalid number';end if;
 if p_definition->>'type'='date' then if p_value !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'Invalid date';end if;perform p_value::date;end if;
 if p_definition->>'type'='boolean' and p_value not in ('true','false') then raise exception 'Invalid boolean';end if;
 if p_definition->>'type'='choice' and not exists(select 1 from jsonb_array_elements_text(p_definition->'choices') x where x=p_value) then raise exception 'Invalid selection';end if;
 if p_definition->>'type'='company' then
  if p_value !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then raise exception 'Invalid company reference';end if;
  if not exists(select 1 from gewerkora_v2.companies where id=p_value::uuid) then raise exception 'Unknown company reference';end if;
 end if;
 end if;

end $gw$;
revoke all on function gewerkora_erp.validate_studio_value(jsonb,text) from public,anon,authenticated,service_role;

create function gewerkora_erp.guard_studio_value_revision() returns trigger
language plpgsql security definer set search_path=pg_catalog as $gw$
declare f gewerkora_erp.management_records%rowtype;
begin
 select * into strict f from gewerkora_erp.management_latest('studio_field') where record_id=new.field_id and data->>'active'='true';
 if f.id is distinct from new.field_revision then raise exception 'Field changed' using errcode='23514';end if;
 perform gewerkora_erp.validate_studio_value(f.data,new.value);
 return new;
end $gw$;
revoke all on function gewerkora_erp.guard_studio_value_revision() from public,anon,authenticated,service_role;
create trigger gw_studio_value_revision before insert on gewerkora_erp.studio_values for each row execute function gewerkora_erp.guard_studio_value_revision();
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
 perform gewerkora_erp.validate_studio_value(f.data,p_value);
 insert into gewerkora_erp.studio_values(job_id,field_id,field_revision,actor_id,value) values(p_job,p_field,f.id,auth.uid(),p_value);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;

-- These records have no mutable versions after creation.
create unique index gw_membership_charge_period_once on gewerkora_erp.management_records ((data->>'membership_id'),((data->>'period_index')::int)) where kind='membership_charge';
alter table gewerkora_erp.management_records add constraint gw_membership_charge_fields check(kind<>'membership_charge' or (data->>'membership_id' is not null and data->>'period_index' is not null and (data->>'period_index')::int between 0 and 120 and data->>'due_on' is not null and data->>'gross_cents' is not null and (data->>'gross_cents')::bigint>=0 and data->>'state'='test_forecast'));
alter table gewerkora_erp.tenant_registry add constraint gw_tenant_owner_pair unique(tenant_id,owner_id);
alter table gewerkora_erp.tenant_entries add constraint gw_tenant_entry_owner foreign key(tenant_id,actor_id) references gewerkora_erp.tenant_registry(tenant_id,owner_id);
alter table gewerkora_erp.tenant_session_context add constraint gw_tenant_session_owner foreign key(tenant_id,actor_id) references gewerkora_erp.tenant_registry(tenant_id,owner_id);

-- Read-only current fictional audience, shared by marketing counters and preview.
create function gewerkora_erp.marketing_test_audience() returns jsonb
language sql stable set search_path=pg_catalog as $gw$
select jsonb_build_object('eligible',count(*) filter(where data->>'state'='granted'),'withdrawn',count(*) filter(where data->>'state'='withdrawn'),
 'participants',coalesce(jsonb_agg(jsonb_build_object('label',label,'revision',id::text,'state',data->>'state') order by label) filter(where data->>'state'='granted'),'[]'::jsonb))
from gewerkora_erp.management_latest('marketing_consent')
$gw$;
revoke all on function gewerkora_erp.marketing_test_audience() from public,anon,authenticated,service_role;
create function gewerkora_erp.marketing_test_audience_read() returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 return jsonb_build_object('test_only',true,'data',gewerkora_erp.marketing_test_audience(),'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.marketing_test_audience_read() from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.marketing_test_audience_read() to authenticated;
create function public.gw_erp_marketing_test_audience_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.marketing_test_audience_read() $gw$;
revoke all on function public.gw_erp_marketing_test_audience_read() from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_marketing_test_audience_read() to authenticated;
