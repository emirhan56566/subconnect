create extension if not exists pg_cron;
create extension if not exists pg_net;
create table gewerkora_v2.cloud_testers(
 user_id uuid primary key references auth.users(id) on delete cascade,
 created_at timestamptz not null default now()
);
create table gewerkora_v2.cloud_worker_config(
 singleton boolean primary key default true check(singleton),
 secret_hash bytea not null
);
alter table gewerkora_v2.cloud_testers enable row level security;
alter table gewerkora_v2.cloud_worker_config enable row level security;
revoke all on gewerkora_v2.cloud_testers,gewerkora_v2.cloud_worker_config from public,anon,authenticated;
grant select on gewerkora_v2.cloud_testers,gewerkora_v2.cloud_worker_config to service_role;
do $$
declare s text;
begin
 s:=encode(extensions.gen_random_bytes(32),'hex');
 perform vault.create_secret(s,'gw_v2_cloud_worker_secret','Dedicated staging TED worker; never expose to browser');
 insert into gewerkora_v2.cloud_worker_config(secret_hash) values(extensions.digest(s,'sha256'));
end $$;
create function public.gw_v2_cloud_allowed(p_actor uuid) returns boolean
language sql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
 select exists(select 1 from settings where singleton and staging_enabled)
 and (exists(select 1 from owner_identity where user_id=p_actor) or exists(select 1 from cloud_testers where user_id=p_actor))
$$;
create function public.gw_v2_cloud_worker_ok(p_secret text) returns boolean
language sql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
 select length(p_secret)=64 and exists(select 1 from cloud_worker_config where singleton and secret_hash=extensions.digest(p_secret,'sha256'))
 and exists(select 1 from settings where singleton and staging_enabled)
 and exists(select 1 from sources where name='TED' and enabled and allow_display and not allow_commission)
$$;
revoke all on function public.gw_v2_cloud_allowed(uuid),public.gw_v2_cloud_worker_ok(text) from public,anon,authenticated;
grant execute on function public.gw_v2_cloud_allowed(uuid),public.gw_v2_cloud_worker_ok(text) to service_role;
-- Protect queued request headers from client roles. No secrets in code or output.
revoke all on all tables in schema net from public,anon,authenticated;
