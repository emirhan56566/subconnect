-- Staging only. Approval, dispatch, payment and closure are isolated test doubles. Always roll back.
begin;set local search_path=pg_catalog,gewerkora_erp;set local statement_timeout='10s';
create temp table approvals(target_id uuid,kind text,outcome text,recorded_at timestamptz,actor_id uuid);
create temp table dispatch(document_id uuid,status text);
create temp table cash(document_id uuid,id bigint,cents bigint,recorded_at timestamptz,actor_id uuid,note text);
create temp table closure(job_id uuid,id bigint,snapshot jsonb,created_at timestamptz,actor_id uuid);
create function pg_temp.snap(p_job uuid) returns jsonb language sql as $f$
with docs as (select distinct on(document_id) id,state from gewerkora_erp.order_doc_versions where job_id=p_job order by document_id,id desc),
inv as (select d.id,d.gross_cents,d.net_cents,l.plan_id,exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') cancelled,coalesce((select sum(p.cents)::bigint from pg_temp.cash p where p.document_id=d.id),0) paid from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id where l.job_id=p_job)
select jsonb_build_object('order_number',gewerkora_erp.case_number_info(p_job)->>'order_number',
 'stage',coalesce((select stage from gewerkora_v2.case_work where job_id=p_job),'new'),
 'open_tasks',(select count(*) from gewerkora_v2.case_tasks where job_id=p_job and done_at is null),
 'task_revision',(select coalesce(max(greatest(created_at,done_at))::text,'') from gewerkora_v2.case_tasks where job_id=p_job),
 'drafts',(select count(*) from docs where state='draft'),'documents',(select count(*) from docs where state<>'deleted'),
 'document_revision',(select coalesce(max(id),0)::text from docs),
 'fee_revision',(select coalesce(max(id),0)::text from gewerkora_erp.fee_plans where job_id=p_job),
 'invoice',(select to_jsonb(i) from inv i),
 'payment_revision',(select coalesce(max(p.id),0)::text from pg_temp.cash p join inv i on i.id=p.document_id),
 'case_updated_at',(select updated_at from gewerkora_v2.case_work where job_id=p_job),
 'status',(select status from gewerkora_v2.jobs where id=p_job),'pilot',gewerkora_erp.is_pilot_case(p_job))
$f$;
create function pg_temp.flow(p_job uuid) returns jsonb language plpgsql as $f$
DECLARE quality jsonb; accepted boolean; j gewerkora_v2.jobs%rowtype; nums jsonb; snap jsonb; contact_data jsonb; request_data jsonb; contact_ok boolean; candidate_data jsonb; candidate_count bigint; qualified boolean; qualified_available boolean; contacted boolean; offer_data jsonb; offer_count bigint; award_data jsonb; doc_data jsonb; proof_data jsonb; proof_doc boolean; report_doc boolean; offer_doc boolean; contract_doc boolean; drafts bigint; fee_data jsonb; invoice_data jsonb; active_invoice boolean; approved boolean; sent boolean; paid boolean; payment_revision text; support_data jsonb; open_support bigint; open_tasks bigint; step_rows jsonb; out_rows jsonb; basis_hash text; preclose boolean; closed boolean; close_review record; n int; done int; phase_done int; nxt jsonb; pilot boolean; schedule_data jsonb; activity_data jsonb; offer_amount text; offer_label text; commission_ref text; lv_rev bigint; lv_payload jsonb; lv_basis jsonb; lv_hash text; lv_review bigint; lv_customer bigint; lv_ok boolean; lv_current_approved boolean; budget_data jsonb; budget_offer_data jsonb; contact_records jsonb; received_offer_data jsonb; received_count bigint; lv_offer_basis jsonb; internal_selection jsonb; chosen_id uuid;
BEGIN
 SELECT * INTO STRICT j FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct');
 budget_data:=gewerkora_erp.budget_snapshot(p_job);budget_offer_data:=gewerkora_erp.budget_offer_read_record(p_job); nums:=gewerkora_erp.case_number_info(p_job); snap:=pg_temp.snap(p_job);pilot:=gewerkora_erp.is_pilot_case(p_job);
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
 SELECT exists(SELECT 1 FROM pg_temp.approvals a WHERE a.target_id=(invoice_data->>'id')::uuid AND a.kind='test_invoice_review' AND a.outcome='test_review_only') INTO approved;
 SELECT exists(SELECT 1 FROM pg_temp.dispatch h WHERE h.document_id=(invoice_data->>'id')::uuid AND h.status IN ('sent','delivered')) OR exists(SELECT 1 FROM gewerkora_admin_security.invoice_mail_attempts a JOIN gewerkora_admin_security.invoice_mail_events e ON e.attempt_id=a.id WHERE a.document_id=(invoice_data->>'id')::uuid AND e.event='accepted' AND NOT EXISTS(SELECT 1 FROM gewerkora_admin_security.invoice_mail_events e2 WHERE e2.attempt_id=a.id AND e2.delivery_status IN ('bounced','failed','complained','canceled','suppressed'))) INTO sent;
 SELECT coalesce(sum(cents),0)=(invoice_data->>'gross_cents')::bigint,coalesce(max(id),0)::text INTO paid,payment_revision FROM pg_temp.cash WHERE document_id=(invoice_data->>'id')::uuid;
 SELECT count(*) FILTER(WHERE coalesce(e.state,'open')<>'resolved'),coalesce(jsonb_agg(jsonb_build_array(t.id,e.id,e.state) ORDER BY t.id),'[]'::jsonb) INTO open_support,support_data FROM gewerkora_erp.support_tickets t LEFT JOIN LATERAL(SELECT id,state FROM gewerkora_erp.support_events WHERE ticket_id=t.id ORDER BY id DESC LIMIT 1)e ON true WHERE t.job_id=p_job;
 SELECT count(*) INTO open_tasks FROM gewerkora_v2.case_tasks WHERE job_id=p_job AND done_at IS NULL;
 SELECT id,payload INTO lv_rev,lv_payload FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 lv_basis:=coalesce(to_jsonb(lv_rev::text),'null'::jsonb);
 lv_hash:=encode(sha256(convert_to(lv_basis::text,'UTF8')),'hex');
 SELECT e.id INTO lv_review FROM (SELECT * FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key='lv_review' ORDER BY id DESC LIMIT 1)e WHERE action='confirm' AND evidence_hash=lv_hash;
 SELECT e.id INTO lv_customer FROM (SELECT * FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key='lv_customer' ORDER BY id DESC LIMIT 1)e WHERE action='confirm' AND evidence_hash=lv_hash;
 lv_ok:=coalesce(lv_rev IS NOT NULL AND length(btrim(lv_payload->>'description'))>0 AND jsonb_array_length(lv_payload->'positions')>0,false);
 SELECT coalesce(jsonb_object_agg(y.kind,jsonb_build_object('revision',y.id::text,'data',y.payload,'at',y.created_at)),'{}') INTO quality FROM (select distinct on(kind) * from gewerkora_erp.quality_records where job_id=p_job order by kind,id desc)y;
 accepted:=coalesce(quality#>>'{acceptance,data,defects}' in ('Keine','Behoben') and quality#>>'{acceptance,data,schedule_revision}'=schedule_data->>'revision' and (quality#>>'{acceptance,data,end}')::date<=(now() at time zone 'Europe/Berlin')::date,false);
 WITH definitions(ord,phase_no,phase_key,phase_title,step_key,title,guide,tab,mode,eligible,basis) AS (VALUES
(1,1,'intake','Anfrageeingang','request','Anfrage erfasst','Vorgang mit Titel, Gewerk, Beschreibung und Ort muss tatsächlich in der Datenbank vorhanden sein.','overview','auto',coalesce(length(btrim(j.title))>0 AND length(btrim(j.sector))>0 AND length(btrim(j.region))>0 AND length(btrim(j.public_description))>0,false),jsonb_build_array(j.created_at,j.title,j.sector,j.region,j.public_description)),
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
(17,5,'selection','Angebotsvergleich & Auswahl','compare','Angebote verglichen','Preis, Leistungsumfang, Qualifikation und Kapazität vergleichen; bei Einzelangebot Auswahl begründen.','offers','manual',offer_count+received_count>0,coalesce((jsonb_build_array(offer_data,received_offer_data,candidate_data,(SELECT coalesce(jsonb_agg(z order by z->>'document_id'),'[]'::jsonb) FROM jsonb_array_elements(doc_data)z WHERE z->>'kind'='offer'),lv_basis,budget_data->'revision',budget_offer_data,lv_offer_basis)),'null'::jsonb)),
(18,5,'selection','Angebotsvergleich & Auswahl','decision','Kundenentscheidung dokumentiert','Auswahlentscheidung des Kunden mit Nachweis festhalten. Keine automatische Auftragsvergabe.','offers','manual',offer_count+received_count>0,coalesce((jsonb_build_array(offer_data,received_offer_data,candidate_data,award_data,lv_basis,budget_data->'revision',budget_offer_data,lv_offer_basis,(SELECT max(id) FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key='compare'))),'null'::jsonb)),
(19,6,'contract','Auftrag & Verträge','order_number','Auftragsnummer vergeben','Anfrage intern in einen Auftrag übernehmen oder manuell anlegen.','overview','auto',coalesce((nums->>'order_number' is not null),false),coalesce((nums->'order_number'),'null'::jsonb)),
(20,6,'contract','Auftrag & Verträge','contract_review','Vertragsgrundlagen geprüft','Vermittlungsbedingungen, Rollen und erforderliche Unterlagen prüfen und intern dokumentieren; keine rechtliche Freigabe.','contracts','manual',coalesce((nums->>'order_number' is not null and contract_doc),false),coalesce((jsonb_build_array(award_data,(select coalesce(jsonb_agg(z order by z->>'document_id'),'[]'::jsonb) from jsonb_array_elements(doc_data) z where z->>'kind' in ('mediation_agreement','commission_agreement','order_confirmation')))),'null'::jsonb)),
(21,6,'contract','Auftrag & Verträge','fee','Vergütung geplant','Gebührenschuldner, Bruttobetrag und Bedingungen im Vergütungsentwurf hinterlegen.','contracts','auto',coalesce(fee_data is not null AND (fee_data->>'gross_cents')::bigint>0 AND length(btrim(fee_data->>'scope'))>0 AND length(btrim(fee_data->>'success_condition'))>0 AND length(btrim(fee_data->>'due_condition'))>0,false),coalesce((fee_data),'null'::jsonb)),
(22,7,'delivery','Auftragsbegleitung','schedule','Termine abgestimmt','Verbindliche Ausführungstermine und Zuständigkeit mit den Beteiligten abstimmen und dokumentieren.','budget','manual',coalesce((nums->>'order_number' is not null AND schedule_data->>'start_on' is not null AND schedule_data->>'end_on' is not null),false),jsonb_build_array(j.deadline,request_data,schedule_data,budget_data->'revision')),
(23,7,'delivery','Auftragsbegleitung','monitor','Leistungsfortschritt dokumentiert','Rückmeldungen, Abweichungen und nächste Schritte nachvollziehbar dokumentieren.','communication','manual',coalesce((nums->>'order_number' is not null),false),jsonb_build_array(nums->'order_number',schedule_data,lv_basis)),
(24,7,'delivery','Auftragsbegleitung','support','Offene Supportfälle geklärt','Offene Beschwerden und Supportfälle prüfen; auch bei keinem Fall ausdrücklich bestätigen.','support','manual',coalesce((open_support=0),false),coalesce((support_data),'null'::jsonb)),
(25,8,'completion','Leistungsabschluss','success','Vermittlungserfolg bestätigt','Vereinbarte Erfolgsbedingungen anhand von Rückmeldung und Nachweis prüfen.','communication','manual',coalesce((fee_data is not null),false),coalesce((jsonb_build_array(fee_data,award_data,(select coalesce(jsonb_agg(z order by z->>'document_id'),'[]'::jsonb) from jsonb_array_elements(proof_data) z where z->>'kind'='mediation_evidence'),(SELECT max(id) FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key='decision'))),'null'::jsonb)),
(26,8,'completion','Leistungsabschluss','proof','Abschlussnachweise vorhanden','Aktuellen Vermittlungs-, Leistungsnachweis oder Abschlussbericht erstellen und intern prüfen.','documents','auto',coalesce((proof_doc and accepted),false),jsonb_build_array(proof_data,quality->'acceptance')),
(27,9,'finance','Rechnung & Zahlung','invoice','Rechnung generiert','Nur aktive, verknüpfte Testrechnung; Storno oder Widerruf öffnet den Schritt erneut.','finance','auto',coalesce((active_invoice),false),coalesce((invoice_data),'null'::jsonb)),
(28,9,'finance','Rechnung & Zahlung','approval','Rechnung freigegeben','Original-PDF prüfen und in der Auftragsakte freigeben.','finance','auto',coalesce((active_invoice and approved),false),coalesce((invoice_data),'null'::jsonb)),
(29,9,'finance','Rechnung & Zahlung','sent','Testversand dokumentiert','Erfolgreichen Testversand oder ausdrücklich dokumentierten manuellen Testversand prüfen. Kein echter Kundenversand.','finance','auto',coalesce((active_invoice and approved and sent),false),coalesce((invoice_data),'null'::jsonb)),
(30,9,'finance','Rechnung & Zahlung','paid','Zahlung vollständig erfasst','Zahlung im Testledger vollständig erfassen. Teilzahlung reicht nicht.','finance','auto',coalesce((active_invoice and approved and paid),false),coalesce((invoice_data),'null'::jsonb)),
(31,9,'finance','Rechnung & Zahlung','commission','Provision kontrolliert','Freigegebenen und vollständig bezahlten Testbetrag mit der Provisionsübersicht abgleichen und bestätigen.','finance','manual',coalesce((active_invoice and approved and paid),false),coalesce((jsonb_build_array(invoice_data,payment_revision)),'null'::jsonb)),
(32,10,'close','Endgültiger Abschluss','tasks','Keine offenen Pflichtaufgaben','Alle offenen Vorgangsaufgaben erledigen. Aufgaben dürfen nicht einfach als Nachweis der Prozessphase gelten.','tasks','auto',coalesce((open_tasks=0),false),coalesce((to_jsonb(open_tasks)),'null'::jsonb)),
(33,10,'close','Endgültiger Abschluss','report','Abschlussdokumentation erstellt','Aktuellen Abschlussbericht intern prüfen; ungeprüfte Dokumententwürfe bereinigen.','documents','auto',coalesce((report_doc and drafts=0 and quality ? 'final'),false),jsonb_build_array(doc_data,quality->'final')),
(34,10,'close','Endgültiger Abschluss','internal_stage','Interne Bearbeitung beendet','Erst nach Prüfung aller operativen Aufgaben die interne Phase auf Erledigt setzen.','overview','auto',coalesce(snap->>'stage'='done' AND open_tasks=0 AND open_support=0 AND report_doc AND drafts=0 AND active_invoice AND approved AND paid AND accepted AND quality ? 'final',false),coalesce((snap->'stage'),'null'::jsonb)),
(35,10,'close','Endgültiger Abschluss','closed','Abschlussprüfung bestätigt','Alle Pflichtschritte und Abschlussbedingungen prüfen und die interne Abschlussprüfung bestätigen.','overview','closure',coalesce((false),false),coalesce((null::jsonb),'null'::jsonb))
), hashed AS (SELECT d.*,encode(sha256(convert_to(d.basis::text,'UTF8')),'hex') hash FROM definitions d),
 ranked AS (SELECT h.*,e.action,e.note,e.actor_id,e.created_at,e.due_on,e.evidence_hash,
 (SELECT jsonb_build_object('id',t.id,'due_on',t.due_on,'assignee',a.assignee,'state',a.state) FROM gewerkora_erp.process_task_links l JOIN gewerkora_v2.case_tasks t ON t.id=l.task_id LEFT JOIN gewerkora_v2.staff_assignments a ON a.task_id=t.id WHERE l.job_id=p_job AND l.step_key=h.step_key AND t.done_at IS NULL ORDER BY t.created_at DESC LIMIT 1) task
 FROM hashed h LEFT JOIN LATERAL (SELECT action,note,actor_id,created_at,due_on,evidence_hash FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key=h.step_key ORDER BY id DESC LIMIT 1)e ON true)
 SELECT jsonb_agg(jsonb_build_object('ord',ord,'phase_no',phase_no,'phase_key',phase_key,'phase_title',phase_title,'key',step_key,'title',title,'guide',guide,'tab',tab,'mode',mode,'eligible',eligible,'hash',hash,'done',CASE WHEN mode='auto' THEN eligible WHEN mode='manual' THEN eligible AND coalesce(action='confirm' AND evidence_hash=hash,false) ELSE false END,'note',note,'actor',actor_id,'recorded_at',created_at,'waiting',coalesce(action='waiting' AND evidence_hash=hash,false),'due_on',coalesce(task->>'due_on',due_on::text),'task',task,'stale',coalesce(action='confirm' AND (evidence_hash<>hash OR NOT eligible),false),'exempt',step_key='support' AND support_data='[]'::jsonb AND exists(select 1 from gewerkora_erp.process_work_reviews wr where wr.job_id=p_job and wr.event_id=(select max(pe.id) from gewerkora_erp.process_events pe where pe.job_id=p_job and pe.step_key='support') and wr.payload->>'resolution'='Nicht erforderlich'),'pilot_block',pilot AND phase_no=9) ORDER BY ord) INTO step_rows FROM ranked;
 SELECT coalesce(bool_and((x->>'done')::boolean),false),encode(sha256(convert_to(jsonb_agg(jsonb_build_array(x->>'key',x->>'hash',x->>'done',x->>'recorded_at') ORDER BY (x->>'ord')::int)::text,'UTF8')),'hex') INTO preclose,basis_hash FROM jsonb_array_elements(step_rows)x WHERE x->>'key'<>'closed';
 SELECT snapshot,created_at,actor_id INTO close_review FROM pg_temp.closure WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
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
 WHEN 'approval' THEN (SELECT max(recorded_at) FROM pg_temp.approvals WHERE target_id=(invoice_data->>'id')::uuid AND kind='test_invoice_review' AND outcome='test_review_only')
 WHEN 'paid' THEN (SELECT max(recorded_at) FROM pg_temp.cash WHERE document_id=(invoice_data->>'id')::uuid)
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
 UNION ALL SELECT e.recorded_at,e.actor_id,'Testrechnung freigegeben','evidence',invoice_data->>'number' FROM pg_temp.approvals e WHERE e.target_id=(invoice_data->>'id')::uuid AND e.kind='test_invoice_review' AND e.outcome='test_review_only'
 UNION ALL SELECT e.recorded_at,e.actor_id,'Testzahlung erfasst','evidence',e.note FROM pg_temp.cash e WHERE e.document_id=(invoice_data->>'id')::uuid
 UNION ALL SELECT d.created_at,null,'Testrechnung storniert / widerrufen','evidence',d.document_number FROM gewerkora_billing.test_documents d WHERE d.original_id=(invoice_data->>'id')::uuid AND d.kind='cancellation'
 UNION ALL SELECT c.created_at,c.actor_id,'Interne Abschlussprüfung bestätigt','evidence',null FROM pg_temp.closure c WHERE c.job_id=p_job
 ORDER BY created_at DESC LIMIT 12)a;
 SELECT coalesce(jsonb_agg(x||jsonb_build_object('current',coalesce(x->>'key'=nxt->>'key',false)) ORDER BY (x->>'ord')::int),'[]') INTO out_rows FROM jsonb_array_elements(out_rows)x;
 SELECT coalesce((x->>'done')::boolean,false) INTO lv_current_approved FROM jsonb_array_elements(out_rows)x WHERE x->>'key'='lv_approved';
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(out_rows)x WHERE x->>'key'='decision' AND (x->>'done')::boolean) THEN
 SELECT (r.payload->>'offer')::uuid INTO chosen_id FROM gewerkora_erp.process_work_reviews r JOIN gewerkora_erp.process_events e ON e.id=r.event_id WHERE r.job_id=p_job AND r.step_key='decision' ORDER BY r.id DESC LIMIT 1;
 SELECT jsonb_build_object('id',o.id,'name',c.name,'amount_cents',o.amount_cents::text,'basis',o.basis,'start_on',o.start_on,'end_on',o.end_on,'reference',o.reference,'internal_only',true) INTO internal_selection FROM gewerkora_erp.received_offers o JOIN gewerkora_v2.case_candidates c ON c.id=o.candidate_id WHERE o.job_id=p_job AND o.id=chosen_id;
 IF internal_selection IS NULL THEN SELECT jsonb_build_object('id',o.id,'name',c.name,'amount_cents',o.amount_cents::text,'internal_only',true) INTO internal_selection FROM gewerkora_v2.offers o JOIN gewerkora_v2.companies c ON c.id=o.company_id WHERE o.job_id=p_job AND o.id=chosen_id;END IF;
 END IF;
 RETURN jsonb_build_object('quality',quality,'duplicate_contact',exists(select 1 from gewerkora_v2.request_contacts rc join gewerkora_v2.request_contacts other on other.job_id<>rc.job_id and (nullif(lower(btrim(rc.contact_email)),'')=lower(btrim(other.contact_email)) or nullif(regexp_replace(rc.contact_phone,'[^0-9]','','g'),'')=regexp_replace(other.contact_phone,'[^0-9]','','g')) where rc.job_id=p_job),'ad_source',(select ad from gewerkora_erp.marketing_sources where job=p_job),'accepted',accepted,'internal_selection',internal_selection,'budget',budget_data,'budget_offers',budget_offer_data,'lv',jsonb_build_object('revision',lv_rev::text,'approved',coalesce(lv_current_approved,false),'positions',coalesce(jsonb_array_length(lv_payload->'positions'),0)),'schedule',schedule_data,'request_start',request_data->>'requested_start','request_end',request_data->>'latest_start_local','selected_amount_cents',offer_amount,'commission_ref',commission_ref,'activities',activity_data,'job_id',p_job,'internal_only',true,'pilot',pilot,'steps',out_rows,'phase_count',10,'phase_done',phase_done,'step_count',n,'step_done',done,'next',nxt,'preclose_ready',preclose,'closed',closed,'process_hash',basis_hash,'invoice',invoice_data,'fee_gross_cents',fee_data->>'gross_cents','open_tasks',open_tasks,'overdue_tasks',(SELECT count(*) FROM gewerkora_v2.case_tasks WHERE job_id=p_job AND done_at IS NULL AND due_on<(now() AT TIME ZONE 'Europe/Berlin')::date),'documents',(SELECT coalesce(jsonb_agg(x),'[]'::jsonb) FROM jsonb_array_elements(doc_data)x WHERE x->>'state'<>'deleted'));
END $f$;
create function pg_temp.work(p_job uuid,p_step text,p_action text,p_hash text,p_data jsonb,p_actor uuid) returns jsonb language plpgsql as $f$
DECLARE st jsonb; step jsonb; spec jsonb; item jsonb; k text; t text; v text; note_text text:=''; ev bigint; res jsonb; positions jsonb; pos jsonb; idx int; candidate uuid; dt date; amount bigint; offer_id uuid;
BEGIN
 IF p_actor IS NULL OR p_action NOT IN ('review','note','contact','offer','request_edit') OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR length(p_data::text)>26000 THEN RAISE EXCEPTION 'Invalid work data';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;IF NOT FOUND THEN RAISE EXCEPTION 'Case required';END IF;
 IF EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active') THEN RAISE EXCEPTION 'Case is archived';END IF;
 st:=pg_temp.flow(p_job);SELECT x INTO STRICT step FROM jsonb_array_elements(st->'steps')x WHERE x->>'key'=p_step;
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
  IF p_step='support' AND p_data->>'resolution'='Nicht erforderlich' AND (length(btrim(p_data->>'reason'))<10 OR exists(select 1 from gewerkora_erp.support_tickets where job_id=p_job)) THEN RAISE EXCEPTION 'Support review required';END IF;
  IF p_step IN ('monitor','decision','success') AND length(btrim(p_data->>'result'))<15 THEN RAISE EXCEPTION 'Specific evidence required';END IF;
  IF p_step='decision' AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(st->'steps')x WHERE x->>'key'='compare' AND (x->>'done')::boolean) THEN RAISE EXCEPTION 'Compare offers first';END IF;
  IF p_step='commission' AND (st->'invoice'->>'gross_cents')::bigint IS DISTINCT FROM (st->>'fee_gross_cents')::bigint THEN RAISE EXCEPTION 'Commission amount mismatch';END IF;
  note_text:='Fachprüfung dokumentiert: '||(step->>'title')||CASE WHEN length(btrim(coalesce(p_data->>'note','')))>0 THEN chr(10)||left(btrim(p_data->>'note'),1200) ELSE '' END;
  res:=pg_temp.mark(p_job,p_step,'confirm',p_hash,note_text,NULL,p_actor);
  SELECT id INTO STRICT ev FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key=p_step ORDER BY id DESC LIMIT 1;
  INSERT INTO gewerkora_erp.process_work_reviews(job_id,step_key,event_id,payload,actor_id) VALUES(p_job,p_step,ev,p_data,p_actor);
 END IF;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.process.work.'||p_action,p_job);
 RETURN jsonb_build_object('recorded',true,'external_action',false,'step',p_step);
END $f$;
create function pg_temp.mark(p_job uuid,p_step text,p_action text,p_hash text,p_note text,p_due date,p_actor uuid) returns jsonb language plpgsql as $f$
DECLARE st jsonb; step jsonb; tid uuid; note_text text:=btrim(coalesce(p_note,''));
BEGIN
 IF p_actor IS NULL OR p_action NOT IN ('confirm','reopen','waiting','task') OR length(btrim(coalesce(p_note,'')))>1500 THEN RAISE EXCEPTION 'Invalid process operation';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job FOR UPDATE;
 st:=pg_temp.flow(p_job);
 SELECT x INTO STRICT step FROM jsonb_array_elements(st->'steps')x WHERE x->>'key'=p_step;
 IF step->>'hash' IS DISTINCT FROM p_hash THEN RAISE EXCEPTION 'Process evidence changed' USING ERRCODE='40001';END IF;
 IF p_action='task' THEN
  IF (step->>'done')::boolean THEN RAISE EXCEPTION 'Step already complete';END IF;
  SELECT t.id INTO tid FROM gewerkora_erp.process_task_links l JOIN gewerkora_v2.case_tasks t ON t.id=l.task_id WHERE l.job_id=p_job AND l.step_key=p_step AND t.done_at IS NULL LIMIT 1;
  IF tid IS NULL THEN INSERT INTO gewerkora_v2.case_tasks(job_id,title,due_on,created_by) VALUES(p_job,left('Prozess: '||(step->>'title'),200),p_due,p_actor) RETURNING id INTO tid; INSERT INTO gewerkora_erp.process_task_links VALUES(p_job,p_step,tid,now()); END IF;
 ELSE
  IF p_action='confirm' AND (step->>'mode'<>'manual' OR NOT (step->>'eligible')::boolean OR (step->>'pilot_block')::boolean) THEN RAISE EXCEPTION 'Process prerequisites missing';END IF;
  IF step->>'mode'='closure' OR (p_action='reopen' AND step->>'mode'<>'manual') OR (p_action='waiting' AND (step->>'done')::boolean) THEN RAISE EXCEPTION 'Process action not allowed';END IF;
  IF p_action='confirm' AND length(note_text)<3 THEN note_text:='Persönliche Prüfung ausdrücklich bestätigt: '||(step->>'title');END IF;
  IF length(note_text)<3 THEN RAISE EXCEPTION 'Process reason required';END IF;
  INSERT INTO gewerkora_erp.process_events(job_id,step_key,action,evidence_hash,note,due_on,actor_id) VALUES(p_job,p_step,p_action,p_hash,note_text,p_due,p_actor);
 END IF;
 st:=pg_temp.flow(p_job);
 SELECT x INTO STRICT step FROM jsonb_array_elements(st->'steps')x WHERE x->>'key'=p_step;
 IF p_action='confirm' AND NOT (step->>'done')::boolean THEN RAISE EXCEPTION 'Process confirmation not reflected';END IF;
 RETURN jsonb_build_object('recorded',true,'external_action',false,'task_id',tid,'step',step,'phase_done',st->'phase_done');
END $f$;
do $t$ declare j uuid:=gen_random_uuid();c uuid:=gen_random_uuid();a uuid;d uuid;sid uuid:=gen_random_uuid();s jsonb;r jsonb;st jsonb;k text; logs jsonb:='{}';v bigint;begin
select created_by into strict a from gewerkora_v2.case_candidates where not is_pilot_case(job_id) limit 1;
r:=manual_case_create_record(j,'{"type":"inquiry","test":true,"title":"GW-R24-E2E-Fassadenanstrich","name":"Testperson Muster","email":"test@example.invalid","region":"Koblenz","sector":"construction","description":"120 m² Fassade streichen","budget_cents":600000}',a);
s:=pg_temp.flow(j); logs:=logs||jsonb_build_object('start',s->'step_done','next',s#>>'{next,key}','replay',manual_case_create_record(j,'{"type":"inquiry","test":true}',a)->'replayed');
r:=lv_save_record(j,0,'{"description":"Fassade streichen","location":"Koblenz","materials":"Fassadenfarbe","conditions":"trocken","responsibilities":"Betrieb","options":"","exclusions":"Dach","start":"","end":"","questions":"","internal_notes":"","positions":[{"trade":"Maler","title":"Fassade","description":"Anstrich","quantity":"120","unit":"m²"}]}',a);
r:=budget_record(j,0,jsonb_build_object('mode','fixed','min_cents',600000,'basis','gross','start',current_date+10,'end',current_date+14,'timing','fixed','confirmed',true,'confirmed_on',current_date,'reason','Testabstimmung am Telefon'),true,a);
foreach k in array array['customer_review','scope_review','lv_review','lv_customer','lv_approved','qualification_review','response','compare','decision','contract_review','schedule','monitor','support','success','commission'] loop
select x into st from jsonb_array_elements(pg_temp.flow(j)->'steps') x where x->>'key'=k;
if (st->>'eligible')::boolean and not(st->>'done')::boolean and not(st->>'pilot_block')::boolean then select jsonb_object_agg(f->>0,case f->>2 when 'date' then to_jsonb(current_date) when 'check' then 'true'::jsonb when 'candidate' then to_jsonb(c) when 'offer' then (select to_jsonb(id) from received_offers where job_id=j limit 1) when 'choice' then case when f->>0='resolution' then '"Nicht erforderlich"'::jsonb else f->3->0 end when 'positions' then '[{"index":0,"checked":true,"note":"Testposition"}]'::jsonb when 'percent' then '100'::jsonb else '"Fiktiver Nachweis R25 Testlauf"'::jsonb end) into r from jsonb_array_elements(process_work_fields()->k) f;
r:=pg_temp.work(j,k,'review',st->>'hash',r||'{"confirmed":true}'::jsonb,a);end if;end loop;
logs:=logs||jsonb_build_object('before_research',pg_temp.flow(j)->'phase_done');
insert into gewerkora_v2.case_candidates(id,job_id,name,status,created_by) values(c,j,'Testbetrieb R24','contacted',a);
insert into gewerkora_v2.candidate_checks(candidate_id,qualification,evidence,capacity,capacity_note,checked_by) values(c,'reviewed','Testqualifikation','available','Testzeitraum frei',a);
insert into process_contact_records(job_id,candidate_id,channel,contact_on,content,response_due,actor_id) values(j,c,'phone',current_date,'Fiktiver Erstkontakt',current_date+3,a);
insert into received_offers(id,job_id,candidate_id,reference,received_on,valid_until,amount_cents,basis,start_on,end_on,description,source_note,actor_id) values(gen_random_uuid(),j,c,'TEST-R24',current_date,current_date+30,550000,'gross',current_date+10,current_date+14,'Fassade','Rollback fixture',a);
foreach k in array array['customer_review','scope_review','lv_review','lv_customer','lv_approved','qualification_review','response','compare','decision','contract_review','schedule','monitor','support','success','commission'] loop
select x into st from jsonb_array_elements(pg_temp.flow(j)->'steps') x where x->>'key'=k;
if (st->>'eligible')::boolean and not(st->>'done')::boolean and not(st->>'pilot_block')::boolean then select jsonb_object_agg(f->>0,case f->>2 when 'date' then to_jsonb(current_date) when 'check' then 'true'::jsonb when 'candidate' then to_jsonb(c) when 'offer' then (select to_jsonb(id) from received_offers where job_id=j limit 1) when 'choice' then case when f->>0='resolution' then '"Nicht erforderlich"'::jsonb else f->3->0 end when 'positions' then '[{"index":0,"checked":true,"note":"Testposition"}]'::jsonb when 'percent' then '100'::jsonb else '"Fiktiver Nachweis R25 Testlauf"'::jsonb end) into r from jsonb_array_elements(process_work_fields()->k) f;
r:=pg_temp.work(j,k,'review',st->>'hash',r||'{"confirmed":true}'::jsonb,a);end if;end loop;
logs:=logs||jsonb_build_object('before_order',pg_temp.flow(j)->'phase_done');
perform issue_case_number(j,'order','owner_conversion');
insert into fee_plans(job_id,actor_id,payer_side,gross_cents,scope,success_condition,due_condition) values(j,a,'buyer',35000,'Vermittlung','Auftrag angenommen','Nach Nachweis');
insert into process_schedules(job_id,start_on,end_on,agreed_amount_cents,revision,actor_id) values(j,current_date+10,current_date+14,550000,1,a);
k:='order_confirmation';d:=gen_random_uuid();r:=order_doc_record(j,d,0,'generate',jsonb_build_object('kind',k),a,sid);v:=(r->>'revision')::bigint;
begin perform order_doc_record(j,d,v,'review','{}',a,sid);raise exception 'unexpected preview skip';exception when others then if sqlerrm<>'Open current preview first' then raise;end if;end;
insert into order_doc_previews(version_id,actor_id,session_id) values(v,a,sid);
r:=order_doc_record(j,d,v,'review','{}',a,sid);foreach k in array array['customer_review','scope_review','lv_review','lv_customer','lv_approved','qualification_review','response','compare','decision','contract_review','schedule','monitor','support','success','commission'] loop
select x into st from jsonb_array_elements(pg_temp.flow(j)->'steps') x where x->>'key'=k;
if (st->>'eligible')::boolean and not(st->>'done')::boolean and not(st->>'pilot_block')::boolean then select jsonb_object_agg(f->>0,case f->>2 when 'date' then to_jsonb(current_date) when 'check' then 'true'::jsonb when 'candidate' then to_jsonb(c) when 'offer' then (select to_jsonb(id) from received_offers where job_id=j limit 1) when 'choice' then case when f->>0='resolution' then '"Nicht erforderlich"'::jsonb else f->3->0 end when 'positions' then '[{"index":0,"checked":true,"note":"Testposition"}]'::jsonb when 'percent' then '100'::jsonb else '"Fiktiver Nachweis R25 Testlauf"'::jsonb end) into r from jsonb_array_elements(process_work_fields()->k) f;
r:=pg_temp.work(j,k,'review',st->>'hash',r||'{"confirmed":true}'::jsonb,a);end if;end loop;
logs:=logs||jsonb_build_object('before_proof',pg_temp.flow(j)->'step_done');begin r:=quality_record(j,'acceptance',jsonb_build_object('start',current_date-2,'end',current_date+4,'customer','Testbestätigung','protocol','Test Abnahme','photos','Akte Testbilder','defects','Keine','deviation','Kunde zog Termin vor'),0,a);
 raise exception 'future accepted';exception when others then if sqlerrm<>'Acceptance invalid' then raise;end if;end;
begin r:=quality_record(j,'acceptance',jsonb_build_object('start',current_date-2,'end',current_date,'customer','Testbestätigung','protocol','Test Abnahme','photos','Akte Testbilder','defects','Keine','deviation','Nein'),0,a);
 raise exception 'unexplained';exception when others then if sqlerrm<>'Reason required' then raise;end if;end;r:=quality_record(j,'acceptance',jsonb_build_object('start',current_date-2,'end',current_date,'customer','Testbestätigung','protocol','Test Abnahme','photos','Akte Testbilder','defects','Keine','deviation','Kunde zog Termin vor'),0,a);
r:=quality_record(j,'final','{"feedback":"Gut","margin":"250 Euro","archive":"Archiv R25","followup":"Kein Folgeauftrag"}',0,a);k:='service_evidence';d:=gen_random_uuid();r:=order_doc_record(j,d,0,'generate',jsonb_build_object('kind',k),a,sid);v:=(r->>'revision')::bigint;
begin perform order_doc_record(j,d,v,'review','{}',a,sid);raise exception 'unexpected preview skip';exception when others then if sqlerrm<>'Open current preview first' then raise;end if;end;
insert into order_doc_previews(version_id,actor_id,session_id) values(v,a,sid);
r:=order_doc_record(j,d,v,'review','{}',a,sid);foreach k in array array['customer_review','scope_review','lv_review','lv_customer','lv_approved','qualification_review','response','compare','decision','contract_review','schedule','monitor','support','success','commission'] loop
select x into st from jsonb_array_elements(pg_temp.flow(j)->'steps') x where x->>'key'=k;
if (st->>'eligible')::boolean and not(st->>'done')::boolean and not(st->>'pilot_block')::boolean then select jsonb_object_agg(f->>0,case f->>2 when 'date' then to_jsonb(current_date) when 'check' then 'true'::jsonb when 'candidate' then to_jsonb(c) when 'offer' then (select to_jsonb(id) from received_offers where job_id=j limit 1) when 'choice' then case when f->>0='resolution' then '"Nicht erforderlich"'::jsonb else f->3->0 end when 'positions' then '[{"index":0,"checked":true,"note":"Testposition"}]'::jsonb when 'percent' then '100'::jsonb else '"Fiktiver Nachweis R25 Testlauf"'::jsonb end) into r from jsonb_array_elements(process_work_fields()->k) f;
r:=pg_temp.work(j,k,'review',st->>'hash',r||'{"confirmed":true}'::jsonb,a);end if;end loop;
logs:=logs||jsonb_build_object('before_report',pg_temp.flow(j)->'phase_done');k:='completion_report';d:=gen_random_uuid();r:=order_doc_record(j,d,0,'generate',jsonb_build_object('kind',k),a,sid);v:=(r->>'revision')::bigint;
begin perform order_doc_record(j,d,v,'review','{}',a,sid);raise exception 'unexpected preview skip';exception when others then if sqlerrm<>'Open current preview first' then raise;end if;end;
insert into order_doc_previews(version_id,actor_id,session_id) values(v,a,sid);
r:=order_doc_record(j,d,v,'review','{}',a,sid);logs:=logs||jsonb_build_object('reopened',(select jsonb_agg(x->>'key') from jsonb_array_elements(pg_temp.flow(j)->'steps') x where (x->>'ord')::int<=26 and not (x->>'done')::boolean));foreach k in array array['customer_review','scope_review','lv_review','lv_customer','lv_approved','qualification_review','response','compare','decision','contract_review','schedule','monitor','support','success','commission'] loop
select x into st from jsonb_array_elements(pg_temp.flow(j)->'steps') x where x->>'key'=k;
if (st->>'eligible')::boolean and not(st->>'done')::boolean and not(st->>'pilot_block')::boolean then select jsonb_object_agg(f->>0,case f->>2 when 'date' then to_jsonb(current_date) when 'check' then 'true'::jsonb when 'candidate' then to_jsonb(c) when 'offer' then (select to_jsonb(id) from received_offers where job_id=j limit 1) when 'choice' then case when f->>0='resolution' then '"Nicht erforderlich"'::jsonb else f->3->0 end when 'positions' then '[{"index":0,"checked":true,"note":"Testposition"}]'::jsonb when 'percent' then '100'::jsonb else '"Fiktiver Nachweis R25 Testlauf"'::jsonb end) into r from jsonb_array_elements(process_work_fields()->k) f;
r:=pg_temp.work(j,k,'review',st->>'hash',r||'{"confirmed":true}'::jsonb,a);end if;end loop;
d:=(gewerkora_billing.make_test_document('erp-case-'||j::text,'invoice',35000)).id;
insert into case_invoices(job_id,plan_id,document_id,actor_id,due_on) select j,id,d,a,current_date+14 from fee_plans where job_id=j;
logs:=logs||jsonb_build_object('invoice_created',pg_temp.flow(j)->'invoice' is not null,'ready',order_close_ready(pg_temp.snap(j)));
begin perform invoice_test_action_record(j,d,'paid',0,'Test vor Freigabe',a);logs:=logs||'{"paid_early":true}';exception when others then logs:=logs||jsonb_build_object('payment_block',sqlerrm);end;
insert into pg_temp.approvals values(d,'test_invoice_review','test_review_only',now(),a);
insert into pg_temp.dispatch values(d,'sent');
insert into pg_temp.cash values(d,1,10000,now(),a,'Teilzahlung');
logs:=logs||jsonb_build_object('partial_next',pg_temp.flow(j)#>>'{next,key}');
insert into pg_temp.cash values(d,2,25000,now(),a,'Restzahlung');
foreach k in array array['customer_review','scope_review','lv_review','lv_customer','lv_approved','qualification_review','response','compare','decision','contract_review','schedule','monitor','support','success','commission'] loop
select x into st from jsonb_array_elements(pg_temp.flow(j)->'steps') x where x->>'key'=k;
if (st->>'eligible')::boolean and not(st->>'done')::boolean and not(st->>'pilot_block')::boolean then select jsonb_object_agg(f->>0,case f->>2 when 'date' then to_jsonb(current_date) when 'check' then 'true'::jsonb when 'candidate' then to_jsonb(c) when 'offer' then (select to_jsonb(id) from received_offers where job_id=j limit 1) when 'choice' then case when f->>0='resolution' then '"Nicht erforderlich"'::jsonb else f->3->0 end when 'positions' then '[{"index":0,"checked":true,"note":"Testposition"}]'::jsonb when 'percent' then '100'::jsonb else '"Fiktiver Nachweis R25 Testlauf"'::jsonb end) into r from jsonb_array_elements(process_work_fields()->k) f;
r:=pg_temp.work(j,k,'review',st->>'hash',r||'{"confirmed":true}'::jsonb,a);end if;end loop;
update gewerkora_v2.case_work set stage='done' where job_id=j;
s:=pg_temp.flow(j);logs:=logs||jsonb_build_object('preclose',s->'preclose_ready','last',s#>>'{next,key}');
if (s->>'preclose_ready')::boolean and order_close_ready(pg_temp.snap(j)) then insert into pg_temp.closure values(j,1,pg_temp.snap(j)||jsonb_build_object('process_hash',s->>'process_hash'),now(),a);end if;
s:=pg_temp.flow(j);
if (s->>'closed')::boolean is distinct from true or (s->>'step_done')::int<>35 or logs->>'reopened' is not null or logs->>'partial_next'<>'paid' then raise exception 'Unexpected process state';end if;
perform set_config('gw.result',(logs||jsonb_build_object('done',s->'step_done','phases',s->'phase_done','next2',s#>>'{next,key}','closed',s->'closed','open',(select jsonb_agg(x->>'key') from jsonb_array_elements(s->'steps')x where not (x->>'done')::boolean)))::text,true);
end $t$;
select current_setting('gw.result')::jsonb result;rollback;
