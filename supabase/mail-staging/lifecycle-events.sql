-- Lifecycle notifications in the staging simulator only.
alter table gewerkora_mail.outbox drop constraint outbox_event_kind_check;
alter table gewerkora_mail.outbox add constraint outbox_event_kind_check check(event_kind in ('request_received','sos_received','status_changed','internal_sos','internal_request','tender_alert','customer_message','internal_message','company_message','mediation_confirmed','offer_received','case_completed','invoice_issued','payment_confirmed'));
create function gewerkora_mail.enqueue_lifecycle() returns trigger
language plpgsql security invoker set search_path=pg_catalog as $$
declare k text;j uuid;e text;
begin
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) then return new;end if;
 if tg_table_name='offers' then
   if not exists(select 1 from gewerkora_v2.jobs where id=new.job_id and kind in ('request','sos','direct')) then return new;end if;
   k:='offer_received';j:=new.job_id;e:=new.id::text;
 elsif tg_table_name='jobs' then
   if new.kind not in ('request','sos','direct') or old.status<>'approved' or new.status<>'contracted' then return new;end if;
   if not exists(select 1 from gewerkora_v2.awards where job_id=new.id and approved_at is not null and buyer_confirmed_at is not null and supplier_confirmed_at is not null) then return new;end if;
   k:='mediation_confirmed';j:=new.id;e:='contract-confirmed';
 elsif tg_table_name='case_work' then
   if new.stage<>'done' then return new;end if;
   if tg_op='UPDATE' then if old.stage is not distinct from new.stage then return new;end if;end if;
   if not exists(select 1 from gewerkora_v2.jobs where id=new.job_id and kind in ('request','sos','direct')) then return new;end if;
   k:='case_completed';j:=new.job_id;e:='case-closed';
 else return new;end if;
 insert into gewerkora_mail.outbox(job_id,event_kind,event_key) values(j,k,e)
 on conflict(job_id,event_kind,event_key) do nothing;
 return new;
end $$;
revoke all on function gewerkora_mail.enqueue_lifecycle() from public,anon,authenticated;
grant execute on function gewerkora_mail.enqueue_lifecycle() to service_role;
create trigger gw_mail_offer_received after insert on gewerkora_v2.offers for each row execute function gewerkora_mail.enqueue_lifecycle();
create trigger gw_mail_mediation_confirmed after update of status on gewerkora_v2.jobs for each row when(old.status is distinct from new.status) execute function gewerkora_mail.enqueue_lifecycle();
create trigger gw_mail_case_completed after insert or update of stage on gewerkora_v2.case_work for each row execute function gewerkora_mail.enqueue_lifecycle();
-- Finance templates are reserved for simulator test fixtures. No invoice or payment
-- trigger is enabled until actual invoice issuance and authenticated provider webhook
-- verification exist. A closed mediation case is not evidence of work completion.
