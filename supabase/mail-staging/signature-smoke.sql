create table gewerkora_mail.signature_smoke (
 singleton boolean primary key default true check(singleton),
 claimed_at timestamptz not null default now(),
 provider_status integer,
 provider_id text check(length(provider_id)<=100),
 finished_at timestamptz
);
alter table gewerkora_mail.signature_smoke enable row level security;
revoke all on gewerkora_mail.signature_smoke from public,anon,authenticated;
grant select,insert,update on gewerkora_mail.signature_smoke to service_role;
create function public.gw_mail_signature_smoke_claim() returns boolean language plpgsql security invoker set search_path=pg_catalog as $$
begin
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) then return false;end if;
 insert into gewerkora_mail.signature_smoke(singleton) values(true) on conflict do nothing;
 return found;
end $$;
revoke all on function public.gw_mail_signature_smoke_claim() from public,anon,authenticated;
grant execute on function public.gw_mail_signature_smoke_claim() to service_role;
create function public.gw_mail_signature_smoke_finish(p_status integer,p_id text) returns boolean language plpgsql security invoker set search_path=pg_catalog as $$
begin
 update gewerkora_mail.signature_smoke set provider_status=p_status,provider_id=p_id,finished_at=now() where singleton and finished_at is null;
 return found;
end $$;
revoke all on function public.gw_mail_signature_smoke_finish(integer,text) from public,anon,authenticated;
grant execute on function public.gw_mail_signature_smoke_finish(integer,text) to service_role;