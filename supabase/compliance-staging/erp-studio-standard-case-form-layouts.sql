-- Configure the order of existing standard case forms, preserving all required fields.
create table gewerkora_erp.studio_standard_layouts(
 id bigint generated always as identity primary key,
 form_key text not null check(form_key in ('fee_plan','payment','collection','entry')),
 field_order jsonb not null,
 actor_id uuid not null references auth.users(id),
 created_at timestamptz not null default now()
);
alter table gewerkora_erp.studio_standard_layouts enable row level security;
revoke all on gewerkora_erp.studio_standard_layouts from public,anon,authenticated,service_role;
create index gw_studio_standard_latest on gewerkora_erp.studio_standard_layouts(form_key,id desc);
create function gewerkora_erp.studio_standard_defaults(p_form text) returns jsonb language sql immutable set search_path=pg_catalog as $gw$
select case p_form when 'fee_plan' then '["payer_side","gross_eur","scope","success_condition","due_condition"]'::jsonb when 'payment' then '["payment_eur","date","note"]'::jsonb when 'collection' then '["state","date","note"]'::jsonb when 'entry' then '["kind","title","date","note"]'::jsonb else null end
$gw$;
revoke all on function gewerkora_erp.studio_standard_defaults(text) from public,anon,authenticated,service_role;
create function gewerkora_erp.studio_standard_validate(p_form text,p_order jsonb) returns void language plpgsql immutable set search_path=pg_catalog as $gw$
declare expected jsonb:=gewerkora_erp.studio_standard_defaults(p_form);
begin
 if expected is null or jsonb_typeof(p_order) is distinct from 'array' then raise exception 'Invalid standard form';end if;
 if jsonb_array_length(p_order)<>jsonb_array_length(expected) or not (p_order @> expected and expected @> p_order) then raise exception 'Required field set changed' using errcode='23514';end if;
end $gw$;
revoke all on function gewerkora_erp.studio_standard_validate(text,jsonb) from public,anon,authenticated,service_role;
create function gewerkora_erp.studio_standard_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 return jsonb_build_object('test_only',true,'forms',(select jsonb_agg(jsonb_build_object('form_key',k,'revision',coalesce(v.id,0)::text,'field_order',coalesce(v.field_order,gewerkora_erp.studio_standard_defaults(k))) order by k) from unnest(array['fee_plan','payment','collection','entry']) as keys(k) left join lateral(select id,field_order from gewerkora_erp.studio_standard_layouts where form_key=k order by id desc limit 1)v on true));
end $gw$;
create function gewerkora_erp.studio_standard_write(p_form text,p_expected bigint,p_order jsonb,p_test boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); rev bigint; n bigint;
begin
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only guard';end if;
 perform gewerkora_erp.studio_standard_validate(p_form,p_order);
 perform pg_advisory_xact_lock(hashtextextended('gw-studio-standard:'||p_form,0));
 select coalesce(max(id),0) into rev from gewerkora_erp.studio_standard_layouts where form_key=p_form;
 if rev is distinct from p_expected then raise exception 'Layout changed' using errcode='40001';end if;
 insert into gewerkora_erp.studio_standard_layouts(form_key,field_order,actor_id) values(p_form,p_order,auth.uid()) returning id into n;
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),'erp.studio.standard_layout',auth.uid());
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'revision',n::text);
end $gw$;
revoke all on function gewerkora_erp.studio_standard_read(),gewerkora_erp.studio_standard_write(text,bigint,jsonb,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.studio_standard_read(),gewerkora_erp.studio_standard_write(text,bigint,jsonb,boolean) to authenticated;
create function public.gw_erp_studio_standard_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.studio_standard_read() $gw$;
create function public.gw_erp_studio_standard_write(p_form text,p_expected bigint,p_order jsonb,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.studio_standard_write(p_form,p_expected,p_order,p_test) $gw$;
revoke all on function public.gw_erp_studio_standard_read(),public.gw_erp_studio_standard_write(text,bigint,jsonb,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_studio_standard_read(),public.gw_erp_studio_standard_write(text,bigint,jsonb,boolean) to authenticated;