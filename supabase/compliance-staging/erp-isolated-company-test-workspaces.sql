-- Isolated company test workspace; legacy CRM/finance remain shared and are not migrated.
create table gewerkora_erp.tenant_registry(
 tenant_id uuid primary key,owner_id uuid not null references auth.users(id),created_at timestamptz not null default now()
);
create table gewerkora_erp.tenant_session_context(
 session_id uuid primary key references auth.sessions(id) on delete cascade,actor_id uuid not null references auth.users(id),
 tenant_id uuid not null references gewerkora_erp.tenant_registry(tenant_id),updated_at timestamptz not null default now()
);
create table gewerkora_erp.tenant_entries(
 id uuid primary key default gen_random_uuid(),tenant_id uuid not null references gewerkora_erp.tenant_registry(tenant_id),
 actor_id uuid not null references auth.users(id),kind text not null check(kind in ('note','task','planning')),
 title text not null check(length(btrim(title)) between 2 and 160),body text not null check(length(btrim(body)) between 1 and 2000),
 created_at timestamptz not null default now(),request_key uuid not null unique
);
create index tenant_entries_scope_idx on gewerkora_erp.tenant_entries(tenant_id,created_at desc);
alter table gewerkora_erp.tenant_registry enable row level security;
alter table gewerkora_erp.tenant_session_context enable row level security;
alter table gewerkora_erp.tenant_entries enable row level security;
revoke all on gewerkora_erp.tenant_registry,gewerkora_erp.tenant_session_context,gewerkora_erp.tenant_entries from public,anon,authenticated,service_role;
create trigger immutable_tenant_entries before update or delete on gewerkora_erp.tenant_entries for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_erp.tenant_entries_for(p_tenant uuid) returns jsonb language sql stable set search_path=pg_catalog as $gw$
 select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id),'[]'::jsonb) from (select id,kind,title,body,created_at from gewerkora_erp.tenant_entries where tenant_id=p_tenant order by created_at desc,id limit 100)x
$gw$;
revoke all on function gewerkora_erp.tenant_entries_for(uuid) from public,anon,authenticated,service_role;
create function gewerkora_erp.tenant_workspace_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); selected uuid;
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 select c.tenant_id into selected from gewerkora_erp.tenant_session_context c join gewerkora_erp.tenant_registry t on t.tenant_id=c.tenant_id where c.session_id=sid and c.actor_id=auth.uid() and t.owner_id=auth.uid();
 return jsonb_build_object('locked',false,'test_only',true,'selected',selected,
 'companies',(select coalesce(jsonb_agg(to_jsonb(x) order by x.label),'[]'::jsonb) from(select record_id id,label from gewerkora_erp.management_latest('organisation') where label like 'TEST-%' order by label limit 100)x),
 'entries',gewerkora_erp.tenant_entries_for(selected));
end $gw$;
create function gewerkora_erp.tenant_workspace_write(p_action text,p_tenant uuid,p_data jsonb,p_test boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); a uuid:=auth.uid(); existing gewerkora_erp.tenant_entries%rowtype; k uuid;
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Test-only guard';end if;
 if not exists(select 1 from gewerkora_erp.management_latest('organisation') where record_id=p_tenant and label like 'TEST-%') then raise exception 'Unknown test company';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-tenant-session:'||sid::text,0));
 if p_action='switch' then
 insert into gewerkora_erp.tenant_registry(tenant_id,owner_id) values(p_tenant,a) on conflict(tenant_id) do nothing;
 if not exists(select 1 from gewerkora_erp.tenant_registry where tenant_id=p_tenant and owner_id=a) then raise exception 'Company unavailable' using errcode='42501';end if;
 insert into gewerkora_erp.tenant_session_context(session_id,actor_id,tenant_id) values(sid,a,p_tenant)
 on conflict(session_id) do update set tenant_id=excluded.tenant_id,updated_at=now() where tenant_session_context.actor_id=a;
 if not found then raise exception 'Session mismatch' using errcode='42501';end if;
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(a,'erp.tenant.switch',p_tenant);
 elsif p_action='add' then
 if not exists(select 1 from gewerkora_erp.tenant_session_context c join gewerkora_erp.tenant_registry t on t.tenant_id=c.tenant_id where c.session_id=sid and c.actor_id=a and c.tenant_id=p_tenant and t.owner_id=a) then raise exception 'Selected company mismatch' using errcode='42501';end if;
 k:=(p_data->>'request_key')::uuid;
 if k is null or p_data->>'kind' is null or p_data->>'kind' not in ('note','task','planning') or nullif(btrim(p_data->>'title'),'') is null or nullif(btrim(p_data->>'body'),'') is null then raise exception 'Invalid entry';end if;
 select * into existing from gewerkora_erp.tenant_entries where request_key=k;
 if found then
 if existing.tenant_id<>p_tenant or existing.actor_id<>a or existing.kind is distinct from p_data->>'kind' or existing.title is distinct from btrim(p_data->>'title') or existing.body is distinct from btrim(p_data->>'body') then raise exception 'Key conflict';end if;
 else
 if (select count(*) from gewerkora_erp.tenant_entries where tenant_id=p_tenant)>=1000 then raise exception 'Workspace test limit';end if;
 insert into gewerkora_erp.tenant_entries(tenant_id,actor_id,kind,title,body,request_key) values(p_tenant,a,p_data->>'kind',btrim(p_data->>'title'),btrim(p_data->>'body'),k);
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(a,'erp.tenant.entry',p_tenant);
 end if;
 else raise exception 'Unknown action';end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.tenant_workspace_read(),gewerkora_erp.tenant_workspace_write(text,uuid,jsonb,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.tenant_workspace_read(),gewerkora_erp.tenant_workspace_write(text,uuid,jsonb,boolean) to authenticated;
create function public.gw_erp_tenant_workspace_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.tenant_workspace_read() $gw$;
create function public.gw_erp_tenant_workspace_write(p_action text,p_tenant uuid,p_data jsonb,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.tenant_workspace_write(p_action,p_tenant,p_data,p_test) $gw$;
revoke all on function public.gw_erp_tenant_workspace_read(),public.gw_erp_tenant_workspace_write(text,uuid,jsonb,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_tenant_workspace_read(),public.gw_erp_tenant_workspace_write(text,uuid,jsonb,boolean) to authenticated;
