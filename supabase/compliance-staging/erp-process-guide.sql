CREATE TABLE gewerkora_erp.process_events (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),
 step_key text NOT NULL CHECK(length(step_key) BETWEEN 1 AND 60),
 action text NOT NULL CHECK(action IN ('confirm','reopen','waiting')),
 evidence_hash text NOT NULL CHECK(evidence_hash ~ '^[0-9a-f]{64}$'),
 note text NOT NULL CHECK(length(btrim(note)) BETWEEN 3 AND 1500),
 due_on date, actor_id uuid NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX process_events_job_step ON gewerkora_erp.process_events(job_id,step_key,id DESC);
ALTER TABLE gewerkora_erp.process_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.process_events FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE gewerkora_erp.process_task_links (
 job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),
 step_key text NOT NULL, task_id uuid PRIMARY KEY REFERENCES gewerkora_v2.case_tasks(id),
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX process_task_links_job_step ON gewerkora_erp.process_task_links(job_id,step_key);
ALTER TABLE gewerkora_erp.process_task_links ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.process_task_links FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION gewerkora_erp.process_state(p_job uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
DECLARE j gewerkora_v2.jobs%rowtype; nums jsonb; snap jsonb; contact_data jsonb; request_data jsonb; contact_ok boolean; candidate_data jsonb; candidate_count bigint; qualified boolean; qualified_available boolean; contacted boolean; offer_data jsonb; offer_count bigint; award_data jsonb; doc_data jsonb; proof_data jsonb; proof_doc boolean; report_doc boolean; offer_doc boolean; contract_doc boolean; drafts bigint; fee_data jsonb; invoice_data jsonb; active_invoice boolean; approved boolean; sent boolean; paid boolean; payment_revision text; support_data jsonb; open_support bigint; open_tasks bigint; step_rows jsonb; out_rows jsonb; basis_hash text; preclose boolean; closed boolean; close_review record; n int; done int; phase_done int; nxt jsonb; pilot boolean;
BEGIN
 SELECT * INTO STRICT j FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct');
 nums:=gewerkora_erp.case_number_info(p_job); snap:=gewerkora_erp.order_close_snapshot(p_job);pilot:=gewerkora_erp.is_pilot_case(p_job);
 SELECT to_jsonb(c),length(btrim(c.contact_name))>0 AND (c.contact_email IS NOT NULL OR c.contact_phone IS NOT NULL) INTO contact_data,contact_ok FROM gewerkora_v2.request_contacts c WHERE c.job_id=p_job;
 SELECT to_jsonb(r) INTO request_data FROM gewerkora_v2.test_request_details r WHERE r.job_id=p_job;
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
 WITH definitions(ord,phase_no,phase_key,phase_title,step_key,title,guide,tab,mode,eligible,basis) AS (VALUES
(1,1,'intake','Anfrageeingang','request','Anfrage erfasst','Vorgang muss tatsächlich in der Datenbank vorhanden sein.','overview','auto',coalesce((true),false),coalesce((to_jsonb(j.created_at)),'null'::jsonb)),
(2,1,'intake','Anfrageeingang','inquiry_number','Anfragenummer vergeben','Die Nummer wird automatisch aus der Vorgangsnummerierung übernommen.','overview','auto',coalesce((nums->>'inquiry_number' is not null),false),coalesce((nums->'inquiry_number'),'null'::jsonb)),
(3,1,'intake','Anfrageeingang','contact','Kontaktdaten aufgenommen','Name und erreichbaren Kontakt erfassen; bloße Existenz ist noch keine Identitätsprüfung.','customer','auto',coalesce((contact_ok),false),coalesce((contact_data),'null'::jsonb)),
(4,2,'qualification','Anfrageprüfung','customer_review','Kundendaten geprüft','Identität und Erreichbarkeit plausibilisieren, Rückfragen klären und Ergebnis dokumentieren.','customer','manual',coalesce((contact_ok),false),coalesce((contact_data),'null'::jsonb)),
(5,2,'qualification','Anfrageprüfung','scope_review','Leistungsumfang geklärt','Gewerk, Leistungsbeschreibung und Ort mit dem Auftraggeber klären.','overview','manual',coalesce((true),false),coalesce((jsonb_build_array(j.title,j.sector,j.region,j.public_description)),'null'::jsonb)),
(6,2,'qualification','Anfrageprüfung','budget_review','Budget und Termine geklärt','Budget, Starttermin und Frist bestätigen oder begründet als noch offen vereinbaren.','customer','manual',coalesce((true),false),coalesce((jsonb_build_array(j.budget_cents,j.deadline,request_data)),'null'::jsonb)),
(7,3,'research','Fachbetriebsrecherche','candidates','Geeignete Fachbetriebe erfasst','Mindestens einen passenden Fachbetrieb im Vorgang recherchieren und zuordnen.','partners','auto',coalesce((candidate_count>0),false),coalesce((candidate_data),'null'::jsonb)),
(8,3,'research','Fachbetriebsrecherche','qualification_review','Qualifikationen geprüft','Mindestens einen geeigneten Betrieb mit geprüftem Nachweis erfassen; die fachliche Eignung zusätzlich prüfen.','partners','manual',coalesce((qualified),false),coalesce((candidate_data),'null'::jsonb)),
(9,3,'research','Fachbetriebsrecherche','capacity','Verfügbarkeit bestätigt','Beim geeigneten, geprüften Betrieb die bestätigte Kapazität dokumentieren.','partners','auto',coalesce((qualified_available),false),coalesce((candidate_data),'null'::jsonb)),
(10,4,'contact','Kontaktaufnahme','contacted','Kontaktaufnahme dokumentiert','Fachbetrieb kontaktieren und Status auf kontaktiert, interessiert, abgelehnt oder Vorauswahl setzen.','partners','auto',coalesce((contacted),false),coalesce((candidate_data),'null'::jsonb)),
(11,4,'contact','Kontaktaufnahme','response','Rückmeldungen dokumentiert','Tatsächliche Rückmeldungen mit Datum und Inhalt festhalten.','communication','manual',coalesce((contacted),false),coalesce((candidate_data),'null'::jsonb)),
(12,4,'contact','Kontaktaufnahme','offers','Angebot hinterlegt','Mindestens ein Angebot erfassen oder geprüften Angebotsentwurf als Nachweis hinterlegen.','partners','auto',coalesce((offer_count>0 or offer_doc),false),coalesce((jsonb_build_array(offer_data,doc_data)),'null'::jsonb)),
(13,5,'selection','Angebotsvergleich & Auswahl','compare','Angebote verglichen','Preis, Leistungsumfang, Qualifikation und Kapazität vergleichen; bei Einzelangebot Auswahl begründen.','partners','manual',coalesce((offer_count>0 or offer_doc),false),coalesce((jsonb_build_array(offer_data,candidate_data,doc_data)),'null'::jsonb)),
(14,5,'selection','Angebotsvergleich & Auswahl','decision','Kundenentscheidung dokumentiert','Auswahlentscheidung des Kunden mit Nachweis festhalten. Keine automatische Auftragsvergabe.','partners','manual',coalesce((offer_count>0 or offer_doc),false),coalesce((jsonb_build_array(offer_data,candidate_data,award_data)),'null'::jsonb)),
(15,6,'contract','Auftrag & Verträge','order_number','Auftragsnummer vergeben','Anfrage intern in einen Auftrag übernehmen oder manuell anlegen.','overview','auto',coalesce((nums->>'order_number' is not null),false),coalesce((nums->'order_number'),'null'::jsonb)),
(16,6,'contract','Auftrag & Verträge','contract_review','Vertragsgrundlagen geprüft','Vermittlungsbedingungen, Rollen und erforderliche Unterlagen prüfen und intern dokumentieren; keine rechtliche Freigabe.','contracts','manual',coalesce((nums->>'order_number' is not null and contract_doc),false),coalesce((jsonb_build_array(award_data,doc_data)),'null'::jsonb)),
(17,6,'contract','Auftrag & Verträge','fee','Vergütung geplant','Gebührenschuldner, Bruttobetrag und Bedingungen im Vergütungsentwurf hinterlegen.','contracts','auto',coalesce((fee_data is not null),false),coalesce((fee_data),'null'::jsonb)),
(18,7,'delivery','Auftragsbegleitung','schedule','Termine abgestimmt','Termine und Zuständigkeit mit den Beteiligten abstimmen und dokumentieren.','tasks','manual',coalesce((nums->>'order_number' is not null),false),coalesce((jsonb_build_array(j.deadline,request_data)),'null'::jsonb)),
(19,7,'delivery','Auftragsbegleitung','monitor','Leistungsfortschritt dokumentiert','Rückmeldungen, Abweichungen und nächste Schritte nachvollziehbar dokumentieren.','communication','manual',coalesce((nums->>'order_number' is not null),false),coalesce((nums->'order_number'),'null'::jsonb)),
(20,7,'delivery','Auftragsbegleitung','support','Offene Supportfälle geklärt','Offene Beschwerden und Supportfälle prüfen; auch bei keinem Fall ausdrücklich bestätigen.','support','manual',coalesce((open_support=0),false),coalesce((support_data),'null'::jsonb)),
(21,8,'completion','Leistungsabschluss','success','Vermittlungserfolg bestätigt','Vereinbarte Erfolgsbedingungen anhand von Rückmeldung und Nachweis prüfen.','communication','manual',coalesce((fee_data is not null),false),coalesce((jsonb_build_array(fee_data,award_data,proof_data)),'null'::jsonb)),
(22,8,'completion','Leistungsabschluss','proof','Abschlussnachweise vorhanden','Aktuellen Vermittlungs-, Leistungsnachweis oder Abschlussbericht erstellen und intern prüfen.','documents','auto',coalesce((proof_doc),false),coalesce((proof_data),'null'::jsonb)),
(23,9,'finance','Rechnung & Zahlung','invoice','Rechnung generiert','Nur aktive, verknüpfte Testrechnung; Storno oder Widerruf öffnet den Schritt erneut.','finance','auto',coalesce((active_invoice),false),coalesce((invoice_data),'null'::jsonb)),
(24,9,'finance','Rechnung & Zahlung','approval','Rechnung freigegeben','Original-PDF prüfen und in der Auftragsakte freigeben.','finance','auto',coalesce((active_invoice and approved),false),coalesce((invoice_data),'null'::jsonb)),
(25,9,'finance','Rechnung & Zahlung','sent','Testversand dokumentiert','Erfolgreichen Testversand oder ausdrücklich dokumentierten manuellen Testversand prüfen. Kein echter Kundenversand.','finance','auto',coalesce((active_invoice and approved and sent),false),coalesce((invoice_data),'null'::jsonb)),
(26,9,'finance','Rechnung & Zahlung','paid','Zahlung vollständig erfasst','Zahlung im Testledger vollständig erfassen. Teilzahlung reicht nicht.','finance','auto',coalesce((active_invoice and approved and paid),false),coalesce((invoice_data),'null'::jsonb)),
(27,9,'finance','Rechnung & Zahlung','commission','Provision kontrolliert','Freigegebenen und vollständig bezahlten Testbetrag mit der Provisionsübersicht abgleichen und bestätigen.','finance','manual',coalesce((active_invoice and approved and paid),false),coalesce((jsonb_build_array(invoice_data,payment_revision)),'null'::jsonb)),
(28,10,'close','Endgültiger Abschluss','tasks','Keine offenen Pflichtaufgaben','Alle offenen Vorgangsaufgaben erledigen. Aufgaben dürfen nicht einfach als Nachweis der Prozessphase gelten.','tasks','auto',coalesce((open_tasks=0),false),coalesce((to_jsonb(open_tasks)),'null'::jsonb)),
(29,10,'close','Endgültiger Abschluss','report','Abschlussdokumentation erstellt','Aktuellen Abschlussbericht intern prüfen; ungeprüfte Dokumententwürfe bereinigen.','documents','auto',coalesce((report_doc and drafts=0),false),coalesce((doc_data),'null'::jsonb)),
(30,10,'close','Endgültiger Abschluss','internal_stage','Interne Bearbeitung beendet','Erst nach Prüfung aller operativen Aufgaben die interne Phase auf Erledigt setzen.','overview','auto',coalesce((snap->>'stage'='done'),false),coalesce((snap->'stage'),'null'::jsonb)),
(31,10,'close','Endgültiger Abschluss','closed','Abschlussprüfung bestätigt','Alle Pflichtschritte und Abschlussbedingungen prüfen und die interne Abschlussprüfung bestätigen.','overview','closure',coalesce((false),false),coalesce((null::jsonb),'null'::jsonb))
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
 RETURN jsonb_build_object('job_id',p_job,'internal_only',true,'pilot',pilot,'steps',out_rows,'phase_count',10,'phase_done',phase_done,'step_count',n,'step_done',done,'next',nxt,'preclose_ready',preclose,'closed',closed,'process_hash',basis_hash,'invoice',invoice_data,'fee_gross_cents',fee_data->>'gross_cents','open_tasks',open_tasks,'overdue_tasks',(SELECT count(*) FROM gewerkora_v2.case_tasks WHERE job_id=p_job AND done_at IS NULL AND due_on<(now() AT TIME ZONE 'Europe/Berlin')::date),'documents',(SELECT coalesce(jsonb_agg(x),'[]'::jsonb) FROM jsonb_array_elements(doc_data)x WHERE x->>'state'<>'deleted'));
END $fn$;
CREATE FUNCTION gewerkora_erp.process_read(p_ids uuid[]) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); jid uuid; result jsonb:='{}';
BEGIN
 IF auth.uid() IS NULL OR cardinality(p_ids) NOT BETWEEN 1 AND 40 THEN RAISE EXCEPTION 'Invalid process request';END IF;
 FOREACH jid IN ARRAY p_ids LOOP result:=result||jsonb_build_object(jid::text,gewerkora_erp.process_state(jid)); END LOOP;
 RETURN result;
END $fn$;
CREATE FUNCTION gewerkora_erp.process_write(p_job uuid,p_step text,p_action text,p_hash text,p_note text,p_due date DEFAULT NULL) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); st jsonb; step jsonb; tid uuid;
BEGIN
 IF auth.uid() IS NULL OR p_action NOT IN ('confirm','reopen','waiting','task') OR length(btrim(coalesce(p_note,'')))>1500 THEN RAISE EXCEPTION 'Invalid process operation';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job FOR UPDATE;
 st:=gewerkora_erp.process_state(p_job);
 SELECT x INTO STRICT step FROM jsonb_array_elements(st->'steps')x WHERE x->>'key'=p_step;
 IF step->>'hash' IS DISTINCT FROM p_hash THEN RAISE EXCEPTION 'Process evidence changed' USING ERRCODE='40001';END IF;
 IF p_action='task' THEN
  IF (step->>'done')::boolean THEN RAISE EXCEPTION 'Step already complete';END IF;
  SELECT t.id INTO tid FROM gewerkora_erp.process_task_links l JOIN gewerkora_v2.case_tasks t ON t.id=l.task_id WHERE l.job_id=p_job AND l.step_key=p_step AND t.done_at IS NULL LIMIT 1;
  IF tid IS NULL THEN INSERT INTO gewerkora_v2.case_tasks(job_id,title,due_on,created_by) VALUES(p_job,left('Prozess: '||(step->>'title'),200),p_due,auth.uid()) RETURNING id INTO tid; INSERT INTO gewerkora_erp.process_task_links VALUES(p_job,p_step,tid,now()); END IF;
 ELSE
  IF length(btrim(coalesce(p_note,'')))<3 OR step->>'mode'='closure' OR (p_action='confirm' AND (step->>'mode'<>'manual' OR NOT (step->>'eligible')::boolean OR (step->>'pilot_block')::boolean)) OR (p_action='reopen' AND step->>'mode'<>'manual') OR (p_action='waiting' AND (step->>'done')::boolean) THEN RAISE EXCEPTION 'Step not eligible';END IF;
  INSERT INTO gewerkora_erp.process_events(job_id,step_key,action,evidence_hash,note,due_on,actor_id) VALUES(p_job,p_step,p_action,p_hash,btrim(p_note),p_due,auth.uid());
 END IF;
 RETURN jsonb_build_object('recorded',true,'external_action',false,'task_id',tid);
END $fn$;
CREATE FUNCTION public.gw_erp_process_read(p_ids uuid[]) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.process_read(p_ids) $fn$;
CREATE FUNCTION public.gw_erp_process_write(p_job uuid,p_step text,p_action text,p_hash text,p_note text,p_due date DEFAULT NULL) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.process_write(p_job,p_step,p_action,p_hash,p_note,p_due) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.process_state(uuid),gewerkora_erp.process_read(uuid[]),gewerkora_erp.process_write(uuid,text,text,text,text,date),public.gw_erp_process_read(uuid[]),public.gw_erp_process_write(uuid,text,text,text,text,date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.process_read(uuid[]),gewerkora_erp.process_write(uuid,text,text,text,text,date),public.gw_erp_process_read(uuid[]),public.gw_erp_process_write(uuid,text,text,text,text,date) TO authenticated;
