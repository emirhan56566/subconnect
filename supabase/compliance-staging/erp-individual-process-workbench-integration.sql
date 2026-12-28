CREATE OR REPLACE FUNCTION gewerkora_erp.process_state(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE j gewerkora_v2.jobs%rowtype; nums jsonb; snap jsonb; contact_data jsonb; request_data jsonb; contact_ok boolean; candidate_data jsonb; candidate_count bigint; qualified boolean; qualified_available boolean; contacted boolean; offer_data jsonb; offer_count bigint; award_data jsonb; doc_data jsonb; proof_data jsonb; proof_doc boolean; report_doc boolean; offer_doc boolean; contract_doc boolean; drafts bigint; fee_data jsonb; invoice_data jsonb; active_invoice boolean; approved boolean; sent boolean; paid boolean; payment_revision text; support_data jsonb; open_support bigint; open_tasks bigint; step_rows jsonb; out_rows jsonb; basis_hash text; preclose boolean; closed boolean; close_review record; n int; done int; phase_done int; nxt jsonb; pilot boolean; schedule_data jsonb; activity_data jsonb; offer_amount text; offer_label text; commission_ref text; lv_rev bigint; lv_payload jsonb; lv_basis jsonb; lv_hash text; lv_review bigint; lv_customer bigint; lv_ok boolean; lv_current_approved boolean; budget_data jsonb; budget_offer_data jsonb; contact_records jsonb; received_offer_data jsonb; received_count bigint; lv_offer_basis jsonb; internal_selection jsonb; chosen_id uuid;
BEGIN
 SELECT * INTO STRICT j FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct');
 budget_data:=gewerkora_erp.budget_snapshot(p_job);budget_offer_data:=gewerkora_erp.budget_offer_read_record(p_job); nums:=gewerkora_erp.case_number_info(p_job); snap:=gewerkora_erp.order_close_snapshot(p_job);pilot:=gewerkora_erp.is_pilot_case(p_job);
 SELECT to_jsonb(c),length(btrim(c.contact_name))>0 AND (length(btrim(coalesce(c.contact_email,'')))>0 OR length(btrim(coalesce(c.contact_phone,'')))>0) INTO contact_data,contact_ok FROM gewerkora_v2.request_contacts c WHERE c.job_id=p_job;
 SELECT coalesce(contact_data,'{}'::jsonb)||jsonb_build_object('internal_contact_revision',coalesce(max(id),0)) INTO contact_data FROM gewerkora_admin_security.case_contact_history WHERE job_id=p_job;
 SELECT coalesce(contact_ok,false) OR EXISTS(SELECT 1 FROM gewerkora_admin_security.case_contact_history h WHERE h.job_id=p_job AND length(btrim(h.name))>0 AND (length(btrim(h.email))>0 OR length(btrim(h.phone))>0)) INTO contact_ok;
 SELECT to_jsonb(r) INTO request_data FROM gewerkora_v2.test_request_details r WHERE r.job_id=p_job;
 SELECT to_jsonb(s) INTO schedule_data FROM gewerkora_erp.process_schedules s WHERE s.job_id=p_job;
 SELECT o.amount_cents::text INTO offer_amount FROM gewerkora_v2.awards a JOIN gewerkora_v2.offers o ON o.id=a.offer_id WHERE a.job_id=p_job;
 SELECT id::text INTO commission_ref FROM gewerkora_v2.commissions WHERE job_id=p_job ORDER BY created_at DESC LIMIT 1;
 SELECT count(*),coalesce(bool_or(q.qualification='reviewed' AND length(btrim(q.evidence))>0),false),coalesce(bool_or(q.qualification='reviewed' AND length(btrim(q.evidence))>0 AND q.capacity='available' AND length(btrim(coalesce(q.capacity_note,'')))>0),false),coalesce(bool_or(c.status IN ('contacted','interested','declined','shortlisted')),false),coalesce(jsonb_agg(jsonb_build_array(c.id,c.status,to_jsonb(q)) ORDER BY c.id),'[]'::jsonb) INTO candidate_count,qualified,qualified_available,contacted,candidate_data FROM gewerkora_v2.case_candidates c LEFT JOIN gewerkora_v2.candidate_checks q ON q.candidate_id=c.id WHERE c.job_id=p_job;
 SELECT count(*),coalesce(jsonb_agg(to_jsonb(o) ORDER BY o.id),'[]'::jsonb) INTO offer_count,offer_data FROM gewerkora_v2.offers o WHERE o.job_id=p_job;
 SELECT count(*),coalesce(jsonb_agg(to_jsonb(o) ORDER BY o.id),'[]') INTO received_count,received_offer_data FROM gewerkora_erp.received_offers o WHERE o.job_id=p_job;
 SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY a.id),'[]') INTO contact_records FROM gewerkora_erp.process_contact_records a WHERE a.job_id=p_job;
 SELECT coalesce(jsonb_agg(to_jsonb(v) ORDER BY v.id),'[]') INTO lv_offer_basis FROM gewerkora_erp.lv_offer_reviews v WHERE v.job_id=p_job AND v.lv_revision=(SELECT id FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1);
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
(1,1,'intake','Anfrageeingang','request','Anfrage erfasst','Vorgang mit Titel, Gewerk, Beschreibung und Ort muss tatsächlich in der Datenbank vorhanden sein.','overview','auto',coalesce(length(btrim(j.title))>0 AND length(btrim(j.sector))>0 AND length(btrim(j.region))>0 AND length(btrim(j.public_description))>0,false),coalesce((to_jsonb(j.created_at)),'null'::jsonb)),
(2,1,'intake','Anfrageeingang','inquiry_number','Anfragenummer vergeben','Die Nummer wird automatisch aus der Vorgangsnummerierung übernommen.','overview','auto',coalesce((nums->>'inquiry_number' is not null),false),coalesce((nums->'inquiry_number'),'null'::jsonb)),
(3,1,'intake','Anfrageeingang','contact','Kontaktdaten aufgenommen','Name und erreichbaren Kontakt erfassen; bloße Existenz ist noch keine Identitätsprüfung.','customer','auto',coalesce((contact_ok),false),coalesce((contact_data),'null'::jsonb)),
(4,2,'qualification','Anfrageprüfung','customer_review','Kundendaten geprüft','Identität und Erreichbarkeit plausibilisieren, Rückfragen klären und Ergebnis dokumentieren.','customer','manual',coalesce((contact_ok),false),coalesce((contact_data),'null'::jsonb)),
(5,2,'qualification','Anfrageprüfung','scope_review','Leistungsumfang geklärt','Gewerk, Leistungsbeschreibung und Ort mit dem Auftraggeber klären.','scope','manual',lv_ok,jsonb_build_array(j.title,j.sector,j.region,j.public_description,lv_basis)),
(6,2,'qualification','Anfrageprüfung','budget_review','Budget und Termine geklärt','Budget, Starttermin und Frist bestätigen oder begründet als noch offen vereinbaren.','budget','manual',coalesce((budget_data->>'ready')::boolean,false),jsonb_build_array(budget_data->'revision',j.budget_cents,j.deadline,request_data)),
(7,2,'qualification','Anfrageprüfung','lv_created','Leistungsverzeichnis erstellt','Kundenanforderungen und mindestens eine konkrete Leistungsposition im Leistungsverzeichnis erfassen.','scope','auto',lv_ok,lv_basis),
(8,2,'qualification','Anfrageprüfung','lv_review','Leistungspositionen auf Vollständigkeit geprüft','Mengen, Materialien, Ausschlüsse und offene Fragen kontrollieren. Unbekannte Angaben ausdrücklich kennzeichnen.','scope','manual',lv_ok,lv_basis),
(9,2,'qualification','Anfrageprüfung','lv_customer','Kundenanforderungen bestätigt','Tatsächliche Abstimmung mit dem Kunden dokumentieren; keine automatische Zustimmung.','scope','manual',lv_ok,lv_basis),
(10,2,'qualification','Anfrageprüfung','lv_approved','Leistungsverzeichnis intern freigegeben','Nach Vollständigkeitsprüfung und Kundenabstimmung aktuelle Version intern freigeben. Kein externer Versand.','scope','manual',lv_ok AND lv_review IS NOT NULL AND lv_customer IS NOT NULL,jsonb_build_array(lv_basis,lv_review,lv_customer)),
(11,3,'research','Fachbetriebsrecherche','candidates','Geeignete Fachbetriebe erfasst','Mindestens einen passenden Fachbetrieb im Vorgang recherchieren und zuordnen.','partners','auto',coalesce((candidate_count>0),false),coalesce((candidate_data),'null'::jsonb)),
(12,3,'research','Fachbetriebsrecherche','qualification_review','Qualifikationen geprüft','Mindestens einen geeigneten Betrieb mit geprüftem Nachweis erfassen; die fachliche Eignung zusätzlich prüfen.','partners','manual',coalesce((qualified),false),coalesce((candidate_data),'null'::jsonb)),
(13,3,'research','Fachbetriebsrecherche','capacity','Verfügbarkeit bestätigt','Beim geeigneten, geprüften Betrieb die bestätigte Kapazität mit tatsächlicher Rückmeldung dokumentieren.','partners','auto',coalesce((qualified_available),false),coalesce((candidate_data),'null'::jsonb)),
(14,4,'contact','Kontaktaufnahme','contacted','Kontaktaufnahme dokumentiert','Tatsächlichen Kontakt mit Fachbetrieb, Datum und Inhalt dokumentieren. Ein Entwurf reicht nicht.','partners','auto',jsonb_array_length(contact_records)>0,jsonb_build_array(candidate_data,contact_records)),
(15,4,'contact','Kontaktaufnahme','response','Rückmeldungen dokumentiert','Tatsächliche Rückmeldungen mit Datum und Inhalt festhalten.','communication','manual',jsonb_array_length(contact_records)>0,jsonb_build_array(candidate_data,contact_records)),
(16,4,'contact','Kontaktaufnahme','offers','Angebot hinterlegt','Mindestens ein tatsächlich erhaltenes Angebot erfassen. Eigene Entwürfe sind keine erhaltenen Angebote.','offers','auto',offer_count+received_count>0,jsonb_build_array(offer_data,received_offer_data)),
(17,5,'selection','Angebotsvergleich & Auswahl','compare','Angebote verglichen','Preis, Leistungsumfang, Qualifikation und Kapazität vergleichen; bei Einzelangebot Auswahl begründen.','offers','manual',offer_count+received_count>0,coalesce((jsonb_build_array(offer_data,received_offer_data,candidate_data,doc_data,lv_basis,budget_data->'revision',budget_offer_data,lv_offer_basis)),'null'::jsonb)),
(18,5,'selection','Angebotsvergleich & Auswahl','decision','Kundenentscheidung dokumentiert','Auswahlentscheidung des Kunden mit Nachweis festhalten. Keine automatische Auftragsvergabe.','offers','manual',offer_count+received_count>0,coalesce((jsonb_build_array(offer_data,received_offer_data,candidate_data,award_data,lv_basis,budget_data->'revision',budget_offer_data,lv_offer_basis,(SELECT max(id) FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key='compare'))),'null'::jsonb)),
(19,6,'contract','Auftrag & Verträge','order_number','Auftragsnummer vergeben','Anfrage intern in einen Auftrag übernehmen oder manuell anlegen.','overview','auto',coalesce((nums->>'order_number' is not null),false),coalesce((nums->'order_number'),'null'::jsonb)),
(20,6,'contract','Auftrag & Verträge','contract_review','Vertragsgrundlagen geprüft','Vermittlungsbedingungen, Rollen und erforderliche Unterlagen prüfen und intern dokumentieren; keine rechtliche Freigabe.','contracts','manual',coalesce((nums->>'order_number' is not null and contract_doc),false),coalesce((jsonb_build_array(award_data,doc_data)),'null'::jsonb)),
(21,6,'contract','Auftrag & Verträge','fee','Vergütung geplant','Gebührenschuldner, Bruttobetrag und Bedingungen im Vergütungsentwurf hinterlegen.','contracts','auto',coalesce(fee_data is not null AND (fee_data->>'gross_cents')::bigint>0 AND length(btrim(fee_data->>'scope'))>0 AND length(btrim(fee_data->>'success_condition'))>0 AND length(btrim(fee_data->>'due_condition'))>0,false),coalesce((fee_data),'null'::jsonb)),
(22,7,'delivery','Auftragsbegleitung','schedule','Termine abgestimmt','Verbindliche Ausführungstermine und Zuständigkeit mit den Beteiligten abstimmen und dokumentieren.','budget','manual',coalesce((nums->>'order_number' is not null AND schedule_data->>'start_on' is not null AND schedule_data->>'end_on' is not null),false),jsonb_build_array(j.deadline,request_data,schedule_data,budget_data->'revision')),
(23,7,'delivery','Auftragsbegleitung','monitor','Leistungsfortschritt dokumentiert','Rückmeldungen, Abweichungen und nächste Schritte nachvollziehbar dokumentieren.','communication','manual',coalesce((nums->>'order_number' is not null),false),jsonb_build_array(nums->'order_number',schedule_data,lv_basis)),
(24,7,'delivery','Auftragsbegleitung','support','Offene Supportfälle geklärt','Offene Beschwerden und Supportfälle prüfen; auch bei keinem Fall ausdrücklich bestätigen.','support','manual',coalesce((open_support=0),false),coalesce((support_data),'null'::jsonb)),
(25,8,'completion','Leistungsabschluss','success','Vermittlungserfolg bestätigt','Vereinbarte Erfolgsbedingungen anhand von Rückmeldung und Nachweis prüfen.','communication','manual',coalesce((fee_data is not null),false),coalesce((jsonb_build_array(fee_data,award_data,proof_data,(SELECT max(id) FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key='decision'))),'null'::jsonb)),
(26,8,'completion','Leistungsabschluss','proof','Abschlussnachweise vorhanden','Aktuellen Vermittlungs-, Leistungsnachweis oder Abschlussbericht erstellen und intern prüfen.','documents','auto',coalesce((proof_doc),false),coalesce((proof_data),'null'::jsonb)),
(27,9,'finance','Rechnung & Zahlung','invoice','Rechnung generiert','Nur aktive, verknüpfte Testrechnung; Storno oder Widerruf öffnet den Schritt erneut.','finance','auto',coalesce((active_invoice),false),coalesce((invoice_data),'null'::jsonb)),
(28,9,'finance','Rechnung & Zahlung','approval','Rechnung freigegeben','Original-PDF prüfen und in der Auftragsakte freigeben.','finance','auto',coalesce((active_invoice and approved),false),coalesce((invoice_data),'null'::jsonb)),
(29,9,'finance','Rechnung & Zahlung','sent','Testversand dokumentiert','Erfolgreichen Testversand oder ausdrücklich dokumentierten manuellen Testversand prüfen. Kein echter Kundenversand.','finance','auto',coalesce((active_invoice and approved and sent),false),coalesce((invoice_data),'null'::jsonb)),
(30,9,'finance','Rechnung & Zahlung','paid','Zahlung vollständig erfasst','Zahlung im Testledger vollständig erfassen. Teilzahlung reicht nicht.','finance','auto',coalesce((active_invoice and approved and paid),false),coalesce((invoice_data),'null'::jsonb)),
(31,9,'finance','Rechnung & Zahlung','commission','Provision kontrolliert','Freigegebenen und vollständig bezahlten Testbetrag mit der Provisionsübersicht abgleichen und bestätigen.','finance','manual',coalesce((active_invoice and approved and paid),false),coalesce((jsonb_build_array(invoice_data,payment_revision)),'null'::jsonb)),
(32,10,'close','Endgültiger Abschluss','tasks','Keine offenen Pflichtaufgaben','Alle offenen Vorgangsaufgaben erledigen. Aufgaben dürfen nicht einfach als Nachweis der Prozessphase gelten.','tasks','auto',coalesce((open_tasks=0),false),coalesce((to_jsonb(open_tasks)),'null'::jsonb)),
(33,10,'close','Endgültiger Abschluss','report','Abschlussdokumentation erstellt','Aktuellen Abschlussbericht intern prüfen; ungeprüfte Dokumententwürfe bereinigen.','documents','auto',coalesce((report_doc and drafts=0),false),coalesce((doc_data),'null'::jsonb)),
(34,10,'close','Endgültiger Abschluss','internal_stage','Interne Bearbeitung beendet','Erst nach Prüfung aller operativen Aufgaben die interne Phase auf Erledigt setzen.','overview','auto',coalesce(snap->>'stage'='done' AND open_tasks=0 AND open_support=0 AND report_doc AND drafts=0 AND active_invoice AND approved AND paid,false),coalesce((snap->'stage'),'null'::jsonb)),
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
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(out_rows)x WHERE x->>'key'='decision' AND (x->>'done')::boolean) THEN
 SELECT (r.payload->>'offer')::uuid INTO chosen_id FROM gewerkora_erp.process_work_reviews r JOIN gewerkora_erp.process_events e ON e.id=r.event_id WHERE r.job_id=p_job AND r.step_key='decision' ORDER BY r.id DESC LIMIT 1;
 SELECT jsonb_build_object('id',o.id,'name',c.name,'amount_cents',o.amount_cents::text,'basis',o.basis,'start_on',o.start_on,'end_on',o.end_on,'reference',o.reference,'internal_only',true) INTO internal_selection FROM gewerkora_erp.received_offers o JOIN gewerkora_v2.case_candidates c ON c.id=o.candidate_id WHERE o.job_id=p_job AND o.id=chosen_id;
 IF internal_selection IS NULL THEN SELECT jsonb_build_object('id',o.id,'name',c.name,'amount_cents',o.amount_cents::text,'internal_only',true) INTO internal_selection FROM gewerkora_v2.offers o JOIN gewerkora_v2.companies c ON c.id=o.company_id WHERE o.job_id=p_job AND o.id=chosen_id;END IF;
 END IF;
 RETURN jsonb_build_object('internal_selection',internal_selection,'budget',budget_data,'budget_offers',budget_offer_data,'lv',jsonb_build_object('revision',lv_rev::text,'approved',coalesce(lv_current_approved,false),'positions',coalesce(jsonb_array_length(lv_payload->'positions'),0)),'schedule',schedule_data,'request_start',request_data->>'requested_start','request_end',request_data->>'latest_start_local','selected_amount_cents',offer_amount,'commission_ref',commission_ref,'activities',activity_data,'job_id',p_job,'internal_only',true,'pilot',pilot,'steps',out_rows,'phase_count',10,'phase_done',phase_done,'step_count',n,'step_done',done,'next',nxt,'preclose_ready',preclose,'closed',closed,'process_hash',basis_hash,'invoice',invoice_data,'fee_gross_cents',fee_data->>'gross_cents','open_tasks',open_tasks,'overdue_tasks',(SELECT count(*) FROM gewerkora_v2.case_tasks WHERE job_id=p_job AND done_at IS NULL AND due_on<(now() AT TIME ZONE 'Europe/Berlin')::date),'documents',(SELECT coalesce(jsonb_agg(x),'[]'::jsonb) FROM jsonb_array_elements(doc_data)x WHERE x->>'state'<>'deleted'));
END $function$;
CREATE OR REPLACE FUNCTION gewerkora_erp.process_work_read_record(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE st jsonb; j gewerkora_v2.jobs%rowtype; contact_row gewerkora_v2.request_contacts%rowtype; annotation gewerkora_admin_security.case_contact_history%rowtype; f gewerkora_erp.fee_plans%rowtype; lv jsonb; v bigint; n jsonb; inv jsonb;
BEGIN
 SELECT * INTO STRICT j FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct');
 st:=gewerkora_erp.process_state(p_job); inv:=st->'invoice';
 SELECT * INTO contact_row FROM gewerkora_v2.request_contacts WHERE job_id=p_job;
 SELECT * INTO annotation FROM gewerkora_admin_security.case_contact_history WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 SELECT * INTO f FROM gewerkora_erp.fee_plans WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 SELECT id,payload INTO v,lv FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 SELECT coalesce(jsonb_object_agg(kind,jsonb_build_object('code',code,'date',assigned_at,'source',source)),'{}') INTO n FROM gewerkora_erp.case_numbers WHERE job_id=p_job;
 RETURN jsonb_build_object('job_id',p_job,'internal_only',true,'fields',gewerkora_erp.process_work_fields(),'numbers',n,'intake',jsonb_build_object('title',j.title,'sector',j.sector,'description_present',length(btrim(j.public_description))>0,'description',j.public_description,'editable',j.status='pending' AND NOT gewerkora_erp.is_pilot_case(j.id),'region',j.region,'created_at',j.created_at,'kind',j.kind,'source',CASE WHEN j.source_id IS NOT NULL THEN 'Externe Quelle' ELSE 'Vorgangsakte' END),'contact',jsonb_build_object('name',coalesce(nullif(btrim(annotation.name),''),nullif(btrim(contact_row.contact_name),'')),'email_present',coalesce(length(btrim(annotation.email))>0,false) OR coalesce(length(btrim(contact_row.contact_email))>0,false),'phone_present',coalesce(length(btrim(annotation.phone))>0,false) OR coalesce(length(btrim(contact_row.contact_phone))>0,false),'type',(SELECT customer_type FROM gewerkora_v2.test_request_details WHERE job_id=p_job)),
 'lv',jsonb_build_object('revision',v::text,'description_present',coalesce(length(btrim(lv->>'description'))>0,false),'location',lv->>'location','conditions_present',coalesce(length(btrim(lv->>'conditions'))>0 OR length(btrim(lv->>'materials'))>0 OR length(btrim(lv->>'questions'))>0,false),'positions',coalesce(lv->'positions','[]')),
 'candidates',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.name),'[]') FROM (SELECT c.id,c.name,c.status,c.contact_hint,q.qualification,q.evidence,q.capacity,q.capacity_note,q.checked_at FROM gewerkora_v2.case_candidates c LEFT JOIN gewerkora_v2.candidate_checks q ON q.candidate_id=c.id WHERE c.job_id=p_job ORDER BY c.name LIMIT 100)x),
 'contacts',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.id DESC),'[]') FROM (SELECT a.id,a.candidate_id,c.name,a.channel,a.contact_on,a.response_due,a.content FROM gewerkora_erp.process_contact_records a JOIN gewerkora_v2.case_candidates c ON c.id=a.candidate_id WHERE a.job_id=p_job ORDER BY a.id DESC LIMIT 30)x),
 'offers',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC NULLS LAST),'[]') FROM (SELECT o.id,c.name,'marketplace' source,o.amount_cents::text amount_cents,b.basis,b.start_on,b.end_on,o.description,NULL::text reference,NULL::date received_on,NULL::date valid_until,NULL::text source_note,NULL::timestamptz created_at FROM gewerkora_v2.offers o JOIN gewerkora_v2.companies c ON c.id=o.company_id LEFT JOIN LATERAL(SELECT basis,start_on,end_on FROM gewerkora_erp.customer_budget_offer_reviews v WHERE v.offer_id=o.id AND v.job_id=p_job AND v.budget_revision=(SELECT id FROM gewerkora_erp.customer_budget_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1) ORDER BY id DESC LIMIT 1)b ON true WHERE o.job_id=p_job UNION ALL SELECT o.id,c.name,'received',o.amount_cents::text,o.basis,o.start_on,o.end_on,o.description,o.reference,o.received_on,o.valid_until,o.source_note,o.created_at FROM gewerkora_erp.received_offers o JOIN gewerkora_v2.case_candidates c ON c.id=o.candidate_id WHERE o.job_id=p_job LIMIT 100)x),
 'fee',CASE WHEN f.id IS NULL THEN NULL ELSE jsonb_build_object('gross_cents',f.gross_cents::text,'payer_side',f.payer_side,'scope',f.scope,'success_condition',f.success_condition,'due_condition',f.due_condition) END,
 'paid_cents',(SELECT coalesce(sum(e.cents),0)::text FROM gewerkora_erp.payment_entries e WHERE e.document_id=(inv->>'id')::uuid),
 'tasks',(SELECT coalesce(jsonb_agg(to_jsonb(x)),'[]') FROM (SELECT id,title,due_on,done_at FROM gewerkora_v2.case_tasks WHERE job_id=p_job ORDER BY done_at NULLS FIRST,due_on NULLS LAST LIMIT 30)x),
 'support',(SELECT coalesce(jsonb_agg(to_jsonb(x)),'[]') FROM (SELECT t.id,t.title,t.priority,coalesce(e.state,'open') state FROM gewerkora_erp.support_tickets t LEFT JOIN LATERAL(SELECT state FROM gewerkora_erp.support_events WHERE ticket_id=t.id ORDER BY id DESC LIMIT 1)e ON true WHERE t.job_id=p_job ORDER BY t.created_at DESC LIMIT 30)x),
 'open_support',(SELECT count(*) FROM gewerkora_erp.support_tickets t WHERE t.job_id=p_job AND coalesce((SELECT state FROM gewerkora_erp.support_events WHERE ticket_id=t.id ORDER BY id DESC LIMIT 1),'open')<>'resolved'),
 'stage',coalesce((SELECT stage FROM gewerkora_v2.case_work WHERE job_id=p_job),'new'),
 'reviews',(SELECT coalesce(jsonb_object_agg(step_key,jsonb_build_object('payload',payload,'created_at',created_at,'event_id',event_id,'current',current_review)),'{}') FROM (SELECT DISTINCT ON(r.step_key) r.step_key,r.payload,r.created_at,r.event_id,coalesce(e.id=r.event_id AND e.action='confirm' AND (SELECT (x->>'done')::boolean FROM jsonb_array_elements(st->'steps') x WHERE x->>'key'=r.step_key),false) current_review FROM gewerkora_erp.process_work_reviews r LEFT JOIN LATERAL(SELECT id,action FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key=r.step_key ORDER BY id DESC LIMIT 1)e ON true WHERE r.job_id=p_job ORDER BY r.step_key,r.id DESC)x),
 'notes',(SELECT coalesce(jsonb_object_agg(step_key,jsonb_build_object('note',note,'created_at',created_at)),'{}') FROM (SELECT DISTINCT ON(step_key) step_key,note,created_at FROM gewerkora_erp.process_work_notes WHERE job_id=p_job ORDER BY step_key,id DESC)x));
END $function$;
CREATE OR REPLACE FUNCTION gewerkora_erp.process_work_write_record(p_job uuid, p_step text, p_action text, p_hash text, p_data jsonb, p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE st jsonb; step jsonb; spec jsonb; item jsonb; k text; t text; v text; note_text text:=''; ev bigint; res jsonb; positions jsonb; pos jsonb; idx int; candidate uuid; dt date; amount bigint; offer_id uuid;
BEGIN
 IF p_actor IS NULL OR p_action NOT IN ('review','note','contact','offer','request_edit') OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR length(p_data::text)>26000 THEN RAISE EXCEPTION 'Invalid work data';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;IF NOT FOUND THEN RAISE EXCEPTION 'Case required';END IF;
 IF EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active') THEN RAISE EXCEPTION 'Case is archived';END IF;
 st:=gewerkora_erp.process_state(p_job);SELECT x INTO STRICT step FROM jsonb_array_elements(st->'steps')x WHERE x->>'key'=p_step;
 IF step->>'hash' IS DISTINCT FROM p_hash THEN RAISE EXCEPTION 'Process evidence changed' USING ERRCODE='40001';END IF;
 IF p_action='request_edit' THEN
 IF p_step<>'request' OR NOT EXISTS(SELECT 1 FROM gewerkora_v2.jobs j WHERE j.id=p_job AND j.status='pending' AND NOT gewerkora_erp.is_pilot_case(j.id)) OR p_data->>'confirmed' IS DISTINCT FROM 'true' OR length(btrim(coalesce(p_data->>'title',''))) NOT BETWEEN 3 AND 120 OR length(btrim(coalesce(p_data->>'region',''))) NOT BETWEEN 2 AND 150 OR length(btrim(coalesce(p_data->>'description',''))) NOT BETWEEN 3 AND 2000 THEN RAISE EXCEPTION 'Request edit unavailable';END IF;
 UPDATE gewerkora_v2.jobs SET title=btrim(p_data->>'title'),region=btrim(p_data->>'region'),public_description=btrim(p_data->>'description') WHERE id=p_job;
 ELSIF p_action='note' THEN
  v:=btrim(coalesce(p_data->>'note',''));IF length(v) NOT BETWEEN 3 AND 1500 THEN RAISE EXCEPTION 'Work note required';END IF;
  INSERT INTO gewerkora_erp.process_work_notes(job_id,step_key,note,actor_id) VALUES(p_job,p_step,v,p_actor);
 ELSIF p_action='contact' THEN
  IF p_step<>'contacted' THEN RAISE EXCEPTION 'Invalid work action';END IF;
  candidate:=(p_data->>'candidate')::uuid; dt:=(p_data->>'date')::date;v:=btrim(coalesce(p_data->>'result',''));
  IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.case_candidates WHERE id=candidate AND job_id=p_job) OR dt IS NULL OR dt>(now() AT TIME ZONE 'Europe/Berlin')::date OR coalesce(p_data->>'channel','') NOT IN ('Telefon','E-Mail','Persönlich','Schriftlich') OR length(v) NOT BETWEEN 3 AND 1500 OR nullif(p_data->>'due','')::date<dt OR p_data->>'confirmed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Contact evidence required';END IF;
  INSERT INTO gewerkora_erp.process_contact_records(job_id,candidate_id,channel,contact_on,content,response_due,actor_id) VALUES(p_job,candidate,p_data->>'channel',dt,v,nullif(p_data->>'due','')::date,p_actor);
  UPDATE gewerkora_v2.case_candidates SET status='contacted' WHERE id=candidate AND status='found';
 ELSIF p_action='offer' THEN
  IF p_step<>'offers' THEN RAISE EXCEPTION 'Invalid work action';END IF;
  candidate:=(p_data->>'candidate')::uuid; dt:=(p_data->>'date')::date;amount:=(p_data->>'amount_cents')::bigint;offer_id:=(p_data->>'id')::uuid;
  IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.case_candidates WHERE id=candidate AND job_id=p_job) OR dt IS NULL OR dt>(now() AT TIME ZONE 'Europe/Berlin')::date OR amount IS NULL OR amount NOT BETWEEN 1 AND 10000000000 OR coalesce(p_data->>'basis','') NOT IN ('gross','net','unknown') OR length(btrim(coalesce(p_data->>'reference',''))) NOT BETWEEN 1 AND 160 OR length(btrim(coalesce(p_data->>'description',''))) NOT BETWEEN 3 AND 3000 OR length(btrim(coalesce(p_data->>'source_note',''))) NOT BETWEEN 3 AND 1000 OR nullif(p_data->>'valid_until','')::date<dt OR nullif(p_data->>'start_on','')::date>nullif(p_data->>'end_on','')::date OR p_data->>'confirmed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Offer evidence required';END IF;
  INSERT INTO gewerkora_erp.received_offers(id,job_id,candidate_id,reference,received_on,valid_until,amount_cents,basis,start_on,end_on,description,source_note,actor_id) VALUES(offer_id,p_job,candidate,btrim(p_data->>'reference'),dt,nullif(p_data->>'valid_until','')::date,amount,p_data->>'basis',nullif(p_data->>'start_on','')::date,nullif(p_data->>'end_on','')::date,btrim(p_data->>'description'),btrim(p_data->>'source_note'),p_actor);
 ELSE
  spec:=gewerkora_erp.process_work_fields()->p_step;
  IF spec IS NULL OR step->>'mode'<>'manual' OR NOT (step->>'eligible')::boolean OR (step->>'pilot_block')::boolean OR p_data->>'confirmed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Process prerequisites missing';END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(spec) LOOP
   k:=item->>0;t:=item->>2;v:=btrim(coalesce(p_data->>k,''));
   IF t='check' THEN IF v<>'true' THEN RAISE EXCEPTION 'Work review incomplete';END IF;
   ELSIF t='choice' THEN IF NOT ((item->3) ? v) THEN RAISE EXCEPTION 'Work review incomplete';END IF;
   ELSIF t='date' THEN IF v !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' OR v::date>(now() AT TIME ZONE 'Europe/Berlin')::date OR v::date<'2000-01-01'::date THEN RAISE EXCEPTION 'Work review date invalid';END IF;
   ELSIF t='candidate' THEN
    IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.case_candidates c WHERE c.job_id=p_job AND c.id=nullif(v,'')::uuid AND (p_step<>'qualification_review' OR EXISTS(SELECT 1 FROM gewerkora_v2.candidate_checks q WHERE q.candidate_id=c.id AND q.qualification='reviewed' AND length(btrim(q.evidence))>0)) AND (p_step<>'response' OR EXISTS(SELECT 1 FROM gewerkora_erp.process_contact_records a WHERE a.job_id=p_job AND a.candidate_id=c.id))) THEN RAISE EXCEPTION 'Work candidate invalid';END IF;
   ELSIF t='offer' THEN
    IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.offers o WHERE o.job_id=p_job AND o.id=nullif(v,'')::uuid UNION ALL SELECT 1 FROM gewerkora_erp.received_offers o WHERE o.job_id=p_job AND o.id=nullif(v,'')::uuid) THEN RAISE EXCEPTION 'Work offer invalid';END IF;
   ELSIF t='percent' THEN IF v !~ '^[0-9]{1,3}$' OR v::int NOT BETWEEN 0 AND 100 THEN RAISE EXCEPTION 'Work progress invalid';END IF;
   ELSIF t='positions' THEN
    SELECT payload->'positions' INTO positions FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
    IF jsonb_typeof(p_data->k) IS DISTINCT FROM 'array' OR jsonb_array_length(p_data->k)<>jsonb_array_length(positions) OR jsonb_array_length(positions)=0 THEN RAISE EXCEPTION 'LV position review incomplete';END IF;
    FOR idx IN 0..jsonb_array_length(positions)-1 LOOP pos:=p_data->k->idx;IF pos->>'checked' IS DISTINCT FROM 'true' OR pos->>'index' IS DISTINCT FROM idx::text OR length(coalesce(pos->>'note',''))>400 OR ((coalesce(positions->idx->>'quantity','')='' OR coalesce(positions->idx->>'trade','')='') AND length(btrim(coalesce(pos->>'note','')))<3) THEN RAISE EXCEPTION 'LV position review incomplete';END IF;END LOOP;
   ELSE IF length(v) NOT BETWEEN 3 AND (CASE WHEN t='text' THEN 200 ELSE 1500 END) THEN RAISE EXCEPTION 'Work review incomplete';END IF;
   END IF;
  END LOOP;
  IF p_step='decision' AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(st->'steps')x WHERE x->>'key'='compare' AND (x->>'done')::boolean) THEN RAISE EXCEPTION 'Compare offers first';END IF;
  IF p_step='commission' AND (st->'invoice'->>'gross_cents')::bigint IS DISTINCT FROM (st->>'fee_gross_cents')::bigint THEN RAISE EXCEPTION 'Commission amount mismatch';END IF;
  note_text:='Fachprüfung dokumentiert: '||(step->>'title')||CASE WHEN length(btrim(coalesce(p_data->>'note','')))>0 THEN chr(10)||left(btrim(p_data->>'note'),1200) ELSE '' END;
  res:=gewerkora_erp.process_write_record(p_job,p_step,'confirm',p_hash,note_text,NULL,p_actor);
  SELECT id INTO STRICT ev FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key=p_step ORDER BY id DESC LIMIT 1;
  INSERT INTO gewerkora_erp.process_work_reviews(job_id,step_key,event_id,payload,actor_id) VALUES(p_job,p_step,ev,p_data,p_actor);
 END IF;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.process.work.'||p_action,p_job);
 RETURN jsonb_build_object('recorded',true,'external_action',false,'step',p_step);
END $function$;
CREATE OR REPLACE FUNCTION gewerkora_erp.case_list_can_trash(p_job uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT EXISTS(SELECT 1 FROM gewerkora_v2.jobs j WHERE j.id=p_job AND j.kind IN ('request','sos','direct') AND j.status='pending' AND NOT gewerkora_erp.is_pilot_case(j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.received_offers o WHERE o.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.process_contact_records c WHERE c.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_v2.offers o WHERE o.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_v2.awards a WHERE a.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_v2.commissions c WHERE c.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_invoices i WHERE i.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.order_doc_versions d WHERE d.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.order_closure_reviews c WHERE c.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_v2.case_tasks t WHERE t.job_id=j.id AND t.done_at IS NULL))
$function$;
CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_template(p_job uuid, p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare j gewerkora_v2.jobs%rowtype; r gewerkora_v2.request_contacts%rowtype; f gewerkora_erp.fee_plans%rowtype; n jsonb; label text; content text; prefix text; payment text; company_name text; company_email text; selection jsonb;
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
 if p_kind in ('order_confirmation','mediation_agreement','order_sheet','company_comparison','completion_report') then
 selection:=gewerkora_erp.process_state(p_job)->'internal_selection';
 if selection->>'name' is not null then content:=content||chr(10)||chr(10)||'Intern dokumentierte Kundenentscheidung (keine Beauftragung): '||(selection->>'name')||'; Angebotsreferenz: '||coalesce(selection->>'reference','im Vorgang hinterlegt');end if;
 end if;
 return jsonb_build_object('title',label,'body',prefix||content);
end $function$;