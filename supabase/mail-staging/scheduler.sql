-- Simulator-only scheduler. No production mail or customer data.
create table gewerkora_mail.scheduler_auth (
 singleton boolean primary key default true check(singleton),
 token_hash bytea not null
);
alter table gewerkora_mail.scheduler_auth enable row level security;
revoke all on gewerkora_mail.scheduler_auth from public,anon,authenticated;
grant select on gewerkora_mail.scheduler_auth to service_role;
do $$
declare token text:=encode(extensions.gen_random_bytes(32),'hex');
begin
 perform vault.create_secret(token,'gw_mail_staging_scheduler_v1','Dedicated simulator worker token',null);
 insert into gewerkora_mail.scheduler_auth(token_hash) values(sha256(convert_to(token,'UTF8')));
end $$;
create function public.gw_mail_scheduler_ok(p_token text) returns boolean
language sql stable security invoker set search_path=pg_catalog as $$
 select coalesce(p_token ~ '^[0-9a-f]{64}$',false)
 and exists(select 1 from gewerkora_mail.scheduler_auth where singleton and token_hash=sha256(convert_to(p_token,'UTF8')))
 and exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled)
$$;
revoke all on function public.gw_mail_scheduler_ok(text) from public,anon,authenticated;
grant execute on function public.gw_mail_scheduler_ok(text) to service_role;
create function gewerkora_mail.simulator_tick() returns bigint
language plpgsql security invoker set search_path=pg_catalog as $$
declare token text; request_id bigint;
begin
 if not pg_try_advisory_xact_lock(hashtext('gw_mail_simulator_tick')) then return null;end if;
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled)
 or not exists(select 1 from gewerkora_mail.outbox where state='pending')
 or (select count(*) from gewerkora_mail.outbox where claimed_at>=now()-interval '24 hours')>=20 then return null;end if;
 select decrypted_secret into strict token from vault.decrypted_secrets where name='gw_mail_staging_scheduler_v1';
 select net.http_post(url:='https://oyyvkppkqtermfzqbbeb.supabase.co/functions/v1/gw-mail-worker',body:='{}'::jsonb,
 headers:=jsonb_build_object('Content-Type','application/json','x-gw-mail-scheduler',token),timeout_milliseconds:=45000) into request_id;
 return request_id;
end $$;
revoke all on function gewerkora_mail.simulator_tick() from public,anon,authenticated,service_role;
