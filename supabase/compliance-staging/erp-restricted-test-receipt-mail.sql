-- Dedicated, restricted receipt mail for newly submitted fictional public tests.
-- Recipient is configured privately by the owner; never commit personal addresses or API keys.
create table gewerkora_erp.receipt_mail_settings(
 singleton boolean primary key default true check(singleton),
 enabled boolean not null default false, recipient text,
 revision bigint not null default 0, changed_at timestamptz not null default now(),
 check(recipient is null or (length(recipient)<=254 and recipient ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' and recipient !~* '\.invalid$')),
 check(not enabled or recipient is not null)
);
insert into gewerkora_erp.receipt_mail_settings default values;
create table gewerkora_erp.receipt_mail_archive(
 job_id uuid primary key references gewerkora_v2.jobs(id),
 revision bigint not null, recipient text not null, subject text not null,
 text_body text not null, html_body text not null, inquiry_number text not null,
 state text not null default 'pending' check(state in ('pending','sending','accepted','failed','unknown','cancelled')),
 queued_at timestamptz not null default now(), attempted_at timestamptz, finished_at timestamptz,
 provider_id text, provider_http integer, error_code text
);
alter table gewerkora_erp.receipt_mail_settings enable row level security;
alter table gewerkora_erp.receipt_mail_archive enable row level security;
revoke all on gewerkora_erp.receipt_mail_settings,gewerkora_erp.receipt_mail_archive from public,anon,authenticated,service_role;

create function gewerkora_erp.receipt_mail_gate() returns boolean language sql stable set search_path=pg_catalog as $gw$
 select exists(select 1 from gewerkora_v2.settings s cross join gewerkora_billing.compliance_profile c cross join gewerkora_billing.issuer_profile i
 where s.singleton and s.staging_enabled and c.singleton and not c.legal_release_enabled and i.singleton and not i.issuance_enabled)
 and not coalesce((select enabled from gewerkora_erp.pilot_intake_releases order by id desc limit 1),false)
$gw$;
create function gewerkora_erp.receipt_html_escape(v text) returns text language sql immutable set search_path=pg_catalog as $gw$
 select replace(replace(replace(coalesce(v,''),'&','&amp;'),'<','&lt;'),'>','&gt;')
$gw$;
create function gewerkora_erp.receipt_mail_enqueue() returns trigger language plpgsql security definer set search_path=pg_catalog as $gw$
declare cfg gewerkora_erp.receipt_mail_settings%rowtype; a record; n text; sub text; txt text; html text; fields text; rows text;
begin
 select * into cfg from gewerkora_erp.receipt_mail_settings where singleton for share;
 if not cfg.enabled or cfg.recipient is null or not gewerkora_erp.receipt_mail_gate() then return new; end if;
 select j.title,c.contact_name,c.contact_email,d.trade,d.postal_code,coalesce(nullif(d.requested_start,''),nullif(d.urgency,''),'Nicht angegeben') as start
 into a from gewerkora_v2.jobs j join gewerkora_v2.request_contacts c on c.job_id=j.id join gewerkora_v2.test_request_details d on d.job_id=j.id
 where j.id=new.job_id and j.status='pending' and j.published_at is null and j.kind in ('request','sos')
 and c.contact_name ~ '^TEST-[A-Za-z0-9 _.-]{1,114}$' and c.contact_email ~* '^[a-z0-9._+-]{1,64}@example[.]invalid$';
 if not found then return new; end if;
 select code into n from gewerkora_erp.case_numbers where job_id=new.job_id and kind='inquiry';
 if n is null then return new; end if;
 sub:='[TEST] Gewerkora – Eingangsbestätigung '||n;
 fields:='Anfragenummer: '||n||E'\nProjekt: '||a.title||E'\nGewerk: '||a.trade||E'\nEinsatzort: '||a.postal_code||E'\nGewünschter Beginn: '||a.start;
 txt:='GEWERKORA'||E'\nIhr Projekt. Die passenden Fachbetriebe.\n\nTESTBETRIEB – fiktive Anfrage, Versand nur an die freigegebene Testadresse.\n\nGuten Tag '||a.contact_name||E',\n\nvielen Dank für Ihre Anfrage. Wir haben Ihre Projektanfrage erfolgreich erhalten.\n\n'||fields||E'\n\nWir prüfen Ihre Anforderungen und unterstützen Sie bei der Suche nach geeigneten Fachbetrieben. Ihre Anfrage ist unverbindlich und stellt keine kostenpflichtige Beauftragung dar. Dies ist eine Testnachricht; kein Fachbetrieb wurde kontaktiert.\n\nMit freundlichen Grüßen\nIhr Gewerkora-Team\nhttps://gewerkora.com';
 rows:='<tr><td style="padding:8px 0;color:#526762">Anfragenummer</td><td style="padding:8px 0;font-weight:bold">'||gewerkora_erp.receipt_html_escape(n)||'</td></tr>'||
 '<tr><td style="padding:8px 0;color:#526762">Projekt</td><td>'||gewerkora_erp.receipt_html_escape(a.title)||'</td></tr>'||
 '<tr><td style="padding:8px 0;color:#526762">Gewerk</td><td>'||gewerkora_erp.receipt_html_escape(a.trade)||'</td></tr>'||
 '<tr><td style="padding:8px 0;color:#526762">Einsatzort</td><td>'||gewerkora_erp.receipt_html_escape(a.postal_code)||'</td></tr>'||
 '<tr><td style="padding:8px 0;color:#526762">Gewünschter Beginn</td><td>'||gewerkora_erp.receipt_html_escape(a.start)||'</td></tr>';
 html:='<!doctype html><html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"></head><body style="margin:0;background:#f4f7f5;font-family:Arial,sans-serif;color:#17363d"><table role="presentation" width="100%" cellspacing="0" cellpadding="0"><tr><td align="center" style="padding:20px 10px"><table role="presentation" width="100%" style="max-width:620px;background:white;border-radius:12px;overflow:hidden" cellspacing="0" cellpadding="0"><tr><td style="background:#17363d;color:white;padding:28px"><div style="font-size:25px;font-weight:bold;letter-spacing:3px;color:#ffc65b">GEWERKORA</div><div style="font-size:16px;margin-top:12px">Ihr Projekt. Die passenden Fachbetriebe.</div></td></tr><tr><td style="padding:24px;line-height:1.55"><div style="background:#fff3d4;padding:12px;color:#17363d;font-size:13px;font-weight:bold">TESTBETRIEB – fiktive Anfrage, Versand nur an die freigegebene Testadresse.</div><h1 style="font-size:24px;color:#12665b">Ihre Projektanfrage ist eingegangen.</h1><p>Guten Tag '||gewerkora_erp.receipt_html_escape(a.contact_name)||',</p><p>vielen Dank für Ihre Anfrage. Wir haben Ihre Projektanfrage erfolgreich erhalten.</p><table role="presentation" width="100%" style="font-size:14px;border-top:1px solid #dce4df;border-bottom:1px solid #dce4df;word-break:break-word" cellpadding="4">'||rows||'</table><p>Wir prüfen Ihre Anforderungen und unterstützen Sie bei der Suche nach geeigneten Fachbetrieben.</p><p>Ihre Anfrage ist unverbindlich und stellt keine kostenpflichtige Beauftragung dar. Dies ist eine Testnachricht; kein Fachbetrieb wurde kontaktiert.</p><p>Mit freundlichen Grüßen<br><strong>Ihr Gewerkora-Team</strong></p><p><a style="color:#12665b" href="https://gewerkora.com">gewerkora.com</a></p></td></tr></table></td></tr></table></body></html>';
 insert into gewerkora_erp.receipt_mail_archive(job_id,revision,recipient,subject,text_body,html_body,inquiry_number)
 values(new.job_id,cfg.revision,cfg.recipient,sub,txt,html,n) on conflict(job_id) do nothing;
 return new;
end $gw$;
create trigger gw_receipt_mail_enqueue after insert on gewerkora_erp.public_test_intake_log for each row execute function gewerkora_erp.receipt_mail_enqueue();

create function gewerkora_erp.receipt_mail_claim(p_job uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare cfg gewerkora_erp.receipt_mail_settings%rowtype; a gewerkora_erp.receipt_mail_archive%rowtype;
begin
 if current_setting('role',true) is distinct from 'service_role' then raise exception 'Service only' using errcode='42501';end if;
 select * into cfg from gewerkora_erp.receipt_mail_settings where singleton for share;
 if not cfg.enabled or not gewerkora_erp.receipt_mail_gate() then return '{"claimed":false}';end if;
 update gewerkora_erp.receipt_mail_archive set state='sending',attempted_at=now()
 where job_id=p_job and state='pending' and revision=cfg.revision and recipient=cfg.recipient and queued_at>now()-interval '15 minutes'
 and exists(select 1 from gewerkora_erp.public_test_intake_log where job_id=p_job)
 returning * into a;
 if not found then return '{"claimed":false}';end if;
 return jsonb_build_object('claimed',true,'job_id',a.job_id,'recipient',a.recipient,'subject',a.subject,'text',a.text_body,'html',a.html_body);
end $gw$;
create function gewerkora_erp.receipt_mail_finish(p_job uuid,p_state text,p_provider_id text,p_http integer,p_error text) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
begin
 if current_setting('role',true) is distinct from 'service_role' then raise exception 'Service only' using errcode='42501';end if;
 if p_state not in ('accepted','failed','unknown') or (p_state='accepted' and (coalesce(p_provider_id,'') !~ '^[A-Za-z0-9_-]{1,128}$' or p_http not between 200 and 299)) or (p_state<>'accepted' and p_provider_id is not null)
 or (p_error is not null and p_error not in ('missing_key','provider_rejected','transport_unknown','response_unknown')) then raise exception 'Invalid result';end if;
 update gewerkora_erp.receipt_mail_archive set state=p_state,provider_id=p_provider_id,provider_http=p_http,error_code=p_error,finished_at=now() where job_id=p_job and state='sending';
 return jsonb_build_object('recorded',found);
end $gw$;
create function gewerkora_erp.receipt_mail_owner_read(p_job uuid default null) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); cfg gewerkora_erp.receipt_mail_settings%rowtype;
begin
 select * into cfg from gewerkora_erp.receipt_mail_settings where singleton;
 return jsonb_build_object('test_only',true,'enabled',cfg.enabled,'recipient',cfg.recipient,'revision',cfg.revision::text,'gate',gewerkora_erp.receipt_mail_gate(),'changed_at',cfg.changed_at,'rows',
 (select coalesce(jsonb_agg(to_jsonb(x) order by x.queued_at desc),'[]'::jsonb) from (select job_id,recipient,subject,text_body,inquiry_number,state,queued_at,attempted_at,finished_at,provider_id,provider_http,error_code from gewerkora_erp.receipt_mail_archive where p_job is null or job_id=p_job order by queued_at desc limit 30)x));
end $gw$;
create function gewerkora_erp.receipt_mail_owner_write(p_enabled boolean,p_revision bigint,p_confirm boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); cfg gewerkora_erp.receipt_mail_settings%rowtype;
begin
 if p_confirm is distinct from true or p_enabled is null then raise exception 'Explicit confirmation required';end if;
 select * into cfg from gewerkora_erp.receipt_mail_settings where singleton for update;
 if cfg.revision is distinct from p_revision then raise exception 'Settings changed' using errcode='40001';end if;
 if p_enabled and (cfg.recipient is null or not gewerkora_erp.receipt_mail_gate()) then raise exception 'Test gate unavailable';end if;
 if p_enabled is distinct from cfg.enabled then
 update gewerkora_erp.receipt_mail_settings set enabled=p_enabled,revision=revision+1,changed_at=now() where singleton;
 update gewerkora_erp.receipt_mail_archive set state='cancelled',finished_at=now() where state='pending';
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),case when p_enabled then 'erp.receipt_mail.enabled' else 'erp.receipt_mail.disabled' end,auth.uid());
 end if;
 return jsonb_build_object('recorded',true,'enabled',p_enabled,'test_only',true);
end $gw$;
revoke all on function gewerkora_erp.receipt_mail_gate(),gewerkora_erp.receipt_html_escape(text),gewerkora_erp.receipt_mail_enqueue(),gewerkora_erp.receipt_mail_claim(uuid),gewerkora_erp.receipt_mail_finish(uuid,text,text,integer,text),gewerkora_erp.receipt_mail_owner_read(uuid),gewerkora_erp.receipt_mail_owner_write(boolean,bigint,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.receipt_mail_claim(uuid),gewerkora_erp.receipt_mail_finish(uuid,text,text,integer,text) to service_role;
grant execute on function gewerkora_erp.receipt_mail_owner_read(uuid),gewerkora_erp.receipt_mail_owner_write(boolean,bigint,boolean) to authenticated;
create function public.gw_receipt_mail_claim(p_job uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.receipt_mail_claim(p_job) $gw$;
create function public.gw_receipt_mail_finish(p_job uuid,p_state text,p_provider_id text,p_http integer,p_error text) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.receipt_mail_finish(p_job,p_state,p_provider_id,p_http,p_error) $gw$;
create function public.gw_erp_receipt_mail_read(p_job uuid default null) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.receipt_mail_owner_read(p_job) $gw$;
create function public.gw_erp_receipt_mail_write(p_enabled boolean,p_revision bigint,p_confirm boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.receipt_mail_owner_write(p_enabled,p_revision,p_confirm) $gw$;
revoke all on function public.gw_receipt_mail_claim(uuid),public.gw_receipt_mail_finish(uuid,text,text,integer,text),public.gw_erp_receipt_mail_read(uuid),public.gw_erp_receipt_mail_write(boolean,bigint,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_receipt_mail_claim(uuid),public.gw_receipt_mail_finish(uuid,text,text,integer,text) to service_role;
grant execute on function public.gw_erp_receipt_mail_read(uuid),public.gw_erp_receipt_mail_write(boolean,bigint,boolean) to authenticated;
