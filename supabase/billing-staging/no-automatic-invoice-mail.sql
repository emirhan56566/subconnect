-- Invoices must never enter the scheduled mail pipeline. Owner approval is a
-- separate future flow; the existing simulator history remains untouched.
create function gewerkora_mail.reject_automatic_invoice() returns trigger
language plpgsql security invoker set search_path=pg_catalog as $$
begin
 if new.event_kind='invoice_issued' then
  raise exception 'INVOICE_REQUIRES_OWNER_MANUAL_SEND' using errcode='23514';
 end if;
 return new;
end $$;
revoke all on function gewerkora_mail.reject_automatic_invoice() from public,anon,authenticated;
grant execute on function gewerkora_mail.reject_automatic_invoice() to service_role;
create trigger gw_mail_no_automatic_invoice before insert or update of event_kind on gewerkora_mail.outbox for each row execute function gewerkora_mail.reject_automatic_invoice();
-- Existing accepted simulator records are retained. The mail worker independently
-- blocks invoice_issued before sending, even if a historical item is claimed.
-- No manual sender, actual invoice issuance, or payment flow is enabled here.
