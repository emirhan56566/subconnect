CREATE TABLE gewerkora_erp.customer_budget_versions(
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),
 payload jsonb NOT NULL,
 actor_id uuid NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX customer_budget_versions_job_idx ON gewerkora_erp.customer_budget_versions(job_id,id DESC);
ALTER TABLE gewerkora_erp.customer_budget_versions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.customer_budget_versions FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION gewerkora_erp.budget_checks(p jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS $fn$
 SELECT jsonb_build_object(
 'budget',coalesce(CASE p->>'mode' WHEN 'fixed' THEN p->>'min_cents'<>'' AND p->>'basis' IN ('gross','net','unknown') WHEN 'range' THEN p->>'min_cents'<>'' AND p->>'max_cents'<>'' AND p->>'basis' IN ('gross','net','unknown') WHEN 'open' THEN length(btrim(p->>'reason'))>=3 WHEN 'offer' THEN length(btrim(p->>'reason'))>=3 ELSE false END,false),
 'start',coalesce(p->>'start'<>'' OR (p->>'timing' IN ('flexible','urgent','open','agreement') AND length(btrim(p->>'reason'))>=3),false),
 'end',coalesce(p->>'end'<>'' OR (p->>'timing' IN ('flexible','urgent','open','agreement') AND length(btrim(p->>'reason'))>=3),false),
 'timing',coalesce(p->>'timing' IN ('fixed','flexible','urgent','open','agreement') AND (p->>'timing'<>'fixed' OR (p->>'start'<>'' AND p->>'end'<>'')) AND (p->>'offer_due'<>'' OR length(btrim(p->>'reason'))>=3),false),
 'customer',coalesce(p->>'confirmed'='true' AND p->>'confirmed_on'<>'' AND length(btrim(p->>'reason'))>=3 AND (p->>'basis'<>'unknown' OR length(btrim(p->>'reason'))>=3),false))
$fn$;
CREATE FUNCTION gewerkora_erp.budget_snapshot(p_job uuid) RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT jsonb_build_object('revision',coalesce(v.id::text,'0'),'payload',v.payload,'created_at',v.created_at,'checks',gewerkora_erp.budget_checks(v.payload),'ready',coalesce((SELECT bool_and(value='true'::jsonb) FROM jsonb_each(gewerkora_erp.budget_checks(v.payload))),false)) FROM (SELECT 1) z LEFT JOIN LATERAL(SELECT * FROM gewerkora_erp.customer_budget_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1)v ON true
$fn$;
CREATE FUNCTION gewerkora_erp.budget_record(p_job uuid,p_expected bigint,p_data jsonb,p_finish boolean,p_actor uuid) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE old gewerkora_erp.customer_budget_versions%rowtype; p jsonb; k text; v text; mn bigint; mx bigint; st jsonb; step jsonb; rev bigint; d date;
BEGIN
 IF p_actor IS NULL OR p_expected IS NULL OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR length(p_data::text)>7000 THEN RAISE EXCEPTION 'Invalid budget data';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Case required';END IF;
 IF EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active') THEN RAISE EXCEPTION 'Case is archived';END IF;
 SELECT * INTO old FROM gewerkora_erp.customer_budget_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 IF coalesce(old.id,0)<>p_expected THEN RAISE EXCEPTION 'Budget version changed' USING ERRCODE='40001';END IF;
 p:='{}'::jsonb;
 FOREACH k IN ARRAY ARRAY['mode','min_cents','max_cents','basis','financial_notes','start','end','offer_due','latest_start','timing','reason','confirmed_on'] LOOP
 v:=btrim(coalesce(p_data->>k,''));IF length(v)>(CASE WHEN k IN ('reason','financial_notes') THEN 1500 ELSE 40 END) THEN RAISE EXCEPTION 'Invalid budget data';END IF;p:=p||jsonb_build_object(k,v);
 END LOOP;
 p:=p||jsonb_build_object('confirmed',coalesce(p_data->>'confirmed'='true',false));
 IF p->>'mode' NOT IN ('','fixed','range','open','offer') OR p->>'basis' NOT IN ('','gross','net','unknown') OR p->>'timing' NOT IN ('','fixed','flexible','urgent','open','agreement') THEN RAISE EXCEPTION 'Invalid budget data';END IF;
 FOREACH k IN ARRAY ARRAY['min_cents','max_cents'] LOOP v:=p->>k;IF v<>'' AND (v !~ '^[0-9]{1,11}$' OR v::numeric NOT BETWEEN 1 AND 10000000000) THEN RAISE EXCEPTION 'Invalid budget amount';END IF;END LOOP;
 IF p->>'mode' NOT IN ('fixed','range') THEN p:=p||jsonb_build_object('min_cents','','max_cents','','basis','');ELSIF p->>'mode'='fixed' THEN p:=p||jsonb_build_object('max_cents','');END IF;
 mn:=nullif(p->>'min_cents','')::bigint;mx:=nullif(p->>'max_cents','')::bigint;
 IF mn>mx THEN RAISE EXCEPTION 'Invalid budget range';END IF;
 FOREACH k IN ARRAY ARRAY['start','end','offer_due','latest_start','confirmed_on'] LOOP v:=p->>k;IF v<>'' THEN IF v !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN RAISE EXCEPTION 'Invalid budget date';END IF;d:=v::date;IF d NOT BETWEEN '2000-01-01'::date AND '2100-12-31'::date THEN RAISE EXCEPTION 'Invalid budget date';END IF;END IF;END LOOP;
 IF nullif(p->>'start','')::date>nullif(p->>'end','')::date OR nullif(p->>'start','')::date>nullif(p->>'latest_start','')::date OR nullif(p->>'latest_start','')::date>nullif(p->>'end','')::date OR nullif(p->>'confirmed_on','')::date>(now() AT TIME ZONE 'Europe/Berlin')::date THEN RAISE EXCEPTION 'Invalid budget date order';END IF;
 IF p_finish AND NOT coalesce((SELECT bool_and(value='true'::jsonb) FROM jsonb_each(gewerkora_erp.budget_checks(p))),false) THEN RAISE EXCEPTION 'Budget clarification incomplete';END IF;
 IF old.payload IS DISTINCT FROM p THEN INSERT INTO gewerkora_erp.customer_budget_versions(job_id,payload,actor_id) VALUES(p_job,p,p_actor) RETURNING id INTO rev;INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.budget.version',p_job);ELSE rev:=old.id;END IF;
 IF p_finish THEN st:=gewerkora_erp.process_state(p_job);SELECT x INTO STRICT step FROM jsonb_array_elements(st->'steps')x WHERE x->>'key'='budget_review';IF NOT (step->>'done')::boolean THEN PERFORM gewerkora_erp.process_write_record(p_job,'budget_review','confirm',step->>'hash','Kundenabstimmung zu Budget und Terminen dokumentiert: '||(p->>'confirmed_on'),NULL,p_actor);END IF;END IF;
 RETURN jsonb_build_object('recorded',true,'external_action',false,'revision',rev::text,'confirmed',p_finish);
END $fn$;
CREATE FUNCTION gewerkora_erp.budget_save(p_job uuid,p_expected bigint,p_data jsonb,p_finish boolean) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.budget_record(p_job,p_expected,p_data,p_finish,auth.uid());END $fn$;
CREATE FUNCTION public.gw_erp_budget_save(p_job uuid,p_expected bigint,p_data jsonb,p_finish boolean) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.budget_save(p_job,p_expected,p_data,p_finish) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.budget_checks(jsonb),gewerkora_erp.budget_snapshot(uuid),gewerkora_erp.budget_record(uuid,bigint,jsonb,boolean,uuid),gewerkora_erp.budget_save(uuid,bigint,jsonb,boolean),public.gw_erp_budget_save(uuid,bigint,jsonb,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.budget_save(uuid,bigint,jsonb,boolean),public.gw_erp_budget_save(uuid,bigint,jsonb,boolean) TO authenticated;
CREATE FUNCTION gewerkora_erp.budget_timing_text(p_job uuid) RETURNS text LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT coalesce((SELECT 'Kundenwunsch (Budget/Termin-Version '||id||'): Beginn '||coalesce(nullif(payload->>'start',''),'offen')||'; Fertigstellung '||coalesce(nullif(payload->>'end',''),'offen')||'; Angebotsfrist '||coalesce(nullif(payload->>'offer_due',''),'offen')||'; spätester Beginn '||coalesce(nullif(payload->>'latest_start',''),'offen')||'; Terminverbindlichkeit: '||CASE payload->>'timing' WHEN 'fixed' THEN 'verbindlich gewünscht' WHEN 'flexible' THEN 'flexibel' WHEN 'urgent' THEN 'schnellstmöglich' WHEN 'agreement' THEN 'nach Absprache' ELSE 'offen' END FROM gewerkora_erp.customer_budget_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1),'')
$fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.budget_timing_text(uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION gewerkora_erp.process_state(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE j gewerkora_v2.jobs%rowtype; nums jsonb; snap jsonb; contact_data jsonb; request_data jsonb; contact_ok boolean; candidate_data jsonb; candidate_count bigint; qualified boolean; qualified_available boolean; contacted boolean; offer_data jsonb; offer_count bigint; award_data jsonb; doc_data jsonb; proof_data jsonb; proof_doc boolean; report_doc boolean; offer_doc boolean; contract_doc boolean; drafts bigint; fee_data jsonb; invoice_data jsonb; active_invoice boolean; approved boolean; sent boolean; paid boolean; payment_revision text; support_data jsonb; open_support bigint; open_tasks bigint; step_rows jsonb; out_rows jsonb; basis_hash text; preclose boolean; closed boolean; close_review record; n int; done int; phase_done int; nxt jsonb; pilot boolean; schedule_data jsonb; activity_data jsonb; offer_amount text; offer_label text; commission_ref text; lv_rev bigint; lv_payload jsonb; lv_basis jsonb; lv_hash text; lv_review bigint; lv_customer bigint; lv_ok boolean; lv_current_approved boolean; budget_data jsonb;
BEGIN
 SELECT * INTO STRICT j FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct');
 budget_data:=gewerkora_erp.budget_snapshot(p_job); nums:=gewerkora_erp.case_number_info(p_job); snap:=gewerkora_erp.order_close_snapshot(p_job);pilot:=gewerkora_erp.is_pilot_case(p_job);
 SELECT to_jsonb(c),length(btrim(c.contact_name))>0 AND (c.contact_email IS NOT NULL OR c.contact_phone IS NOT NULL) INTO contact_data,contact_ok FROM gewerkora_v2.request_contacts c WHERE c.job_id=p_job;
 SELECT to_jsonb(r) INTO request_data FROM gewerkora_v2.test_request_details r WHERE r.job_id=p_job;
 SELECT to_jsonb(s) INTO schedule_data FROM gewerkora_erp.process_schedules s WHERE s.job_id=p_job;
 SELECT o.amount_cents::text INTO offer_amount FROM gewerkora_v2.awards a JOIN gewerkora_v2.offers o ON o.id=a.offer_id WHERE a.job_id=p_job;
 SELECT id::text INTO commission_ref FROM gewerkora_v2.commissions WHERE job_id=p_job ORDER BY created_at DESC LIMIT 1;
 SELECT count(*),coalesce(bool_or(q.qualification='reviewed' AND length(btrim(q.evidence))>0),false),coalesce(bool_or(q.qualification='reviewed' AND length(btrim(q.evidence))>0 AND q.capacity='available'),false),coalesce(bool_or(c.status IN ('contacted','interested','declined','shortlisted')),false),coalesce(jsonb_agg(jsonb_build_array(c.id,c.status,to_jsonb(q)) ORDER BY c.id),'[]'::jsonb) INTO candidate_count,qualified,qualified_available,contacted,candidate_data FROM gewerkora_v2.case_candidates c LEFT JOIN gewerkora_v2.candidate_checks q ON q.candidate_id=c.id WHERE c.job_id=p_job;
 SELECT count(*),coalesce(jsonb_agg(to_jsonb(o) ORDER BY o.id),'[]'::jsonb) INTO offer_count,offer_data FROM gewerkora_v2.offers o WHERE o.job_id=p_job;
 SELECT to_jsonb(a) INTO award_data FROM gewerkora_v2.awards a WHERE a.job_id=p_job;
 WITH latest AS (SELECT DISTINCT ON(document_id) id,document_id,kind,state,title FROM gewerkora_erp.order_doc_versions WHERE job_id=p_job ORDER BY document_id,id DESC)
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.document_id),'[]'::jsonb),coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.document_id) FILTER(WHERE kind IN ('mediation_evidence','service_evidence','completion_report')),'[]'::jsonb),
 count(*) FILTER(WHERE state='draft'),coalesce(bool_or(kind IN ('mediation_evidence','service_evidence','completion_report') AND state='reviewed'),false),coalesce(bool_or(kind='completion_report' AND state='reviewed'),false),coalesce(bool_or(kind='offer' AND state='reviewed'),false),coalesce(bool_or(kind IN ('mediation_agreement','commission_agreement','order_confirmation') AND state='reviewed'),false)
 INTO doc_data,proof_data,drafts,proof_doc,report_doc,offer_doc,contract_doc FROM latest x;
 SELECT to_jsonb(f) INTO fee_data FROM gewerkora_erp.fee_plans f WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 SELECT jsonb_build_object('id',d.id,'number',d.document_number,'gross_cents',d.gross_cents::text,'due_on',l.due_on,'cancelled',exists(SELECT 1 FROM gewerkora_billing.test_documents c WHERE c.original_id=d.id AND c.kind='cancellation'),'created_at',d.created_at) INTO invoice_data FROM gewerkora_erp.case_invoices l JOIN gewerkora_billing.test_documents d ON d.id=l.document_id WHERE l.job_id=p_job;
 active_invoice:=invoice_data IS NOT NULL AND NOT coalesce((invoice_data->>'cancelled')::boolean,true);
 SELECT exists(SELECT 1 FROM gewerkora_admin_security.approval_events a WHERE a.target_id=(invoice_data->>'id')::uuid AND a.kind='test_invoice_review' AND a.outcome='test_review_only') INTO approved;
 SELECT exists(SELECT 1 FROM gewerkora_admin_security.invoice_status_history h WHERE h.document_id=(invoice_data->>'id')::uuid AND h.status IN ('sent','delivered')) OR exists(SELECT 1 FROM gewerkora_admin_security.invoice_mail_attempts a JOIN gewerkora_admin_security.invoice_mail_events e ON e.attempt_id=a.id WHERE a.document_id=(invoice_data->>'id')::uuid AND e.event='accepted' AND NOT EXISTS(SELECT 1 FROM gewerkora_admin_security.invoice_mail_events e2 WHERE e2.attempt_id=a.id AND e2.delivery_status IN ('bounced','failed','complained','canceled','suppressed'))) INTO sent;
 SELECT coalesce(sum(cents),0)=(invoice_data->>'gross_cents')::bigint,coalesce(max(id),0)::text INTO paid,payment_revision FROM gewerkora_erp.payment_entries WHERE document_id=(invoice_data->>'id')::uuid;
 SELECT count(*) FILTER(WHERE coalesce(e.state,'open')<>'resolved'),coalesce(jsonb_agg(jsonb_build_array(t.id,e.id,e.state) ORDER BY t.id),'[]'::jsonb) INTO open_support,support_data FROM gewerkora_erp.support_tickets t LEFT JOIN LATERAL(SELECT id,state FROM gewerkora_erp.support_events WHERE ticket_id=t.id ORDER BY id DESC LIMIT 1)e ON true WHERE t.job_id=p_job;
 SELECT count(*) INTO open_tasks FROM gewerkora_v2.case_tasks WHERE job_id=p_job AND done_at IS NULL;
 SELECT id,payload INTO lv_rev,lv_payload FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 lv_basis:=coalesce(to_jsonb(lv_rev::text),'null'::jsonb);
 lv_hash:=encode(sha256(convert_to(lv_basis::text,'UTF8')),'hex');
 SELECT e.id INTO lv_review FROM (SELECT * FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key='lv_review' ORDER BY id DESC LIMIT 1)e WHERE action='confirm' AND evidence_hash=lv_hash;
 SELECT e.id INTO lv_customer FROM (SELECT * FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key='lv_customer' ORDER BY id DESC LIMIT 1)e WHERE action='confirm' AND evidence_hash=lv_hash;
 lv_ok:=coalesce(lv_rev IS NOT NULL AND length(btrim(lv_payload->>'description'))>0 AND jsonb_array_length(lv_payload->'positions')>0,false);
 WITH definitions(ord,phase_no,phase_key,phase_title,step_key,title,guide,tab,mode,eligible,basis) AS (VALUES
(1,1,'intake','Anfrageeingang','request','Anfrage erfasst','Vorgang muss tatsächlich in der Datenbank vorhanden sein.','overview','auto',coalesce((true),false),coalesce((to_jsonb(j.created_at)),'null'::jsonb)),
(2,1,'intake','Anfrageeingang','inquiry_number','Anfragenummer vergeben','Die Nummer wird automatisch aus der Vorgangsnummerierung übernommen.','overview','auto',coalesce((nums->>'inquiry_number' is not null),false),coalesce((nums->'inquiry_number'),'null'::jsonb)),
(3,1,'intake','Anfrageeingang','contact','Kontaktdaten aufgenommen','Name und erreichbaren Kontakt erfassen; bloße Existenz ist noch keine Identitätsprüfung.','customer','auto',coalesce((contact_ok),false),coalesce((contact_data),'null'::jsonb)),
(4,2,'qualification','Anfrageprüfung','customer_review','Kundendaten geprüft','Identität und Erreichbarkeit plausibilisieren, Rückfragen klären und Ergebnis dokumentieren.','customer','manual',coalesce((contact_ok),false),coalesce((contact_data),'null'::jsonb)),
(5,2,'qualification','Anfrageprüfung','scope_review','Leistungsumfang geklärt','Gewerk, Leistungsbeschreibung und Ort mit dem Auftraggeber klären.','scope','manual',coalesce((true),false),coalesce((jsonb_build_array(j.title,j.sector,j.region,j.public_description)),'null'::jsonb)),
(6,2,'qualification','Anfrageprüfung','budget_review','Budget und Termine geklärt','Budget, Starttermin und Frist bestätigen oder begründet als noch offen vereinbaren.','budget','manual',coalesce((budget_data->>'ready')::boolean,false),jsonb_build_array(budget_data->'revision',j.budget_cents,j.deadline,request_data)),
(7,2,'qualification','Anfrageprüfung','lv_created','Leistungsverzeichnis erstellt','Kundenanforderungen und mindestens eine konkrete Leistungsposition im Leistungsverzeichnis erfassen.','scope','auto',lv_ok,lv_basis),
(8,2,'qualification','Anfrageprüfung','lv_review','Leistungspositionen auf Vollständigkeit geprüft','Mengen, Materialien, Ausschlüsse und offene Fragen kontrollieren. Unbekannte Angaben ausdrücklich kennzeichnen.','scope','manual',lv_ok,lv_basis),
(9,2,'qualification','Anfrageprüfung','lv_customer','Kundenanforderungen bestätigt','Tatsächliche Abstimmung mit dem Kunden dokumentieren; keine automatische Zustimmung.','scope','manual',lv_ok,lv_basis),
(10,2,'qualification','Anfrageprüfung','lv_approved','Leistungsverzeichnis intern freigegeben','Nach Vollständigkeitsprüfung und Kundenabstimmung aktuelle Version intern freigeben. Kein externer Versand.','scope','manual',lv_ok AND lv_review IS NOT NULL AND lv_customer IS NOT NULL,jsonb_build_array(lv_basis,lv_review,lv_customer)),
(11,3,'research','Fachbetriebsrecherche','candidates','Geeignete Fachbetriebe erfasst','Mindestens einen passenden Fachbetrieb im Vorgang recherchieren und zuordnen.','partners','auto',coalesce((candidate_count>0),false),coalesce((candidate_data),'null'::jsonb)),
(12,3,'research','Fachbetriebsrecherche','qualification_review','Qualifikationen geprüft','Mindestens einen geeigneten Betrieb mit geprüftem Nachweis erfassen; die fachliche Eignung zusätzlich prüfen.','partners','manual',coalesce((qualified),false),coalesce((candidate_data),'null'::jsonb)),
(13,3,'research','Fachbetriebsrecherche','capacity','Verfügbarkeit bestätigt','Beim geeigneten, geprüften Betrieb die bestätigte Kapazität dokumentieren.','partners','auto',coalesce((qualified_available),false),coalesce((candidate_data),'null'::jsonb)),
(14,4,'contact','Kontaktaufnahme','contacted','Kontaktaufnahme dokumentiert','Fachbetrieb kontaktieren und Status auf kontaktiert, interessiert, abgelehnt oder Vorauswahl setzen.','partners','auto',coalesce((contacted),false),coalesce((candidate_data),'null'::jsonb)),
(15,4,'contact','Kontaktaufnahme','response','Rückmeldungen dokumentiert','Tatsächliche Rückmeldungen mit Datum und Inhalt festhalten.','communication','manual',coalesce((contacted),false),coalesce((candidate_data),'null'::jsonb)),
(16,4,'contact','Kontaktaufnahme','offers','Angebot hinterlegt','Mindestens ein Angebot erfassen oder geprüften Angebotsentwurf als Nachweis hinterlegen.','offers','auto',coalesce((offer_count>0 or offer_doc),false),coalesce((jsonb_build_array(offer_data,doc_data)),'null'::jsonb)),
(17,5,'selection','Angebotsvergleich & Auswahl','compare','Angebote verglichen','Preis, Leistungsumfang, Qualifikation und Kapazität vergleichen; bei Einzelangebot Auswahl begründen.','offers','manual',coalesce((offer_count>0 or offer_doc),false),coalesce((jsonb_build_array(offer_data,candidate_data,doc_data,lv_basis,budget_data->'revision')),'null'::jsonb)),
(18,5,'selection','Angebotsvergleich & Auswahl','decision','Kundenentscheidung dokumentiert','Auswahlentscheidung des Kunden mit Nachweis festhalten. Keine automatische Auftragsvergabe.','offers','manual',coalesce((offer_count>0 or offer_doc),false),coalesce((jsonb_build_array(offer_data,candidate_data,award_data,lv_basis,budget_data->'revision')),'null'::jsonb)),
(19,6,'contract','Auftrag & Verträge','order_number','Auftragsnummer vergeben','Anfrage intern in einen Auftrag übernehmen oder manuell anlegen.','overview','auto',coalesce((nums->>'order_number' is not null),false),coalesce((nums->'order_number'),'null'::jsonb)),
(20,6,'contract','Auftrag & Verträge','contract_review','Vertragsgrundlagen geprüft','Vermittlungsbedingungen, Rollen und erforderliche Unterlagen prüfen und intern dokumentieren; keine rechtliche Freigabe.','contracts','manual',coalesce((nums->>'order_number' is not null and contract_doc),false),coalesce((jsonb_build_array(award_data,doc_data)),'null'::jsonb)),
(21,6,'contract','Auftrag & Verträge','fee','Vergütung geplant','Gebührenschuldner, Bruttobetrag und Bedingungen im Vergütungsentwurf hinterlegen.','contracts','auto',coalesce((fee_data is not null),false),coalesce((fee_data),'null'::jsonb)),
(22,7,'delivery','Auftragsbegleitung','schedule','Termine abgestimmt','Verbindliche Ausführungstermine und Zuständigkeit mit den Beteiligten abstimmen und dokumentieren.','budget','manual',coalesce((nums->>'order_number' is not null AND schedule_data->>'start_on' is not null AND schedule_data->>'end_on' is not null),false),jsonb_build_array(j.deadline,request_data,schedule_data,budget_data->'revision')),
(23,7,'delivery','Auftragsbegleitung','monitor','Leistungsfortschritt dokumentiert','Rückmeldungen, Abweichungen und nächste Schritte nachvollziehbar dokumentieren.','communication','manual',coalesce((nums->>'order_number' is not null),false),coalesce((nums->'order_number'),'null'::jsonb)),
(24,7,'delivery','Auftragsbegleitung','support','Offene Supportfälle geklärt','Offene Beschwerden und Supportfälle prüfen; auch bei keinem Fall ausdrücklich bestätigen.','support','manual',coalesce((open_support=0),false),coalesce((support_data),'null'::jsonb)),
(25,8,'completion','Leistungsabschluss','success','Vermittlungserfolg bestätigt','Vereinbarte Erfolgsbedingungen anhand von Rückmeldung und Nachweis prüfen.','communication','manual',coalesce((fee_data is not null),false),coalesce((jsonb_build_array(fee_data,award_data,proof_data)),'null'::jsonb)),
(26,8,'completion','Leistungsabschluss','proof','Abschlussnachweise vorhanden','Aktuellen Vermittlungs-, Leistungsnachweis oder Abschlussbericht erstellen und intern prüfen.','documents','auto',coalesce((proof_doc),false),coalesce((proof_data),'null'::jsonb)),
(27,9,'finance','Rechnung & Zahlung','invoice','Rechnung generiert','Nur aktive, verknüpfte Testrechnung; Storno oder Widerruf öffnet den Schritt erneut.','finance','auto',coalesce((active_invoice),false),coalesce((invoice_data),'null'::jsonb)),
(28,9,'finance','Rechnung & Zahlung','approval','Rechnung freigegeben','Original-PDF prüfen und in der Auftragsakte freigeben.','finance','auto',coalesce((active_invoice and approved),false),coalesce((invoice_data),'null'::jsonb)),
(29,9,'finance','Rechnung & Zahlung','sent','Testversand dokumentiert','Erfolgreichen Testversand oder ausdrücklich dokumentierten manuellen Testversand prüfen. Kein echter Kundenversand.','finance','auto',coalesce((active_invoice and approved and sent),false),coalesce((invoice_data),'null'::jsonb)),
(30,9,'finance','Rechnung & Zahlung','paid','Zahlung vollständig erfasst','Zahlung im Testledger vollständig erfassen. Teilzahlung reicht nicht.','finance','auto',coalesce((active_invoice and approved and paid),false),coalesce((invoice_data),'null'::jsonb)),
(31,9,'finance','Rechnung & Zahlung','commission','Provision kontrolliert','Freigegebenen und vollständig bezahlten Testbetrag mit der Provisionsübersicht abgleichen und bestätigen.','finance','manual',coalesce((active_invoice and approved and paid),false),coalesce((jsonb_build_array(invoice_data,payment_revision)),'null'::jsonb)),
(32,10,'close','Endgültiger Abschluss','tasks','Keine offenen Pflichtaufgaben','Alle offenen Vorgangsaufgaben erledigen. Aufgaben dürfen nicht einfach als Nachweis der Prozessphase gelten.','tasks','auto',coalesce((open_tasks=0),false),coalesce((to_jsonb(open_tasks)),'null'::jsonb)),
(33,10,'close','Endgültiger Abschluss','report','Abschlussdokumentation erstellt','Aktuellen Abschlussbericht intern prüfen; ungeprüfte Dokumententwürfe bereinigen.','documents','auto',coalesce((report_doc and drafts=0),false),coalesce((doc_data),'null'::jsonb)),
(34,10,'close','Endgültiger Abschluss','internal_stage','Interne Bearbeitung beendet','Erst nach Prüfung aller operativen Aufgaben die interne Phase auf Erledigt setzen.','overview','auto',coalesce((snap->>'stage'='done'),false),coalesce((snap->'stage'),'null'::jsonb)),
(35,10,'close','Endgültiger Abschluss','closed','Abschlussprüfung bestätigt','Alle Pflichtschritte und Abschlussbedingungen prüfen und die interne Abschlussprüfung bestätigen.','overview','closure',coalesce((false),false),coalesce((null::jsonb),'null'::jsonb))
), hashed AS (SELECT d.*,encode(sha256(convert_to(d.basis::text,'UTF8')),'hex') hash FROM definitions d),
 ranked AS (SELECT h.*,e.action,e.note,e.actor_id,e.created_at,e.due_on,e.evidence_hash,
 (SELECT jsonb_build_object('id',t.id,'due_on',t.due_on,'assignee',a.assignee,'state',a.state) FROM gewerkora_erp.process_task_links l JOIN gewerkora_v2.case_tasks t ON t.id=l.task_id LEFT JOIN gewerkora_v2.staff_assignments a ON a.task_id=t.id WHERE l.job_id=p_job AND l.step_key=h.step_key AND t.done_at IS NULL ORDER BY t.created_at DESC LIMIT 1) task
 FROM hashed h LEFT JOIN LATERAL (SELECT action,note,actor_id,created_at,due_on,evidence_hash FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key=h.step_key ORDER BY id DESC LIMIT 1)e ON true)
 SELECT jsonb_agg(jsonb_build_object('ord',ord,'phase_no',phase_no,'phase_key',phase_key,'phase_title',phase_title,'key',step_key,'title',title,'guide',guide,'tab',tab,'mode',mode,'eligible',eligible,'hash',hash,'done',CASE WHEN mode='auto' THEN eligible WHEN mode='manual' THEN eligible AND coalesce(action='confirm' AND evidence_hash=hash,false) ELSE false END,'note',note,'actor',actor_id,'recorded_at',created_at,'waiting',coalesce(action='waiting' AND evidence_hash=hash,false),'due_on',coalesce(task->>'due_on',due_on::text),'task',task,'pilot_block',pilot AND phase_no=9) ORDER BY ord) INTO step_rows FROM ranked;
 SELECT coalesce(bool_and((x->>'done')::boolean),false),encode(sha256(convert_to(jsonb_agg(jsonb_build_array(x->>'key',x->>'hash',x->>'done',x->>'recorded_at') ORDER BY (x->>'ord')::int)::text,'UTF8')),'hex') INTO preclose,basis_hash FROM jsonb_array_elements(step_rows)x WHERE x->>'key'<>'closed';
 SELECT snapshot,created_at,actor_id INTO close_review FROM gewerkora_erp.order_closure_reviews WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 closed:=preclose AND gewerkora_erp.order_close_ready(snap) AND coalesce(close_review.snapshot=snap||jsonb_build_object('process_hash',basis_hash),false);
 SELECT jsonb_agg(CASE WHEN x->>'key'='closed' THEN x||jsonb_build_object('done',closed,'eligible',preclose AND gewerkora_erp.order_close_ready(snap),'recorded_at',CASE WHEN closed THEN close_review.created_at END,'actor',CASE WHEN closed THEN close_review.actor_id END) ELSE x END ORDER BY (x->>'ord')::int) INTO out_rows FROM jsonb_array_elements(step_rows)x;
 SELECT count(*),count(*) FILTER(WHERE (x->>'done')::boolean) INTO n,done FROM jsonb_array_elements(out_rows)x;
 SELECT count(*) INTO phase_done FROM (SELECT x->>'phase_no' FROM jsonb_array_elements(out_rows)x GROUP BY 1 HAVING bool_and((x->>'done')::boolean))z;
 SELECT x INTO nxt FROM jsonb_array_elements(out_rows)x WHERE NOT (x->>'done')::boolean ORDER BY (x->>'ord')::int LIMIT 1;
 -- Show only actual timestamps from source records; no invented completion dates.
 SELECT jsonb_agg(CASE WHEN x->>'mode'='auto' AND (x->>'done')::boolean THEN x||jsonb_build_object('recorded_at',CASE x->>'key'
 WHEN 'request' THEN j.created_at
 WHEN 'inquiry_number' THEN (SELECT assigned_at FROM gewerkora_erp.case_numbers WHERE job_id=p_job AND kind='inquiry')
 WHEN 'order_number' THEN (SELECT assigned_at FROM gewerkora_erp.case_numbers WHERE job_id=p_job AND kind='order')
 WHEN 'candidates' THEN (SELECT min(created_at) FROM gewerkora_v2.case_candidates WHERE job_id=p_job)
 WHEN 'capacity' THEN (SELECT max(q.checked_at) FROM gewerkora_v2.candidate_checks q JOIN gewerkora_v2.case_candidates c ON c.id=q.candidate_id WHERE c.job_id=p_job AND q.qualification='reviewed' AND q.capacity='available')
 WHEN 'fee' THEN (fee_data->>'created_at')::timestamptz
 WHEN 'proof' THEN (SELECT max(created_at) FROM gewerkora_erp.order_doc_versions v WHERE v.job_id=p_job AND v.kind IN ('mediation_evidence','service_evidence','completion_report') AND v.state='reviewed' AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.order_doc_versions newer WHERE newer.document_id=v.document_id AND newer.id>v.id))
 WHEN 'report' THEN (SELECT max(created_at) FROM gewerkora_erp.order_doc_versions v WHERE v.job_id=p_job AND v.kind='completion_report' AND v.state='reviewed' AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.order_doc_versions newer WHERE newer.document_id=v.document_id AND newer.id>v.id))
 WHEN 'invoice' THEN (invoice_data->>'created_at')::timestamptz
 WHEN 'approval' THEN (SELECT max(recorded_at) FROM gewerkora_admin_security.approval_events WHERE target_id=(invoice_data->>'id')::uuid AND kind='test_invoice_review' AND outcome='test_review_only')
 WHEN 'paid' THEN (SELECT max(recorded_at) FROM gewerkora_erp.payment_entries WHERE document_id=(invoice_data->>'id')::uuid)
 ELSE NULL END) ELSE x END ORDER BY (x->>'ord')::int) INTO out_rows FROM jsonb_array_elements(out_rows)x;
 SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY a.created_at DESC),'[]'::jsonb) INTO activity_data FROM (
 SELECT e.created_at,e.actor_id,coalesce(x->>'title',e.step_key) title,e.action,e.note FROM gewerkora_erp.process_events e LEFT JOIN LATERAL (SELECT y x FROM jsonb_array_elements(out_rows)y WHERE y->>'key'=e.step_key LIMIT 1) z ON true WHERE e.job_id=p_job
 UNION ALL SELECT l.created_at,l.actor,l.action,'audit',null FROM gewerkora_v2.audit_log l WHERE l.entity_id=p_job
 UNION ALL SELECT j.created_at,null,'Anfrage eingegangen','intake',null
 UNION ALL SELECT n.assigned_at,null,CASE n.kind WHEN 'order' THEN 'Auftragsnummer vergeben' ELSE 'Anfragenummer vergeben' END,'evidence',n.code FROM gewerkora_erp.case_numbers n WHERE n.job_id=p_job
 UNION ALL SELECT c.created_at,c.created_by,'Fachbetrieb erfasst','evidence',c.name FROM gewerkora_v2.case_candidates c WHERE c.job_id=p_job
 UNION ALL SELECT q.checked_at,q.checked_by,'Fachbetriebsprüfung aktualisiert','evidence',c.name FROM gewerkora_v2.candidate_checks q JOIN gewerkora_v2.case_candidates c ON c.id=q.candidate_id WHERE c.job_id=p_job
 UNION ALL SELECT v.created_at,v.actor_id,CASE v.state WHEN 'reviewed' THEN 'Dokument intern geprüft' WHEN 'deleted' THEN 'Dokument entfernt' ELSE 'Dokumententwurf gespeichert' END,'evidence',v.title FROM gewerkora_erp.order_doc_versions v WHERE v.job_id=p_job
 UNION ALL SELECT t.done_at,null,'Aufgabe erledigt','evidence',t.title FROM gewerkora_v2.case_tasks t WHERE t.job_id=p_job AND t.done_at IS NOT NULL
 UNION ALL SELECT l.created_at,l.actor_id,'Testrechnung verknüpft','evidence',invoice_data->>'number' FROM gewerkora_erp.case_invoices l WHERE l.job_id=p_job
 UNION ALL SELECT e.recorded_at,e.actor_id,'Testrechnung freigegeben','evidence',invoice_data->>'number' FROM gewerkora_admin_security.approval_events e WHERE e.target_id=(invoice_data->>'id')::uuid AND e.kind='test_invoice_review' AND e.outcome='test_review_only'
 UNION ALL SELECT e.recorded_at,e.actor_id,'Testzahlung erfasst','evidence',e.note FROM gewerkora_erp.payment_entries e WHERE e.document_id=(invoice_data->>'id')::uuid
 UNION ALL SELECT d.created_at,null,'Testrechnung storniert / widerrufen','evidence',d.document_number FROM gewerkora_billing.test_documents d WHERE d.original_id=(invoice_data->>'id')::uuid AND d.kind='cancellation'
 UNION ALL SELECT c.created_at,c.actor_id,'Interne Abschlussprüfung bestätigt','evidence',null FROM gewerkora_erp.order_closure_reviews c WHERE c.job_id=p_job
 ORDER BY created_at DESC LIMIT 12)a;
 SELECT coalesce((x->>'done')::boolean,false) INTO lv_current_approved FROM jsonb_array_elements(out_rows)x WHERE x->>'key'='lv_approved';
 RETURN jsonb_build_object('budget',budget_data,'lv',jsonb_build_object('revision',lv_rev::text,'approved',coalesce(lv_current_approved,false),'positions',coalesce(jsonb_array_length(lv_payload->'positions'),0)),'schedule',schedule_data,'request_start',request_data->>'requested_start','request_end',request_data->>'latest_start_local','selected_amount_cents',offer_amount,'commission_ref',commission_ref,'activities',activity_data,'job_id',p_job,'internal_only',true,'pilot',pilot,'steps',out_rows,'phase_count',10,'phase_done',phase_done,'step_count',n,'step_done',done,'next',nxt,'preclose_ready',preclose,'closed',closed,'process_hash',basis_hash,'invoice',invoice_data,'fee_gross_cents',fee_data->>'gross_cents','open_tasks',open_tasks,'overdue_tasks',(SELECT count(*) FROM gewerkora_v2.case_tasks WHERE job_id=p_job AND done_at IS NULL AND due_on<(now() AT TIME ZONE 'Europe/Berlin')::date),'documents',(SELECT coalesce(jsonb_agg(x),'[]'::jsonb) FROM jsonb_array_elements(doc_data)x WHERE x->>'state'<>'deleted'));
END $function$;
CREATE OR REPLACE FUNCTION gewerkora_erp.lv_doc_template(p_job uuid, p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE j gewerkora_v2.jobs%rowtype; v gewerkora_erp.lv_versions%rowtype; prev gewerkora_erp.lv_versions%rowtype; n jsonb; p jsonb; title text; body text; lines text; fields text; status text;
BEGIN
 SELECT * INTO STRICT j FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct');
 SELECT * INTO STRICT v FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 SELECT * INTO prev FROM gewerkora_erp.lv_versions WHERE job_id=p_job AND id<v.id ORDER BY id DESC LIMIT 1;
 n:=gewerkora_erp.case_number_info(p_job); p:=v.payload;
 title:=CASE p_kind WHEN 'scope_description' THEN 'Leistungsbeschreibung' WHEN 'scope_schedule' THEN 'Detailliertes Leistungsverzeichnis' WHEN 'scope_request' THEN 'Angebotsanfrage an Fachbetriebe' WHEN 'scope_changes' THEN 'Leistungsänderungsprotokoll' ELSE NULL END;
 IF title IS NULL THEN RAISE EXCEPTION 'Unknown scope document';END IF;
 IF p_kind='scope_changes' AND prev.id IS NULL THEN RAISE EXCEPTION 'Previous scope version required';END IF;
 SELECT coalesce(string_agg(lpad(i::text,3,'0')||' | '||coalesce(nullif(x->>'trade',''),'Gewerk offen')||' | '||(x->>'title')||' | Menge: '||coalesce(nullif(x->>'quantity',''),'offen')||' '||coalesce(x->>'unit','')||CASE WHEN length(x->>'description')>0 THEN chr(10)||'    '||(x->>'description') ELSE '' END,chr(10) ORDER BY i),'Noch keine Einzelpositionen erfasst.') INTO lines FROM jsonb_array_elements(p->'positions') WITH ORDINALITY t(x,i);
 fields:='Ausführungsort: '||coalesce(nullif(p->>'location',''),'offen')||chr(10)||'Beginn: '||coalesce(nullif(p->>'start',''),'offen')||chr(10)||'Fertigstellung: '||coalesce(nullif(p->>'end',''),'offen')||chr(10)||'Material / Qualität: '||coalesce(nullif(p->>'materials',''),'offen')||chr(10)||'Ausführungsbedingungen: '||coalesce(nullif(p->>'conditions',''),'offen')||chr(10)||'Zuständigkeiten: '||coalesce(nullif(p->>'responsibilities',''),'offen')||chr(10)||'Optionale Leistungen: '||coalesce(nullif(p->>'options',''),'nicht erfasst')||chr(10)||'Ausschlüsse: '||coalesce(nullif(p->>'exclusions',''),'nicht erfasst')||chr(10)||'Offene Fragen: '||coalesce(nullif(p->>'questions',''),'nicht erfasst');
 status:=CASE WHEN (gewerkora_erp.process_state(p_job)->'lv'->>'approved')::boolean THEN 'LV intern freigegeben; Dokument gesondert prüfen.' ELSE 'LV noch nicht intern freigegeben.' END;
 body:='Gewerkora – ARBEITSENTWURF / keine externe Freigabe'||chr(10)||title||chr(10)||'Anfrage: '||coalesce(n->>'inquiry_number','–')||chr(10)||'Auftrag: '||coalesce(n->>'order_number','noch nicht vergeben')||chr(10)||'LV-Version: '||v.id||chr(10)||status||chr(10)||chr(10);
 IF p_kind='scope_request' THEN body:=body||'Guten Tag, bitte erstellen Sie ein nachvollziehbares Angebot zu den folgenden Kundenanforderungen. Bitte kennzeichnen Sie Abweichungen, nicht enthaltene Leistungen, Einzelpreise, Steuern, Gültigkeit und mögliche Ausführungszeiten. Offene Angaben bitte vor Kalkulation klären.'||chr(10)||chr(10);END IF;
 body:=body||'1. Projekt und gewünschtes Ergebnis'||chr(10)||(p->>'description')||chr(10)||chr(10)||'2. Leistungspositionen'||chr(10)||lines||chr(10)||chr(10)||'3. Rahmenbedingungen'||chr(10)||fields;
 IF p_kind='scope_changes' THEN
  body:=body||chr(10)||chr(10)||'4. Änderungen gegenüber LV-Version '||prev.id||chr(10)||'Vorherige Beschreibung: '||coalesce(prev.payload->>'description','')||chr(10)||'Geänderte Bereiche: '||(SELECT coalesce(string_agg(k,', ' ORDER BY k),'keine externen Felder') FROM jsonb_object_keys(p) k WHERE k<>'internal_notes' AND p->k IS DISTINCT FROM prev.payload->k)||chr(10)||'Vorherige Positionen:'||chr(10)||(SELECT coalesce(string_agg(lpad(i::text,3,'0')||' | '||(x->>'title')||' | '||coalesce(nullif(x->>'quantity',''),'offen')||' '||(x->>'unit'),chr(10) ORDER BY i),'keine') FROM jsonb_array_elements(prev.payload->'positions') WITH ORDINALITY t(x,i));
 END IF;
 IF gewerkora_erp.budget_timing_text(p_job)<>'' THEN body:=body||chr(10)||chr(10)||gewerkora_erp.budget_timing_text(p_job);END IF;
 IF length(body)>16000 THEN RAISE EXCEPTION 'Scope document too long; shorten specification';END IF;
 RETURN jsonb_build_object('title',title||' · LV '||v.id,'body',body);
END $function$;
CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_template(p_job uuid, p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare j gewerkora_v2.jobs%rowtype; r gewerkora_v2.request_contacts%rowtype; f gewerkora_erp.fee_plans%rowtype; n jsonb; label text; content text; prefix text; payment text; company_name text; company_email text;
begin
 if p_kind in ('scope_description','scope_schedule','scope_request','scope_changes') then return gewerkora_erp.lv_doc_template(p_job,p_kind);end if;
 select * into strict j from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct');
 n:=gewerkora_erp.case_number_info(p_job);
 if n->>'order_number' is null then raise exception 'Order required';end if;
 select * into r from gewerkora_v2.request_contacts where job_id=p_job;
 select c.name,k.email into company_name,company_email from gewerkora_v2.companies c left join gewerkora_v2.company_contacts k on k.company_id=c.id where c.id=j.company_id;
 select * into f from gewerkora_erp.fee_plans where job_id=p_job order by id desc limit 1;
 prefix:='Gewerkora – ENTWURF / keine Freigabe' ||chr(10)||'Anfrage: '||coalesce(n->>'inquiry_number','–')||chr(10)||'Auftrag: '||(n->>'order_number')||chr(10)||'Projekt: '||j.title||chr(10)||'Region: '||j.region||chr(10)||'Auftraggeber: '||coalesce(r.contact_name,company_name,'[ergänzen]')||chr(10)||'Anschrift: [prüfen und ergänzen]'||chr(10)||'Kontakt: '||coalesce(r.contact_email,company_email,'[ergänzen]')||chr(10)||chr(10);
 payment:=case when f.id is null then '[Vergütung und Schuldner noch festlegen]' else 'Geplante Vergütung brutto: '||to_char(f.gross_cents/100.0,'FM9999999990.00')||' EUR; Schuldnerrolle: '||case f.payer_side when 'buyer' then 'Auftraggeber' else 'Fachbetrieb' end||chr(10)||'Leistungsumfang: '||f.scope||chr(10)||'Erfolgsbedingung: '||f.success_condition||chr(10)||'Fälligkeitsbedingung: '||f.due_condition end;
 case p_kind
 when 'order_confirmation' then label:='Auftragsbestätigung';content:='Interne Übernahme dokumentiert. Die rechtlich vereinbarte Vermittlungsleistung, Leistungsbeginn, Parteien und Bedingungen sind vor externer Bestätigung zu prüfen.'||chr(10)||'Projektbeschreibung: '||j.public_description||chr(10)||payment;
 when 'mediation_agreement' then label:='Vermittlungsvereinbarung';content:='Parteien, Rolle von Gewerkora als Vermittler (nicht ausführender Handwerksbetrieb), Leistungsumfang, Vergütung, Laufzeit, Kündigung und Verbraucherinformationen prüfen und vereinbaren.'||chr(10)||payment;
 when 'withdrawal_notice' then label:='Widerrufsbelehrung – Arbeitsentwurf';content:='Anwendbarkeit des Verbraucherwiderrufsrechts, Vertragstyp, Beginn der Frist, Empfängeranschrift, Folgen und gegebenenfalls vorzeitigen Leistungsbeginn prüfen. Gesetzliches Muster zutreffend ausfüllen: https://www.gesetze-im-internet.de/bgbeg/art_253anlage_1.html'||chr(10)||'[Freigegebenen Belehrungstext einsetzen; vor Vertragserklärung bereitstellen.]';
 when 'withdrawal_form' then label:='Muster-Widerrufsformular – Arbeitsentwurf';content:='Gesetzliches Muster: https://www.gesetze-im-internet.de/bgbeg/art_253anlage_2.html'||chr(10)||'An: [vollständiger Name, Anschrift, E-Mail des Unternehmers]'||chr(10)||'Hiermit widerrufe(n) ich/wir (*) den von mir/uns (*) abgeschlossenen Vertrag über die Erbringung der folgenden Dienstleistung (*) [Bezeichnung].'||chr(10)||'Bestellt am (*) / erhalten am (*): [Datum]'||chr(10)||'Name und Anschrift des/der Verbraucher(s): [Angaben]'||chr(10)||'Unterschrift (nur bei Mitteilung auf Papier), Datum.'||chr(10)||'(*) Unzutreffendes streichen. Vor Verwendung anhand des aktuellen gesetzlichen Musters prüfen.';
 when 'privacy_notice' then label:='Datenschutzhinweise – Arbeitsentwurf';content:='[Aktuelle freigegebene Datenschutzerklärung in unveränderter Fassung einsetzen und Empfänger/Verarbeitung prüfen.]';
 when 'mediation_evidence' then label:='Vermittlungsnachweis';content:='Vermittelter Fachbetrieb: [bestätigen]'||chr(10)||'Tatsächlicher Vermittlungserfolg, Datum, Nachweis und Bezug zur Vergütungsvereinbarung: [ergänzen]'||chr(10)||payment;
 when 'order_sheet' then label:='Auftragsdatenblatt';content:='Gewerk: '||j.sector||chr(10)||'Projekt: '||j.public_description||chr(10)||'Budget: '||coalesce(to_char(j.budget_cents/100.0,'FM9999999990.00')||' EUR','offen')||chr(10)||payment;
 when 'completion_report' then label:='Auftragsabschlussbericht';content:='Ergebnis, Datum, offene Aufgaben, Unterlagen, Forderungen, Rückmeldung und Archivierungsentscheidung: [prüfen und ergänzen]';
 when 'offer' then label:='Angebot – Vermittlungsleistung';content:='Angebotsumfang, Empfänger, Gültigkeit, Steuerbehandlung und Annahmebedingungen: [prüfen]'||chr(10)||payment;
 when 'terms' then label:='AGB – Arbeitsentwurf';content:='[Rechtlich freigegebene AGB-Fassung einsetzen, Geltungsbereich und Einbeziehung prüfen.]';
 when 'commission_agreement' then label:='Provisionsvereinbarung';content:=payment||chr(10)||'Vertragspartner, Preisbasis, Steuer und tatsächliche Zustimmung: [ergänzen]';
 when 'service_evidence' then label:='Leistungsnachweis';content:='Tatsächlich erbrachte Vermittlungstätigkeiten, Zeitraum, Nachweise und Bestätigung: [ergänzen]';
 when 'early_start' then label:='Erklärung zum vorzeitigen Leistungsbeginn – Arbeitsentwurf';content:='[Verbrauchervertrag und Voraussetzungen für ausdrückliches Verlangen, Zustimmung und Kenntnis möglicher Rechtsfolgen prüfen. Keine vorangekreuzte oder automatisch erteilte Erklärung.]';
 when 'payment_reminder' then label:='Zahlungserinnerung – Entwurf';content:='Aktiven, fälligen Beleg, Schuldner, tatsächlichen offenen Betrag und Zahlungsziel prüfen. [Rechnungsnummer / Betrag / Datum ergänzen]';
 when 'dunning' then label:='Mahnung – Entwurf';content:='Verzug, Fälligkeit, Schuldner, tatsächlichen offenen Betrag und rechtliche Voraussetzungen prüfen. [Beleg / Betrag / Frist ergänzen]';
 when 'payment_confirmation' then label:='Zahlungsbestätigung – Entwurf';content:='Tatsächlichen Zahlungseingang, Betrag, Datum und Belegzuordnung prüfen. [ergänzen]';
 when 'company_comparison' then label:='Fachbetriebsvergleich';content:='Ausgewählte Fachbetriebe, Angebote, Leistungsumfang, Preis, Verfügbarkeit und Bewertung: [ergänzen]';
 else raise exception 'Unknown document type';
 end case;
 if p_kind in ('order_confirmation','order_sheet','offer','company_comparison','service_evidence','completion_report') and gewerkora_erp.budget_timing_text(p_job)<>'' then content:=content||chr(10)||chr(10)||gewerkora_erp.budget_timing_text(p_job);end if;
 return jsonb_build_object('title',label,'body',prefix||content);
end $function$;
