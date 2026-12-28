-- Atomic layout editing for the existing Studio field definitions.
create function gewerkora_erp.studio_layout_validate(p_layout jsonb) returns void
language plpgsql stable set search_path=pg_catalog as $gw$
begin
 if jsonb_typeof(p_layout) is distinct from 'array' or jsonb_array_length(p_layout)>30 then raise exception 'Invalid layout';end if;
 if exists(select 1 from jsonb_array_elements(p_layout) x where jsonb_typeof(x) is distinct from 'object' or x->>'id' is null or x->>'revision' is null or x->>'section' is null or x->>'section' not in ('overview','project','finance','internal') or x->>'position' is null or x->>'position' !~ '^[0-9]{1,3}$' or (x->>'position')::int not between 0 and 100) then raise exception 'Invalid field position';end if;
 if (select count(distinct x->>'id') from jsonb_array_elements(p_layout) x)<>jsonb_array_length(p_layout) then raise exception 'Duplicate field';end if;
 if (select count(distinct (x->>'section',(x->>'position')::int)) from jsonb_array_elements(p_layout) x)<>jsonb_array_length(p_layout) then raise exception 'Duplicate position';end if;
end $gw$;
revoke all on function gewerkora_erp.studio_layout_validate(jsonb) from public,anon,authenticated,service_role;

create function gewerkora_erp.studio_layout_write(p_layout jsonb,p_test boolean) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); item record; f gewerkora_erp.management_records%rowtype; n int:=0;
begin
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only guard';end if;
 perform gewerkora_erp.studio_layout_validate(p_layout);
 perform pg_advisory_xact_lock(hashtextextended('gw-management:studio_field',0));
 if (select count(*) from gewerkora_erp.management_latest('studio_field') where data->>'active'='true')<>jsonb_array_length(p_layout) then raise exception 'Layout changed' using errcode='40001';end if;
 for item in select x->>'id' id,x->>'revision' revision,x->>'section' section,(x->>'position')::int position from jsonb_array_elements(p_layout) x order by x->>'id' loop
  select * into f from gewerkora_erp.management_latest('studio_field') where record_id=item.id::uuid and data->>'active'='true';
  if not found or f.id::text is distinct from item.revision then raise exception 'Field changed' using errcode='40001';end if;
  if coalesce(f.data->>'section','overview') is distinct from item.section or coalesce((f.data->>'position')::int,50) is distinct from item.position then
   insert into gewerkora_erp.management_records(record_id,kind,actor_id,label,data) values(f.record_id,'studio_field',auth.uid(),f.label,f.data||jsonb_build_object('section',item.section,'position',item.position));
   n:=n+1;
  end if;
 end loop;
 if n>0 then insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),'erp.studio.layout',auth.uid());end if;
 return jsonb_build_object('recorded',true,'changed',n,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.studio_layout_write(jsonb,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.studio_layout_write(jsonb,boolean) to authenticated;
create function public.gw_erp_studio_layout_write(p_layout jsonb,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.studio_layout_write(p_layout,p_test) $gw$;
revoke all on function public.gw_erp_studio_layout_write(jsonb,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_studio_layout_write(jsonb,boolean) to authenticated;
