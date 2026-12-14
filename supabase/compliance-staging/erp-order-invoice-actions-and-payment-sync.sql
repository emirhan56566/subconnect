-- Test invoice actions: one payment ledger and immutable reversal documents.
CREATE FUNCTION gewerkora_erp.invoice_test_action_record(p_job uuid,p_doc uuid,p_mode text,p_expected bigint,p_note text,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE orig gewerkora_billing.test_documents%rowtype; c gewerkora_billing.test_documents%rowtype; paid bigint; rev bigint; status_rev bigint; prev text; today date:=(now() at time zone 'Europe/Berlin')::date; stream text; body text:='%PDF-1.4'||chr(10); objs text[]; offs integer[]:=array[]::integer[]; i integer; xref integer; label text;
BEGIN
 IF p_actor IS NULL OR p_mode NOT IN ('paid','cancel','withdraw') OR p_note IS NULL OR length(btrim(p_note)) NOT BETWEEN 3 AND 250 THEN RAISE EXCEPTION 'Invalid invoice action'; END IF;
 IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.settings WHERE singleton AND staging_enabled) OR NOT EXISTS(SELECT 1 FROM gewerkora_billing.issuer_profile WHERE singleton AND NOT issuance_enabled) OR NOT EXISTS(SELECT 1 FROM gewerkora_billing.compliance_profile WHERE singleton AND NOT legal_release_enabled AND mediation_fee_policy='one_party_only') THEN RAISE EXCEPTION 'Test-only guard'; END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job FOR UPDATE;
 IF NOT FOUND OR gewerkora_erp.is_pilot_case(p_job) OR NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_invoices WHERE job_id=p_job AND document_id=p_doc) THEN RAISE EXCEPTION 'Linked test invoice required'; END IF;
 SELECT * INTO STRICT orig FROM gewerkora_billing.test_documents WHERE id=p_doc FOR UPDATE;
 IF orig.kind NOT IN ('invoice','replacement') OR EXISTS(SELECT 1 FROM gewerkora_billing.test_documents WHERE original_id=p_doc AND kind='cancellation') THEN RAISE EXCEPTION 'Invoice not active'; END IF;
 SELECT coalesce(sum(cents),0),coalesce(max(id),0) INTO paid,rev FROM gewerkora_erp.payment_entries WHERE document_id=p_doc;
 IF rev IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Payment changed; refresh first' USING errcode='40001'; END IF;
 SELECT status,id INTO prev,status_rev FROM gewerkora_admin_security.invoice_status_history WHERE document_id=p_doc ORDER BY id DESC LIMIT 1;
 IF p_mode='paid' THEN
  IF paid<0 OR paid>orig.gross_cents THEN RAISE EXCEPTION 'Payment reconciliation required'; END IF;
  IF paid<orig.gross_cents THEN INSERT INTO gewerkora_erp.payment_entries(document_id,actor_id,request_key,cents,effective_on,note) VALUES(p_doc,p_actor,gen_random_uuid(),orig.gross_cents-paid,today,btrim(p_note)); END IF;
  INSERT INTO gewerkora_admin_security.invoice_status_history(document_id,actor_id,previous_status,status,effective_date,note) VALUES(p_doc,p_actor,coalesce(prev,'draft'),'paid',today,btrim(p_note));
  RETURN jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'state','paid');
 END IF;
 IF paid<>0 OR EXISTS(SELECT 1 FROM gewerkora_erp.journal_document_links WHERE document_id=p_doc) THEN RAISE EXCEPTION 'Reconcile payments and journal first'; END IF;
 IF p_mode='withdraw' AND (EXISTS(SELECT 1 FROM gewerkora_admin_security.invoice_mail_attempts WHERE document_id=p_doc) OR coalesce(prev,'draft') IN ('sent','delivered','paid','part_paid','reminder_1','reminder_2','collection')) THEN RAISE EXCEPTION 'Withdrawal only before dispatch'; END IF;
 IF EXISTS(SELECT 1 FROM gewerkora_admin_security.invoice_mail_attempts a WHERE a.document_id=p_doc AND NOT EXISTS(SELECT 1 FROM gewerkora_admin_security.invoice_mail_events e WHERE e.attempt_id=a.id AND e.event IN ('accepted','rejected'))) THEN RAISE EXCEPTION 'Mail attempt requires reconciliation'; END IF;
 label:=case p_mode when 'withdraw' then 'Widerruf vor Versand' else 'Storno' end;
 c:=gewerkora_billing.make_test_document('erp-reverse-'||p_doc::text,'cancellation',-orig.gross_cents,p_doc,NULL,label||': '||btrim(p_note));
 IF c.net_cents IS DISTINCT FROM -orig.net_cents OR c.vat_cents IS DISTINCT FROM -orig.vat_cents THEN RAISE EXCEPTION 'Reversal mismatch'; END IF;
 -- All strings in the PDF are fixed or generated from validated internal numbers.
 stream:='BT /F1 22 Tf 48 780 Td (GEWERKORA - TESTBELEG) Tj 0 -35 Td (Test-Stornobeleg) Tj /F1 12 Tf 0 -36 Td ('||c.document_number||') Tj 0 -22 Td (Original: '||orig.document_number||') Tj 0 -22 Td (Datum: '||c.issue_date::text||') Tj 0 -22 Td ('||label||') Tj 0 -36 Td (Netto EUR: '||to_char(c.net_cents/100.0,'FM9999999990.00')||') Tj 0 -22 Td (USt EUR: '||to_char(c.vat_cents/100.0,'FM9999999990.00')||') Tj 0 -22 Td (Brutto EUR: '||to_char(c.gross_cents/100.0,'FM9999999990.00')||') Tj 0 -45 Td (Nur interne Simulation - keine Kundenrechnung.) Tj ET'||chr(10);
 objs:=array['<< /Type /Catalog /Pages 2 0 R >>','<< /Type /Pages /Kids [3 0 R] /Count 1 >>','<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>','<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>','<< /Length '||octet_length(stream)||' >>'||chr(10)||'stream'||chr(10)||stream||'endstream'];
 FOR i IN 1..array_length(objs,1) LOOP offs:=array_append(offs,octet_length(body));body:=body||i||' 0 obj'||chr(10)||objs[i]||chr(10)||'endobj'||chr(10);END LOOP;
 xref:=octet_length(body);body:=body||'xref'||chr(10)||'0 6'||chr(10)||'0000000000 65535 f '||chr(10);FOREACH i IN ARRAY offs LOOP body:=body||lpad(i::text,10,'0')||' 00000 n '||chr(10);END LOOP;
 INSERT INTO gewerkora_billing.test_artifacts(document_id,format,content) VALUES(c.id,'pdf_preview',convert_to(body||'trailer'||chr(10)||'<< /Size 6 /Root 1 0 R >>'||chr(10)||'startxref'||chr(10)||xref||chr(10)||'%%EOF'||chr(10),'UTF8'));
 INSERT INTO gewerkora_admin_security.invoice_status_history(document_id,actor_id,previous_status,status,effective_date,note) VALUES(p_doc,p_actor,coalesce(prev,'draft'),'cancelled',today,label||': '||btrim(p_note));
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.test_invoice.'||p_mode,p_doc);
 RETURN jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'state','cancelled','cancellation_id',c.id);
END $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.invoice_test_action_record(uuid,uuid,text,bigint,text,uuid) FROM public,anon,authenticated,service_role;

CREATE FUNCTION gewerkora_erp.invoice_test_action(p_job uuid,p_doc uuid,p_mode text,p_expected bigint,p_note text,p_confirm boolean) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN
 IF p_confirm IS DISTINCT FROM true OR auth.uid() IS NULL THEN RAISE EXCEPTION 'Confirmation required';END IF;
 RETURN gewerkora_erp.invoice_test_action_record(p_job,p_doc,p_mode,p_expected,p_note,auth.uid());
END $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.invoice_test_action(uuid,uuid,text,bigint,text,boolean) FROM public,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.invoice_test_action(uuid,uuid,text,bigint,text,boolean) TO authenticated;
CREATE FUNCTION public.gw_erp_invoice_test_action(p_job uuid,p_doc uuid,p_mode text,p_expected bigint,p_note text,p_confirm boolean) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.invoice_test_action(p_job,p_doc,p_mode,p_expected,p_note,p_confirm) $fn$;
REVOKE ALL ON FUNCTION public.gw_erp_invoice_test_action(uuid,uuid,text,bigint,text,boolean) FROM public,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.gw_erp_invoice_test_action(uuid,uuid,text,bigint,text,boolean) TO authenticated;

CREATE OR REPLACE FUNCTION gewerkora_admin_security.invoice_mail_payload(p_doc uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare d record;
begin
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only gate closed' using errcode='42501';end if;
 perform 1 from gewerkora_billing.test_documents where id=p_doc for update;
 if exists(select 1 from gewerkora_billing.test_documents c where c.original_id=p_doc and c.kind='cancellation') then raise exception 'Cancelled test invoice' using errcode='42501';end if;
 select t.document_number,t.gross_cents,a.sha256_hex,a.content into strict d from gewerkora_billing.test_documents t join gewerkora_billing.test_artifacts a on a.document_id=t.id and a.format='pdf_preview' where t.id=p_doc;
 if d.document_number !~ '^GW-TEST-[0-9]{4}-[0-9]{6}$' or d.sha256_hex<>encode(sha256(d.content),'hex') or octet_length(d.content) not between 5 and 2000000 or substring(d.content from 1 for 5)<>decode('255044462d','hex') then raise exception 'Invalid test archive';end if;
 return jsonb_build_object('test_only',true,'document_number',d.document_number,'gross_cents',d.gross_cents::text,'from','Gewerkora | Rechnungswesen <noreply@mail.gewerkora.com>','reply_to','rechnung@gewerkora.com','to','delivered@resend.dev','subject','[TEST] Gewerkora – '||d.document_number,'text','Guten Tag,'||chr(10)||chr(10)||'anbei erhalten Sie einen fiktiven Testbeleg zur technischen Prüfung des Gewerkora-Rechnungsversands. Kein Zahlungsanspruch. Keine echte Kundenrechnung.'||chr(10)||chr(10)||'Mit freundlichen Grüßen'||chr(10)||'Ihr Gewerkora-Team'||chr(10)||chr(10)||'GEWERKORA'||chr(10)||'Persönliche Fachbetriebsvermittlung'||chr(10)||'Bau · Handwerk · Gewerbe'||chr(10)||'rechnung@gewerkora.com · https://gewerkora.com','filename',d.document_number||'.pdf','pdf_sha256',d.sha256_hex);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_admin_security.invoice_status_add(p_document uuid, p_status text, p_date date, p_note text, p_expected bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); prev text; rev bigint; new_id bigint; linked_job uuid; payment_rev bigint; remaining bigint;
begin
 perform gewerkora_admin_security.require_lease();
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only gate closed' using errcode='42501';end if;
 select job_id into linked_job from gewerkora_erp.case_invoices where document_id=p_document;
 if linked_job is not null then perform 1 from gewerkora_v2.jobs where id=linked_job for update;end if;
 perform 1 from gewerkora_billing.test_documents where id=p_document and document_number ~ '^GW-TEST-[0-9]{4}-[0-9]{6}$' for update;
 if not found then raise exception 'Test document required' using errcode='42501';end if;
 if p_date is null or p_date>(now() at time zone 'Europe/Berlin')::date or p_note is null or length(btrim(p_note)) not between 3 and 1000 or p_status is null or p_status not in ('draft','open','sent','delivered','part_paid','paid','reminder_1','reminder_2','collection','disputed','cancelled') then raise exception 'Invalid manual status';end if;
 select id,status into rev,prev from gewerkora_admin_security.invoice_status_history where document_id=p_document order by id desc limit 1;
 if coalesce(rev,0) is distinct from p_expected then raise exception 'Status changed; refresh first' using errcode='40001';end if;
 if linked_job is not null then
 if exists(select 1 from gewerkora_billing.test_documents where original_id=p_document and kind='cancellation') then raise exception 'Invoice not active';end if;
 if p_status='cancelled' then raise exception 'Use order cancellation action';end if;
 if p_status='paid' then
  select coalesce(max(id),0) into payment_rev from gewerkora_erp.payment_entries where document_id=p_document;
  perform gewerkora_erp.invoice_test_action_record(linked_job,p_document,'paid',payment_rev,left(btrim(p_note),250),auth.uid());
  select max(id) into new_id from gewerkora_admin_security.invoice_status_history where document_id=p_document;
  return jsonb_build_object('recorded',true,'test_only',true,'status',p_status,'revision',new_id::text,'external_action',false);
 end if;
 if p_status='part_paid' then raise exception 'Record actual test payment in order first';end if;
 end if;
 insert into gewerkora_admin_security.invoice_status_history(document_id,actor_id,previous_status,status,effective_date,note) values(p_document,auth.uid(),coalesce(prev,'draft'),p_status,p_date,btrim(p_note)) returning id into new_id;
 return jsonb_build_object('recorded',true,'test_only',true,'status',p_status,'revision',new_id::text,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.commission_overview()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 return (with rows as materialized (select x.*,gewerkora_erp.is_pilot_case(x.job_id) pilot from gewerkora_erp.commission_rows() x)
 select jsonb_build_object('test_only',true,'verified_billing',false,
 'planned_gross_cents',coalesce(sum(plan_gross_cents) filter(where not pilot and commission_state in ('planned','closed_planned')),0)::text,
 'pilot_planned_gross_cents',coalesce(sum(plan_gross_cents) filter(where pilot and commission_state in ('planned','closed_planned')),0)::text,
 'invoiced_net_cents',coalesce(sum(net_cents) filter(where commission_state in ('invoiced','partial','paid')),0)::text,
 'invoiced_gross_cents',coalesce(sum(gross_cents) filter(where commission_state in ('invoiced','partial','paid')),0)::text,
 'fully_paid_gross_cents',coalesce(sum(gross_cents) filter(where commission_state='paid'),0)::text,
 'paid_gross_cents',coalesce(sum(paid_cents) filter(where commission_state in ('invoiced','partial','paid')),0)::text,
 'open_gross_cents',coalesce(sum(open_cents),0)::text,
 'closed_missing',count(*) filter(where commission_state='missing'),
 'legacy_count',count(*) filter(where legacy_cents is not null),'conflicts',count(*) filter(where conflict),
 'total',count(*),
 'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.title,x.job_id),'[]'::jsonb) from (select job_id,title,stage,job_status,plan_gross_cents::text plan_gross_cents,legacy_cents::text legacy_cents,legacy_status,document_id,document_number,net_cents::text net_cents,gross_cents::text gross_cents,paid_cents::text paid_cents,open_cents::text open_cents,commission_state,mail_state,conflict,pilot from rows order by title,job_id limit 200)x),
 'unlinked_documents',(select coalesce(jsonb_agg(to_jsonb(x) order by x.document_number),'[]'::jsonb) from (select d.document_number,d.kind,d.gross_cents::text gross_cents,exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') cancelled from gewerkora_billing.test_documents d where d.kind in ('invoice','replacement') and not exists(select 1 from gewerkora_erp.case_invoices l where l.document_id=d.id) order by d.created_at desc limit 100)x))
 from rows);
end $function$;
