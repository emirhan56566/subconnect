CREATE FUNCTION gewerkora_erp.trial_pdf83(p_number text, p_case text, p_issue date, p_due date, p_gross bigint, p_net bigint, p_vat bigint)
 RETURNS bytea
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare stream text; body text:='%PDF-1.4'||chr(10); objs text[]; offs int[]:=array[]::int[]; i int; xref int; gross text; net text; vat text;
begin
 if p_number !~ '^GW-PROBE-[0-9]{4}-[0-9]{6}$' or p_case !~ '^(GW-V-[0-9]{6,19}|AN-[0-9]{4}-[0-9]{6,19} / AU-[0-9]{4}-[0-9]{6,19})$' or p_gross<=0 or p_net<0 or p_vat<0 or p_gross<>p_net+p_vat then raise exception 'Invalid synthetic PDF fields';end if;
 gross:=to_char(p_gross::numeric/100,'FM999999990.00');net:=to_char(p_net::numeric/100,'FM999999990.00');vat:=to_char(p_vat::numeric/100,'FM999999990.00');
 stream:='0.08 0.14 0.20 rg 0 716 595 126 re f'||chr(10)||
 'BT /F2 30 Tf 1 1 1 rg 42 785 Td (GEWERKORA) Tj ET'||chr(10)||
 'BT /F1 12 Tf 1 1 1 rg 42 760 Td (Persoenliche Fachbetriebsvermittlung) Tj ET'||chr(10)||
 'BT /F1 10 Tf 1 1 1 rg 42 740 Td (Bau | Handwerk | Gewerbe) Tj ET'||chr(10)||
 '0.94 0.90 0.81 rg 42 676 511 28 re f'||chr(10)||
 'BT /F2 11 Tf 0.08 0.14 0.20 rg 54 685 Td (TESTBELEG - KEINE GUELTIGE RECHNUNG) Tj ET'||chr(10)||
 'BT /F2 24 Tf 42 642 Td (Musterrechnung) Tj ET'||chr(10)||
 'BT /F1 12 Tf 42 615 Td ('||p_number||') Tj ET'||chr(10)||
 'BT /F1 11 Tf 42 592 Td (Testvorgang: '||p_case||') Tj ET'||chr(10)||
 'BT /F1 11 Tf 42 574 Td (Belegdatum: '||to_char(p_issue,'YYYY-MM-DD')||' | Testfaelligkeit: '||to_char(p_due,'YYYY-MM-DD')||') Tj ET'||chr(10)||
 'BT /F2 10 Tf 42 532 Td (Rechnungssteller - fiktiv) Tj ET'||chr(10)||
 'BT /F1 11 Tf 42 514 Td (Gewerkora Musterbetrieb) Tj ET'||chr(10)||
 'BT /F1 11 Tf 42 496 Td (Musterweg 1, 12345 Musterstadt) Tj ET'||chr(10)||
 'BT /F2 10 Tf 306 532 Td (Empfaenger - fiktiv) Tj ET'||chr(10)||
 'BT /F1 11 Tf 306 514 Td (Musterfirma GmbH) Tj ET'||chr(10)||
 'BT /F1 11 Tf 306 496 Td (Beispielweg 2, 12345 Musterstadt) Tj ET'||chr(10)||
 '0.08 0.14 0.20 rg 42 421 511 28 re f'||chr(10)||
 'BT /F2 11 Tf 1 1 1 rg 54 431 Td (Leistung) Tj ET'||chr(10)||
 'BT /F2 11 Tf 405 431 Td (Betrag EUR) Tj ET'||chr(10)||
 'BT /F1 11 Tf 0.08 0.14 0.20 rg 54 397 Td (Fiktive Vermittlungsleistung) Tj ET'||chr(10)||
 'BT /F1 11 Tf 405 397 Td ('||net||') Tj ET'||chr(10)||
 'BT /F1 11 Tf 306 351 Td (Netto) Tj ET'||chr(10)||
 'BT /F1 11 Tf 405 351 Td ('||net||') Tj ET'||chr(10)||
 'BT /F1 11 Tf 306 330 Td (USt. 19 %) Tj ET'||chr(10)||
 'BT /F1 11 Tf 405 330 Td ('||vat||') Tj ET'||chr(10)||
 '0.91 0.94 0.96 rg 42 279 511 36 re f'||chr(10)||
 'BT /F2 13 Tf 0.08 0.14 0.20 rg 54 292 Td (Gesamtbetrag inkl. USt.) Tj ET'||chr(10)||
 'BT /F2 13 Tf 405 292 Td ('||gross||' EUR) Tj ET'||chr(10)||
 'BT /F2 11 Tf 42 244 Td (Kein Zahlungsanspruch. Keine Zahlung ausloesen.) Tj ET'||chr(10)||
 'BT /F1 10 Tf 42 223 Td (Nur interne technische Simulation. Keine Kundenrechnung.) Tj ET'||chr(10)||
 'BT /F2 12 Tf 42 82 Td (GEWERKORA | Rechnungswesen) Tj ET'||chr(10)||
 'BT /F1 10 Tf 42 65 Td (rechnung@gewerkora.com | gewerkora.com) Tj ET'||chr(10);
 objs:=array['<< /Type /Catalog /Pages 2 0 R >>','<< /Type /Pages /Kids [3 0 R] /Count 1 >>','<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R /F2 5 0 R >> >> /Contents 6 0 R >>','<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>','<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>','<< /Length '||octet_length(stream)||' >>'||chr(10)||'stream'||chr(10)||stream||'endstream'];
 for i in 1..array_length(objs,1) loop offs:=array_append(offs,octet_length(body));body:=body||i||' 0 obj'||chr(10)||objs[i]||chr(10)||'endobj'||chr(10);end loop;
 xref:=octet_length(body);body:=body||'xref'||chr(10)||'0 7'||chr(10)||'0000000000 65535 f '||chr(10);
 foreach i in array offs loop body:=body||lpad(i::text,10,'0')||' 00000 n '||chr(10);end loop;
 return convert_to(body||'trailer'||chr(10)||'<< /Size 7 /Root 1 0 R >>'||chr(10)||'startxref'||chr(10)||xref||chr(10)||'%%EOF'||chr(10),'UTF8');
end $function$

;
revoke all on function gewerkora_erp.trial_pdf83(text,text,date,date,bigint,bigint,bigint) from public,anon,authenticated,service_role;

create table gewerkora_erp.invoice_trials83(
 id bigint generated always as identity primary key,
 job uuid not null references gewerkora_v2.jobs(id) on delete cascade,
 actor uuid not null, gross bigint not null check(gross between 1 and 999999999),
 issued date not null, due_on date not null, pdf bytea,
 approved timestamptz, dispatched timestamptz, paid timestamptz, retired timestamptz,
 check(dispatched is null or approved is not null),check(paid is null or dispatched is not null)
);
create index trial83_job on gewerkora_erp.invoice_trials83(job);
create unique index trial83_open on gewerkora_erp.invoice_trials83(job,actor) where retired is null;
alter table gewerkora_erp.invoice_trials83 enable row level security;
revoke all on gewerkora_erp.invoice_trials83 from public,anon,authenticated,service_role;

create function gewerkora_erp.trial83(p_job uuid,p_action text,p_id bigint,p_gross bigint,p_due date,p_confirm boolean)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare
 a uuid:=auth.uid(); t gewerkora_erp.invoice_trials83%rowtype;
 today date:=(now() at time zone 'Europe/Berlin')::date;
 net bigint; nr text; plan bigint;
begin
 perform gewerkora_admin_security.require_lease();
 if a is null or not exists(select from gewerkora_v2.settings where singleton and staging_enabled)
 or not exists(select from gewerkora_billing.issuer_profile where singleton and not issuance_enabled)
 then raise exception 'Test-only guard' using errcode='42501';end if;
 if not exists(select from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Invalid case';end if;
 perform pg_advisory_xact_lock(hashtextextended('trial83:'||p_job::text,0));
 select * into t from gewerkora_erp.invoice_trials83 where job=p_job and actor=a and retired is null;
 select gross_cents into plan from gewerkora_erp.fee_plans where job_id=p_job order by id desc limit 1;
 if p_action is distinct from 'read' then
  if p_confirm is not true or t.id is distinct from p_id then raise exception 'Version changed';end if;
  if p_action='create' and t.id is null then
   if p_due is null or p_due<today or p_due>today+365 then raise exception 'Invalid test due date';end if;
   if p_gross is null or p_gross not between 1 and 999999999 then raise exception 'Betrag oder Limit prüfen';end if;
   insert into gewerkora_erp.invoice_trials83(job,actor,gross,issued,due_on) values(p_job,a,p_gross,today,p_due) returning * into t;
   if t.id>999999 then raise exception 'Test-only guard';end if;
   net:=(t.gross*100+59)/119;
   nr:='GW-PROBE-'||to_char(today,'YYYY')||'-'||lpad(t.id::text,6,'0');
   update gewerkora_erp.invoice_trials83 set pdf=gewerkora_erp.trial_pdf83(nr,'GW-V-'||lpad(t.id::text,6,'0'),today,p_due,t.gross,net,t.gross-net) where id=t.id returning * into t;
  elsif t.id is null then raise exception 'Version changed';
  elsif p_action='approve' and t.approved is null and t.pdf is not null then
   update gewerkora_erp.invoice_trials83 set approved=now() where id=t.id returning * into t;
  elsif p_action='send' and t.approved is not null and t.dispatched is null then
   update gewerkora_erp.invoice_trials83 set dispatched=now() where id=t.id returning * into t;
  elsif p_action='pay' and t.dispatched is not null and t.paid is null then
   update gewerkora_erp.invoice_trials83 set paid=now() where id=t.id returning * into t;
  elsif p_action='reset' then
   update gewerkora_erp.invoice_trials83 set retired=now() where id=t.id;
   t:=null;
  else raise exception 'Version changed';end if;
 end if;
 return jsonb_build_object('test_only',true,'external_action',false,'id',t.id,'gross',t.gross,'plan',plan,'today',today,'due',coalesce(t.due_on,today+14),
 'number','GW-PROBE-'||to_char(t.issued,'YYYY')||'-'||lpad(t.id::text,6,'0'),'pdf',encode(t.pdf,'base64'),
 'state',case when t.paid is not null then 'paid' when t.dispatched is not null then 'sent' when t.approved is not null then 'approved' when t.id is not null then 'draft' else 'empty' end);
end $$;
revoke all on function gewerkora_erp.trial83(uuid,text,bigint,bigint,date,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.trial83(uuid,text,bigint,bigint,date,boolean) to authenticated;
create function public.gw_invoice_trial83(p_job uuid,p_action text,p_id bigint,p_gross bigint,p_due date,p_confirm boolean)
returns jsonb language sql security invoker set search_path=pg_catalog as $$
 select gewerkora_erp.trial83(p_job,p_action,p_id,p_gross,p_due,p_confirm)
$$;
revoke all on function public.gw_invoice_trial83(uuid,text,bigint,bigint,date,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_invoice_trial83(uuid,text,bigint,bigint,date,boolean) to authenticated;
