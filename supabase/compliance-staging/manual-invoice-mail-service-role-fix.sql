create or replace function gewerkora_admin_security.invoice_mail_record(p_attempt uuid,p_event text,p_provider uuid,p_http int,p_delivery text) returns boolean language plpgsql security definer set search_path=pg_catalog as $gw$
begin
 if current_setting('role',true) is distinct from 'service_role' then raise exception 'Service required' using errcode='42501';end if;
 if p_event in ('status_checked','status_unavailable') and not exists(select 1 from gewerkora_admin_security.invoice_mail_events where attempt_id=p_attempt and event='accepted') then raise exception 'No accepted send';end if;
 insert into gewerkora_admin_security.invoice_mail_events(attempt_id,event,provider_id,http_status,delivery_status) values(p_attempt,p_event,p_provider,p_http,p_delivery);return true;
end $gw$;
