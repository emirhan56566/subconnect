-- Route each public receipt to its own recorded customer address; no internal notice.
-- Fixed templates prevent a public intake from becoming a custom-message relay.
create or replace function gewerkora_erp.receipt_mail_pilot_enqueue() returns trigger language plpgsql security definer set search_path=pg_catalog as $gw$
declare cfg gewerkora_erp.receipt_mail_settings%rowtype; a record; n text; sub text; txt text; html text; fields text; greeting text;
begin
 if not gewerkora_erp.receipt_mail_public_gate() or not exists(select 1 from gewerkora_erp.pilot_intake_releases where id=new.release_id and enabled) then return new;end if;
 select * into cfg from gewerkora_erp.receipt_mail_settings where singleton for share;
 if not cfg.enabled then return new;end if;
 select j.title,c.contact_name,c.contact_email,d.trade,d.postal_code,coalesce(nullif(d.requested_start,''),nullif(d.urgency,''),'Nicht angegeben') as start into a
 from gewerkora_v2.jobs j join gewerkora_v2.request_contacts c on c.job_id=j.id join gewerkora_v2.test_request_details d on d.job_id=j.id
 where j.id=new.job_id and j.status='pending' and j.published_at is null and j.kind in ('request','sos');
 if not found or length(a.contact_email)>254 or a.contact_email !~* '^[a-z0-9._%+-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?([.][a-z0-9]([a-z0-9-]*[a-z0-9])?)+$' or a.contact_email ~* '[.]invalid$' then return new;end if;
 select code into n from gewerkora_erp.case_numbers where job_id=new.job_id and kind='inquiry';
 if n is null then return new;end if;
 -- No user-controlled text in unverified-address transactional mail, only system reference.
 sub:='Gewerkora – Eingangsbestätigung '||n;
 greeting:='Guten Tag,';
 fields:='Anfragenummer: '||n;
 txt:='GEWERKORA'||E'\nIhr Projekt. Die passenden Fachbetriebe.\n\n'||greeting||E'\n\nVielen Dank für Ihre Anfrage. Ihre Projektanfrage ist eingegangen. Wir prüfen Ihr Anliegen und melden uns bei Ihnen. Falls Sie keine Anfrage gestellt haben, können Sie diese E-Mail ignorieren.\n\n'||fields||E'\n\nDie Anfrage ist unverbindlich. Es wurde kein Fachbetrieb beauftragt.\n\nMit freundlichen Grüßen\nIhr Gewerkora-Team\nhttps://gewerkora.com';
 html:='<!doctype html><html lang="de"><head><meta charset="utf-8"></head><body style="background:#f4f7f5;font-family:Arial,sans-serif;color:#17363d"><div style="max-width:620px;margin:20px auto;background:#fff;border-radius:12px;overflow:hidden"><div style="background:#17363d;color:white;padding:28px"><strong style="font-size:26px;color:#ffc65b;letter-spacing:2px">GEWERKORA</strong><p>Ihr Projekt. Die passenden Fachbetriebe.</p></div><div style="padding:24px;line-height:1.55"><h1 style="font-size:24px;color:#12665b">Projektanfrage eingegangen.</h1><p>'||gewerkora_erp.receipt_html_escape(greeting)||'</p><p>Vielen Dank für Ihre Anfrage. Wir prüfen Ihr Anliegen und melden uns bei Ihnen. Falls Sie keine Anfrage gestellt haben, können Sie diese E-Mail ignorieren.</p><div style="padding:16px;background:#eef5f1;border-radius:8px">'||replace(gewerkora_erp.receipt_html_escape(fields),E'\n','<br>')||'</div><p>Die Anfrage ist unverbindlich. Es wurde kein Fachbetrieb beauftragt.</p><p>Mit freundlichen Grüßen<br><strong>Ihr Gewerkora-Team</strong></p><p><a href="https://gewerkora.com">gewerkora.com</a></p></div></div></body></html>';
 insert into gewerkora_erp.receipt_mail_archive(job_id,revision,recipient,subject,text_body,html_body,inquiry_number) values(new.job_id,cfg.revision,lower(btrim(a.contact_email)),sub,txt,html,n) on conflict(job_id) do nothing;
 return new;
end $gw$;
create or replace function gewerkora_erp.receipt_mail_claim(p_job uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare cfg gewerkora_erp.receipt_mail_settings%rowtype; a gewerkora_erp.receipt_mail_archive%rowtype;
begin
 if current_setting('role',true) is distinct from 'service_role' then raise exception 'Service only' using errcode='42501';end if;
 select * into cfg from gewerkora_erp.receipt_mail_settings where singleton for share;
 if not cfg.enabled then return '{"claimed":false}';end if;
 if not ((gewerkora_erp.receipt_mail_public_gate() and exists(select 1 from gewerkora_erp.pilot_intake_log l join gewerkora_erp.pilot_intake_releases r on r.id=l.release_id where l.job_id=p_job and r.enabled))
 or (gewerkora_erp.receipt_mail_gate() and (exists(select 1 from gewerkora_erp.public_test_intake_log where job_id=p_job) or exists(select 1 from gewerkora_erp.private_intake_access where job_id=p_job)))) then return '{"claimed":false}';end if;
 update gewerkora_erp.receipt_mail_archive set state='sending',attempted_at=now() where job_id=p_job and state='pending' and revision=cfg.revision and ((gewerkora_erp.receipt_mail_public_gate() and exists(select 1 from gewerkora_erp.pilot_intake_log l join gewerkora_erp.pilot_intake_releases r on r.id=l.release_id join gewerkora_v2.request_contacts c on c.job_id=l.job_id where l.job_id=p_job and r.enabled and lower(btrim(c.contact_email))=receipt_mail_archive.recipient))
 or (gewerkora_erp.receipt_mail_gate() and recipient=cfg.recipient)) and queued_at>now()-interval '15 minutes' returning * into a;
 if not found then return '{"claimed":false}';end if;
 return jsonb_build_object('claimed',true,'job_id',a.job_id,'recipient',a.recipient,'subject',a.subject,'text',a.text_body,'html',a.html_body);
end $gw$;

update gewerkora_erp.receipt_mail_settings set revision=revision+1,changed_at=now() where singleton;
update gewerkora_erp.receipt_mail_archive set state='cancelled',finished_at=now() where state='pending';
do $gw$
declare r gewerkora_erp.pilot_intake_releases%rowtype; a uuid; notice text;
begin
 perform pg_advisory_xact_lock(hashtextextended('gw-pilot-intake',0));
 select * into r from gewerkora_erp.pilot_intake_releases order by id desc limit 1;
 if r.enabled then
  notice:=replace(r.privacy_notice,'Der E-Mail-Versand ist derzeit auf ein fest konfiguriertes Gewerkora-Postfach bei iCloud beschränkt: Bei übereinstimmender Kundenadresse wird eine Eingangsbestätigung mit Projektdaten versendet, andernfalls nur eine interne Meldung mit Anfragenummer.','Eine automatische Eingangsbestätigung mit Anfragenummer wird über Resend ausschließlich an die von Ihnen angegebene E-Mail-Adresse gesendet. Es wird keine gesonderte interne Eingangsbenachrichtigung per E-Mail verschickt.');
  if notice=r.privacy_notice then raise exception 'Expected prior notice not found';end if;
  select user_id into strict a from gewerkora_v2.owner_identity where singleton;
  insert into gewerkora_erp.pilot_intake_releases(enabled,privacy_notice,actor_id) values(true,notice,a);
  insert into gewerkora_v2.audit_log(actor,action,entity_id) values(a,'erp.pilot_intake.customer_receipt_requested',a);
 end if;
end $gw$;
