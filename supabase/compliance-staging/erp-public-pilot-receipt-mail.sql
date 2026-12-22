-- Real public nonbinding intake receipt. The existing public release and rate limits remain authoritative.
-- Only the privately configured destination receives mail. For other submitters, send internal notice without contact/project details.
create function gewerkora_erp.receipt_mail_public_gate() returns boolean language sql stable set search_path=pg_catalog as $gw$
 select exists(select 1 from gewerkora_v2.settings s cross join gewerkora_billing.compliance_profile c cross join gewerkora_billing.issuer_profile i
 where s.singleton and s.staging_enabled and c.singleton and c.trade_registered and not c.legal_release_enabled and i.singleton and not i.issuance_enabled)
 and coalesce((select enabled from gewerkora_erp.pilot_intake_releases order by id desc limit 1),false)
$gw$;
create function gewerkora_erp.receipt_mail_pilot_enqueue() returns trigger language plpgsql security definer set search_path=pg_catalog as $gw$
declare cfg gewerkora_erp.receipt_mail_settings%rowtype; a record; n text; sub text; txt text; html text; fields text; greeting text;
begin
 if not gewerkora_erp.receipt_mail_public_gate() or not exists(select 1 from gewerkora_erp.pilot_intake_releases where id=new.release_id and enabled) then return new;end if;
 select * into cfg from gewerkora_erp.receipt_mail_settings where singleton for share;
 if not cfg.enabled or cfg.recipient is null then return new;end if;
 select j.title,c.contact_name,c.contact_email,d.trade,d.postal_code,coalesce(nullif(d.requested_start,''),nullif(d.urgency,''),'Nicht angegeben') as start into a
 from gewerkora_v2.jobs j join gewerkora_v2.request_contacts c on c.job_id=j.id join gewerkora_v2.test_request_details d on d.job_id=j.id
 where j.id=new.job_id and j.status='pending' and j.published_at is null and j.kind in ('request','sos');
 if not found then return new;end if;
 select code into n from gewerkora_erp.case_numbers where job_id=new.job_id and kind='inquiry';
 if n is null then return new;end if;
 if lower(btrim(a.contact_email))=lower(btrim(cfg.recipient)) then
 sub:='Gewerkora – Eingangsbestätigung '||n;
 greeting:='Guten Tag '||a.contact_name||',';
 fields:='Anfragenummer: '||n||E'\nProjekt: '||a.title||E'\nGewerk: '||a.trade||E'\nEinsatzort: '||a.postal_code||E'\nGewünschter Beginn: '||a.start;
 else
 sub:='Gewerkora – Neue Projektanfrage '||n;
 greeting:='Guten Tag Gewerkora-Team,';
 fields:='Anfragenummer: '||n||E'\nDie vollständigen Kunden- und Projektdaten stehen in der geschützten ERP-Anfragenakte.';
 end if;
 txt:='GEWERKORA'||E'\nIhr Projekt. Die passenden Fachbetriebe.\n\n'||greeting||E'\n\nDie Projektanfrage ist eingegangen.\n\n'||fields||E'\n\nDie Anfrage ist unverbindlich. Es wurde kein Fachbetrieb beauftragt.\n\nMit freundlichen Grüßen\nIhr Gewerkora-Team\nhttps://gewerkora.com';
 html:='<!doctype html><html lang="de"><head><meta charset="utf-8"></head><body style="background:#f4f7f5;font-family:Arial,sans-serif;color:#17363d"><div style="max-width:620px;margin:20px auto;background:#fff;border-radius:12px;overflow:hidden"><div style="background:#17363d;color:white;padding:28px"><strong style="font-size:26px;color:#ffc65b;letter-spacing:2px">GEWERKORA</strong><p>Ihr Projekt. Die passenden Fachbetriebe.</p></div><div style="padding:24px;line-height:1.55"><h1 style="font-size:24px;color:#12665b">Projektanfrage eingegangen.</h1><p>'||gewerkora_erp.receipt_html_escape(greeting)||'</p><p>Die Projektanfrage wurde erfolgreich gespeichert.</p><div style="padding:16px;background:#eef5f1;border-radius:8px">'||replace(gewerkora_erp.receipt_html_escape(fields),E'\n','<br>')||'</div><p>Die Anfrage ist unverbindlich. Es wurde kein Fachbetrieb beauftragt.</p><p>Mit freundlichen Grüßen<br><strong>Ihr Gewerkora-Team</strong></p><p><a href="https://gewerkora.com">gewerkora.com</a></p></div></div></body></html>';
 insert into gewerkora_erp.receipt_mail_archive(job_id,revision,recipient,subject,text_body,html_body,inquiry_number) values(new.job_id,cfg.revision,cfg.recipient,sub,txt,html,n) on conflict(job_id) do nothing;
 return new;
end $gw$;
create trigger gw_receipt_mail_pilot_enqueue after insert on gewerkora_erp.pilot_intake_log for each row execute function gewerkora_erp.receipt_mail_pilot_enqueue();
create or replace function gewerkora_erp.receipt_mail_claim(p_job uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare cfg gewerkora_erp.receipt_mail_settings%rowtype; a gewerkora_erp.receipt_mail_archive%rowtype;
begin
 if current_setting('role',true) is distinct from 'service_role' then raise exception 'Service only' using errcode='42501';end if;
 select * into cfg from gewerkora_erp.receipt_mail_settings where singleton for share;
 if not cfg.enabled then return '{"claimed":false}';end if;
 if not ((gewerkora_erp.receipt_mail_public_gate() and exists(select 1 from gewerkora_erp.pilot_intake_log l join gewerkora_erp.pilot_intake_releases r on r.id=l.release_id where l.job_id=p_job and r.enabled))
 or (gewerkora_erp.receipt_mail_gate() and (exists(select 1 from gewerkora_erp.public_test_intake_log where job_id=p_job) or exists(select 1 from gewerkora_erp.private_intake_access where job_id=p_job)))) then return '{"claimed":false}';end if;
 update gewerkora_erp.receipt_mail_archive set state='sending',attempted_at=now() where job_id=p_job and state='pending' and revision=cfg.revision and recipient=cfg.recipient and queued_at>now()-interval '15 minutes' returning * into a;
 if not found then return '{"claimed":false}';end if;
 return jsonb_build_object('claimed',true,'job_id',a.job_id,'recipient',a.recipient,'subject',a.subject,'text',a.text_body,'html',a.html_body);
end $gw$;
revoke all on function gewerkora_erp.receipt_mail_public_gate(),gewerkora_erp.receipt_mail_pilot_enqueue() from public,anon,authenticated,service_role;
create or replace function gewerkora_erp.receipt_mail_owner_read(p_job uuid default null) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); cfg gewerkora_erp.receipt_mail_settings%rowtype;
begin
 select * into cfg from gewerkora_erp.receipt_mail_settings where singleton;
 return jsonb_build_object('test_only',true,'enabled',cfg.enabled,'recipient',cfg.recipient,'revision',cfg.revision::text,'gate',(gewerkora_erp.receipt_mail_gate() or gewerkora_erp.receipt_mail_public_gate()),'changed_at',cfg.changed_at,'rows',
 (select coalesce(jsonb_agg(to_jsonb(x) order by x.queued_at desc),'[]'::jsonb) from (select job_id,recipient,subject,text_body,inquiry_number,state,queued_at,attempted_at,finished_at,provider_id,provider_http,error_code from gewerkora_erp.receipt_mail_archive where p_job is null or job_id=p_job order by queued_at desc limit 30)x));
end $gw$;
create or replace function gewerkora_erp.receipt_mail_owner_write(p_enabled boolean,p_revision bigint,p_confirm boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); cfg gewerkora_erp.receipt_mail_settings%rowtype;
begin
 if p_confirm is distinct from true or p_enabled is null then raise exception 'Explicit confirmation required';end if;
 select * into cfg from gewerkora_erp.receipt_mail_settings where singleton for update;
 if cfg.revision is distinct from p_revision then raise exception 'Settings changed' using errcode='40001';end if;
 if p_enabled and (cfg.recipient is null or not (gewerkora_erp.receipt_mail_gate() or gewerkora_erp.receipt_mail_public_gate())) then raise exception 'Test gate unavailable';end if;
 if p_enabled is distinct from cfg.enabled then
 update gewerkora_erp.receipt_mail_settings set enabled=p_enabled,revision=revision+1,changed_at=now() where singleton;
 update gewerkora_erp.receipt_mail_archive set state='cancelled',finished_at=now() where state='pending';
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),case when p_enabled then 'erp.receipt_mail.enabled' else 'erp.receipt_mail.disabled' end,auth.uid());
 end if;
 return jsonb_build_object('recorded',true,'enabled',p_enabled,'test_only',true);
end $gw$;
