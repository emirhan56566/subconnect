-- Expand existing simulator-only queue, preserving prior records.
alter table gewerkora_mail.outbox add column event_key text not null default '' check(length(event_key)<=100);
alter table gewerkora_mail.outbox drop constraint outbox_job_id_event_kind_key;
alter table gewerkora_mail.outbox add constraint outbox_job_kind_event_unique unique(job_id,event_kind,event_key);
alter table gewerkora_mail.outbox drop constraint outbox_event_kind_check;
alter table gewerkora_mail.outbox add constraint outbox_event_kind_check check(event_kind in ('request_received','sos_received','status_changed','internal_sos','internal_request','tender_alert','customer_message','internal_message','company_message'));
create or replace function gewerkora_mail.enqueue_request() returns trigger
language plpgsql security invoker set search_path=pg_catalog as $$
begin
 if new.kind in ('request','sos') and exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) then
  insert into gewerkora_mail.outbox(job_id,event_kind)
  values(new.id,case when new.kind='sos' then 'sos_received' else 'request_received' end),
        (new.id,case when new.kind='sos' then 'internal_sos' else 'internal_request' end)
  on conflict(job_id,event_kind,event_key) do nothing;
 end if;
 return new;
end $$;
create function gewerkora_mail.enqueue_activity() returns trigger
language plpgsql security invoker set search_path=pg_catalog as $$
declare k text; j uuid; e text;
begin
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) then return new; end if;
 if tg_table_name='jobs' then
  if new.kind not in ('request','sos','direct') or old.status is not distinct from new.status then return new;end if;
  k:='status_changed';j:=new.id;e:=gen_random_uuid()::text;
 elsif tg_table_name='customer_messages' then
  k:=case when new.from_owner then 'customer_message' else 'internal_message' end;j:=new.job_id;e:=new.id::text;
 elsif tg_table_name='messages' then
  k:=case when new.recipient_company is null then 'internal_message' else 'company_message' end;j:=new.job_id;e:=new.id::text;
 elsif tg_table_name='tender_alerts' then
  if not exists(select 1 from gewerkora_v2.alert_preferences where user_id=new.user_id and email_digest_requested) then return new;end if;
  k:='tender_alert';j:=new.job_id;e:=new.id::text;
 else return new;end if;
 insert into gewerkora_mail.outbox(job_id,event_kind,event_key) values(j,k,e)
 on conflict(job_id,event_kind,event_key) do nothing;
 return new;
end $$;
revoke all on function gewerkora_mail.enqueue_activity() from public,anon,authenticated;
grant execute on function gewerkora_mail.enqueue_activity() to service_role;
create trigger gw_mail_status after update of status on gewerkora_v2.jobs for each row when(old.status is distinct from new.status) execute function gewerkora_mail.enqueue_activity();
create trigger gw_mail_customer_message after insert on gewerkora_v2.customer_messages for each row execute function gewerkora_mail.enqueue_activity();
create trigger gw_mail_company_message after insert on gewerkora_v2.messages for each row execute function gewerkora_mail.enqueue_activity();
create trigger gw_mail_tender_alert after insert on gewerkora_v2.tender_alerts for each row execute function gewerkora_mail.enqueue_activity();
-- No customer addresses, message bodies, or actual tender digest recipients are collected.
-- The existing worker always sends to the Resend simulator, including these events.
