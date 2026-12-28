-- Single-use private online intake, separate from public real-intake release.
create table gewerkora_erp.private_intake_access(
 token_hash bytea primary key check(octet_length(token_hash)=32),
 created_at timestamptz not null default now(), expires_at timestamptz not null,
 job_id uuid unique references gewerkora_v2.jobs(id), payload_hash bytea,
 check((job_id is null)=(payload_hash is null))
);
alter table gewerkora_erp.private_intake_access enable row level security;
revoke all on gewerkora_erp.private_intake_access from public,anon,authenticated,service_role;
create function gewerkora_erp.private_online_intake(p_action text,p_access text,p_data jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare a gewerkora_erp.private_intake_access%rowtype; cfg gewerkora_erp.receipt_mail_settings%rowtype; h bytea; ph bytea; tracking text; j uuid; r jsonb; owner_id uuid; rev bigint; n text; x record; txt text; html text; fields text; subject text;
begin
 if current_setting('role',true) is distinct from 'service_role' then raise exception 'Service only' using errcode='42501';end if;
 if coalesce(p_access,'') !~ '^[a-f0-9]{64}$' then return '{"enabled":false}';end if;
 h:=sha256(convert_to(p_access,'UTF8'));
 select * into a from gewerkora_erp.private_intake_access where token_hash=h and expires_at>now() for update;
 if not found then return '{"enabled":false}';end if;
 if p_action='status' then return jsonb_build_object('enabled',a.job_id is null and gewerkora_erp.receipt_mail_gate(),'revision','private-1','privacy_notice','Persönlicher Erfassungszugang für Gewerkora. Die eingegebenen Kontaktdaten und Projektangaben werden zur internen Bearbeitung in Gewerkora gespeichert. Die Eingangsbestätigung wird ausschließlich an die hinterlegte eigene E-Mail-Adresse über den Versanddienst Resend gesendet. Keine Veröffentlichung, keine automatische Weitergabe an Fachbetriebe und keine Beauftragung oder Zahlungspflicht. Nur eigene oder zur Erfassung berechtigte Daten verwenden.','nonbinding',true);end if;
 if p_action<>'submit' or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 or p_data->'privacy_ack' is distinct from 'true'::jsonb or p_data->>'release_revision' is distinct from 'private-1' or coalesce(p_data->>'website_hp','')<>'' or exists(select 1 from jsonb_object_keys(p_data) k where k not in ('privacy_ack','release_revision','code','kind','trade','zip','title','customer_type','start','urgency','deadline','description','budget_cents','name','email','phone','website_hp')) then raise exception 'Invalid inquiry';end if;
 ph:=sha256(convert_to(p_data::text,'UTF8'));
 if a.job_id is not null then
  if a.payload_hash is distinct from ph then raise exception 'Personal access already used';end if;
  return gewerkora_erp.case_number_info(a.job_id)||jsonb_build_object('id',a.job_id,'pilot',true,'guest',true,'replayed',true);
 end if;
 if not gewerkora_erp.receipt_mail_gate() then raise exception 'Private intake unavailable';end if;
 select * into cfg from gewerkora_erp.receipt_mail_settings where singleton for share;
 if not cfg.enabled or cfg.recipient is null then raise exception 'Receipt mail disabled';end if;
 if length(btrim(coalesce(p_data->>'email',''))) not between 3 and 254 or lower(btrim(p_data->>'email')) ~ '\.invalid$' then raise exception 'Real contact required';end if;
 tracking:=p_data->>'code';
 if coalesce(tracking,'') !~ '^[a-f0-9]{64}$' then raise exception 'Invalid tracking code';end if;
 select o.user_id into strict owner_id from gewerkora_v2.owner_identity o join auth.users u on u.id=o.user_id where o.singleton and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until<=now());
 perform pg_advisory_xact_lock(hashtextextended('gw-pilot-intake',0));
 if not gewerkora_erp.receipt_mail_gate() then raise exception 'Private intake unavailable';end if;
 -- A disabled release marker records internal processing, not approval of a public notice.
 insert into gewerkora_erp.pilot_intake_releases(enabled,privacy_notice,actor_id) values(false,'Interne persönliche Erfassung über einen befristeten Einmalzugang. Keine Freigabe öffentlicher Kundenanfragen; Bestätigung nur an die fest konfigurierte eigene Adresse.',owner_id) returning id into rev;
 insert into gewerkora_v2.guest_test_codes(code_hash,purpose,created_by) values(sha256(convert_to(tracking,'UTF8')),'request',owner_id);
 r:=public.gw_v311_intake(null,'submit_guest',p_data-'privacy_ack'-'release_revision'-'website_hp');
 j:=(r->>'id')::uuid;
 if j is null or not exists(select 1 from gewerkora_v2.jobs where id=j and status='pending' and published_at is null and published_by is null) then raise exception 'Private inquiry expected';end if;
 insert into gewerkora_erp.pilot_intake_log(job_id,release_id,code_hash,payload_hash,email_hash) values(j,rev,sha256(convert_to(tracking,'UTF8')),ph,sha256(convert_to(lower(btrim(p_data->>'email')),'UTF8')));
 update gewerkora_erp.private_intake_access set job_id=j,payload_hash=ph where token_hash=h;
 insert into gewerkora_v2.case_notes(job_id,body,actor) values(j,'Persönliche Online-Erfassung mit echten Kontaktdaten. Interner unverbindlicher Vorgang; keine öffentliche Freigabe. Eingangsbestätigung ausschließlich an die hinterlegte eigene Adresse.',owner_id);
 select code into strict n from gewerkora_erp.case_numbers where job_id=j and kind='inquiry';
 select k.title,c.contact_name,d.trade,d.postal_code,coalesce(nullif(d.requested_start,''),nullif(d.urgency,''),'Nicht angegeben') as start into strict x from gewerkora_v2.jobs k join gewerkora_v2.request_contacts c on c.job_id=k.id join gewerkora_v2.test_request_details d on d.job_id=k.id where k.id=j;
 subject:='Gewerkora – Eingangsbestätigung '||n;
 fields:='Anfragenummer: '||n||E'\nProjekt: '||x.title||E'\nGewerk: '||x.trade||E'\nEinsatzort: '||x.postal_code||E'\nGewünschter Beginn: '||x.start;
 txt:='GEWERKORA'||E'\nIhr Projekt. Die passenden Fachbetriebe.\n\nGuten Tag '||x.contact_name||E',\n\nIhre Projektanfrage ist eingegangen.\n\n'||fields||E'\n\nWir prüfen Ihre Anforderungen. Die Anfrage ist unverbindlich. Es wurde kein Fachbetrieb beauftragt.\n\nMit freundlichen Grüßen\nIhr Gewerkora-Team\nhttps://gewerkora.com';
 html:='<!doctype html><html lang="de"><head><meta charset="utf-8"></head><body style="background:#f4f7f5;font-family:Arial,sans-serif;color:#17363d"><div style="max-width:620px;margin:20px auto;background:#fff;border-radius:12px;overflow:hidden"><div style="background:#17363d;color:white;padding:28px"><strong style="font-size:26px;color:#ffc65b;letter-spacing:2px">GEWERKORA</strong><p>Ihr Projekt. Die passenden Fachbetriebe.</p></div><div style="padding:24px;line-height:1.55"><h1 style="font-size:24px;color:#12665b">Ihre Projektanfrage ist eingegangen.</h1><p>Guten Tag '||gewerkora_erp.receipt_html_escape(x.contact_name)||',</p><p>vielen Dank für Ihre Anfrage.</p><div style="padding:16px;background:#eef5f1;border-radius:8px">'||replace(gewerkora_erp.receipt_html_escape(fields),E'\n','<br>')||'</div><p>Wir prüfen Ihre Anforderungen. Die Anfrage ist unverbindlich. Es wurde kein Fachbetrieb beauftragt.</p><p>Mit freundlichen Grüßen<br><strong>Ihr Gewerkora-Team</strong></p><p><a href="https://gewerkora.com">gewerkora.com</a></p></div></div></body></html>';
 insert into gewerkora_erp.receipt_mail_archive(job_id,revision,recipient,subject,text_body,html_body,inquiry_number) values(j,cfg.revision,cfg.recipient,subject,txt,html,n);
 return gewerkora_erp.case_number_info(j)||jsonb_build_object('id',j,'pilot',true,'guest',true,'replayed',false);
end $gw$;
revoke all on function gewerkora_erp.private_online_intake(text,text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.private_online_intake(text,text,jsonb) to service_role;
create function public.gw_private_online_intake(p_action text,p_access text,p_data jsonb default '{}'::jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.private_online_intake(p_action,p_access,p_data) $gw$;
revoke all on function public.gw_private_online_intake(text,text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_private_online_intake(text,text,jsonb) to service_role;
create or replace function gewerkora_erp.receipt_mail_claim(p_job uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare cfg gewerkora_erp.receipt_mail_settings%rowtype; a gewerkora_erp.receipt_mail_archive%rowtype;
begin
 if current_setting('role',true) is distinct from 'service_role' then raise exception 'Service only' using errcode='42501';end if;
 select * into cfg from gewerkora_erp.receipt_mail_settings where singleton for share;
 if not cfg.enabled or not gewerkora_erp.receipt_mail_gate() then return '{"claimed":false}';end if;
 update gewerkora_erp.receipt_mail_archive set state='sending',attempted_at=now()
 where job_id=p_job and state='pending' and revision=cfg.revision and recipient=cfg.recipient and queued_at>now()-interval '15 minutes'
 and (exists(select 1 from gewerkora_erp.public_test_intake_log where job_id=p_job) or exists(select 1 from gewerkora_erp.private_intake_access where job_id=p_job))
 returning * into a;
 if not found then return '{"claimed":false}';end if;
 return jsonb_build_object('claimed',true,'job_id',a.job_id,'recipient',a.recipient,'subject',a.subject,'text',a.text_body,'html',a.html_body);
end $gw$;
