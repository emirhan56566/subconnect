create schema gewerkora_mail;
revoke all on schema gewerkora_mail from public, anon, authenticated;
grant usage on schema gewerkora_mail to service_role;
create table gewerkora_mail.outbox (
 id uuid primary key default gen_random_uuid(),
 job_id uuid references gewerkora_v2.jobs(id) on delete cascade,
 event_kind text not null check (event_kind in ('request_received','sos_received')),
 state text not null default 'pending' check (state in ('pending','processing','accepted','failed')),
 created_at timestamptz not null default now(),
 claimed_at timestamptz,
 finished_at timestamptz,
 provider_id text check (length(provider_id)<=100),
 provider_status integer check (provider_status between 100 and 599),
 error_code text check (error_code in ('PROVIDER_REJECTED','UNCERTAIN','INVALID_RESPONSE')),
 unique(job_id,event_kind)
);
alter table gewerkora_mail.outbox enable row level security;
revoke all on gewerkora_mail.outbox from public,anon,authenticated;
grant select,insert,update on gewerkora_mail.outbox to service_role;
create index gw_mail_pending_idx on gewerkora_mail.outbox(created_at,id) where state='pending';
create function gewerkora_mail.enqueue_request() returns trigger
language plpgsql security invoker set search_path=pg_catalog as $$
begin
 if new.kind in ('request','sos') and exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) then
  insert into gewerkora_mail.outbox(job_id,event_kind)
  values(new.id,case when new.kind='sos' then 'sos_received' else 'request_received' end)
  on conflict(job_id,event_kind) do nothing;
 end if;
 return new;
end $$;
revoke all on function gewerkora_mail.enqueue_request() from public,anon,authenticated;
grant execute on function gewerkora_mail.enqueue_request() to service_role;
create trigger gw_mail_new_request after insert on gewerkora_v2.jobs for each row execute function gewerkora_mail.enqueue_request();
create function public.gw_mail_claim() returns jsonb
language plpgsql security invoker set search_path=pg_catalog as $$
declare item record;
begin
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) then return null; end if;
 with next_item as (select id from gewerkora_mail.outbox where state='pending' order by created_at,id for update skip locked limit 1)
 update gewerkora_mail.outbox o set state='processing',claimed_at=now() from next_item n where o.id=n.id
 returning o.id,o.event_kind into item;
 if not found then return null;end if;
 return jsonb_build_object('id',item.id,'event_kind',item.event_kind);
end $$;
revoke all on function public.gw_mail_claim() from public,anon,authenticated;
grant execute on function public.gw_mail_claim() to service_role;
create function public.gw_mail_finish(p_id uuid,p_provider_id text,p_provider_status integer,p_error_code text) returns boolean
language plpgsql security invoker set search_path=pg_catalog as $$
begin
 if (p_provider_id is not null and (p_provider_status is null or p_provider_status not between 200 and 299 or p_error_code is not null or length(p_provider_id) not between 1 and 100))
 or (p_provider_id is null and (p_error_code is null or p_error_code not in ('PROVIDER_REJECTED','UNCERTAIN','INVALID_RESPONSE'))) then raise exception 'Invalid mail outcome';end if;
 update gewerkora_mail.outbox set state=case when p_provider_id is null then 'failed' else 'accepted' end,
 finished_at=now(),provider_id=p_provider_id,provider_status=p_provider_status,error_code=p_error_code where id=p_id and state='processing';
 return found;
end $$;
revoke all on function public.gw_mail_finish(uuid,text,integer,text) from public,anon,authenticated;
grant execute on function public.gw_mail_finish(uuid,text,integer,text) to service_role;
