-- Versioned scope specification. No external send, contract or AI provider call.
CREATE TABLE gewerkora_erp.lv_versions (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),
 payload jsonb NOT NULL CHECK(jsonb_typeof(payload)='object'),
 actor_id uuid NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX lv_versions_job_revision ON gewerkora_erp.lv_versions(job_id,id DESC);
ALTER TABLE gewerkora_erp.lv_versions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.lv_versions FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION gewerkora_erp.lv_save_record(p_job uuid,p_expected bigint,p_data jsonb,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE old gewerkora_erp.lv_versions%rowtype; r bigint; x jsonb; k text; v text; allowed text[]:=ARRAY['description','location','materials','conditions','responsibilities','options','exclusions','start','end','questions','internal_notes','positions'];
BEGIN
 IF p_actor IS NULL OR p_expected IS NULL OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR length(p_data::text)>12000 OR EXISTS(SELECT 1 FROM jsonb_object_keys(p_data) a WHERE NOT(a=ANY(allowed))) OR jsonb_typeof(p_data->'positions') IS DISTINCT FROM 'array' OR jsonb_array_length(p_data->'positions')>50 THEN RAISE EXCEPTION 'Invalid scope specification';END IF;
 FOREACH k IN ARRAY allowed LOOP
  IF k='positions' THEN CONTINUE;END IF;
  IF jsonb_typeof(p_data->k) IS DISTINCT FROM 'string' OR length(p_data->>k)>(CASE WHEN k='description' THEN 3000 ELSE 1200 END) THEN RAISE EXCEPTION 'Invalid scope field';END IF;
 END LOOP;
 IF length(btrim(p_data->>'description'))=0 THEN RAISE EXCEPTION 'Scope description required';END IF;
 IF (p_data->>'start')<>'' THEN PERFORM (p_data->>'start')::date;END IF;
 IF (p_data->>'end')<>'' THEN PERFORM (p_data->>'end')::date;END IF;
 IF (p_data->>'start')<>'' AND (p_data->>'end')<>'' AND (p_data->>'end')::date<(p_data->>'start')::date THEN RAISE EXCEPTION 'Scope dates invalid';END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(p_data->'positions') LOOP
  IF jsonb_typeof(x) IS DISTINCT FROM 'object' OR EXISTS(SELECT 1 FROM jsonb_object_keys(x) a WHERE a NOT IN ('trade','title','description','quantity','unit')) THEN RAISE EXCEPTION 'Invalid scope position';END IF;
  FOREACH k IN ARRAY ARRAY['trade','title','description','quantity','unit'] LOOP
   IF jsonb_typeof(x->k) IS DISTINCT FROM 'string' OR length(x->>k)>(CASE WHEN k='description' THEN 700 WHEN k='title' THEN 200 ELSE 80 END) THEN RAISE EXCEPTION 'Invalid scope position field';END IF;
  END LOOP;
  IF length(btrim(x->>'title'))=0 OR ((x->>'quantity')<>'' AND (x->>'quantity' !~ '^[0-9]{1,9}([.][0-9]{1,3})?$' OR (x->>'quantity')::numeric<=0 OR length(btrim(x->>'unit'))=0)) THEN RAISE EXCEPTION 'Invalid scope quantity or title';END IF;
 END LOOP;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Case required';END IF;
 SELECT * INTO old FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 IF coalesce(old.id,0) IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Scope version changed' USING ERRCODE='40001';END IF;
 IF old.payload=p_data THEN RETURN jsonb_build_object('recorded',true,'revision',old.id::text,'unchanged',true,'external_action',false);END IF;
 INSERT INTO gewerkora_erp.lv_versions(job_id,payload,actor_id) VALUES(p_job,p_data,p_actor) RETURNING id INTO r;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.lv.version',p_job);
 RETURN jsonb_build_object('recorded',true,'revision',r::text,'external_action',false);
END $fn$;
CREATE FUNCTION gewerkora_erp.lv_save(p_job uuid,p_expected bigint,p_data jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF; RETURN gewerkora_erp.lv_save_record(p_job,p_expected,p_data,auth.uid());END $fn$;
CREATE FUNCTION gewerkora_erp.lv_read(p_job uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); j gewerkora_v2.jobs%rowtype; v gewerkora_erp.lv_versions%rowtype; p jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;
 SELECT * INTO STRICT j FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct');
 SELECT * INTO v FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 p:=gewerkora_erp.process_state(p_job);
 RETURN jsonb_build_object('job_id',p_job,'internal_only',true,'revision',coalesce(v.id,0)::text,'payload',v.payload,'created_at',v.created_at,'approved',p->'lv'->'approved','steps',(SELECT jsonb_agg(x ORDER BY (x->>'ord')::int) FROM jsonb_array_elements(p->'steps')x WHERE x->>'key' like 'lv_%'),'source_description',j.public_description,'region',j.region,'history',(SELECT coalesce(jsonb_agg(to_jsonb(h) ORDER BY h.id DESC),'[]'::jsonb) FROM (SELECT id::text revision,id,payload,created_at FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 20)h));
END $fn$;
CREATE FUNCTION gewerkora_erp.lv_doc_template(p_job uuid,p_kind text) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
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
 IF length(body)>16000 THEN RAISE EXCEPTION 'Scope document too long; shorten specification';END IF;
 RETURN jsonb_build_object('title',title||' · LV '||v.id,'body',body);
END $fn$;
CREATE FUNCTION public.gw_erp_lv_save(p_job uuid,p_expected bigint,p_data jsonb) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.lv_save(p_job,p_expected,p_data) $fn$;
CREATE FUNCTION public.gw_erp_lv_read(p_job uuid) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.lv_read(p_job) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.lv_save_record(uuid,bigint,jsonb,uuid),gewerkora_erp.lv_doc_template(uuid,text),gewerkora_erp.lv_save(uuid,bigint,jsonb),gewerkora_erp.lv_read(uuid),public.gw_erp_lv_save(uuid,bigint,jsonb),public.gw_erp_lv_read(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.lv_save(uuid,bigint,jsonb),gewerkora_erp.lv_read(uuid),public.gw_erp_lv_save(uuid,bigint,jsonb),public.gw_erp_lv_read(uuid) TO authenticated;
ALTER TABLE gewerkora_erp.order_doc_versions DROP CONSTRAINT order_doc_versions_kind_check;
ALTER TABLE gewerkora_erp.order_doc_versions ADD CONSTRAINT order_doc_versions_kind_check CHECK(kind IN ('order_confirmation','mediation_agreement','withdrawal_notice','withdrawal_form','privacy_notice','mediation_evidence','order_sheet','completion_report','offer','terms','commission_agreement','service_evidence','early_start','payment_reminder','dunning','payment_confirmation','company_comparison','scope_description','scope_schedule','scope_request','scope_changes'));
CREATE OR REPLACE FUNCTION gewerkora_erp.process_state(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE j gewerkora_v2.jobs%rowtype; nums jsonb; snap jsonb; contact_data jsonb; request_data jsonb; contact_ok boolean; candidate_data jsonb; candidate_count bigint; qualified boolean; qualified_available boolean; contacted boolean; offer_data jsonb; offer_count bigint; award_data jsonb; doc_data jsonb; proof_data jsonb; proof_doc boolean; report_doc boolean; offer_doc boolean; contract_doc boolean; drafts bigint; fee_data jsonb; invoice_data jsonb; active_invoice boolean; approved boolean; sent boolean; paid boolean; payment_revision text; support_data jsonb; open_support bigint; open_tasks bigint; step_rows jsonb; out_rows jsonb; basis_hash text; preclose boolean; closed boolean; close_review record; n int; done int; phase_done int; nxt jsonb; pilot boolean; schedule_data jsonb; activity_data jsonb; offer_amount text; offer_label text; commission_ref text; lv_rev bigint; lv_payload jsonb; lv_basis jsonb; lv_hash text; lv_review bigint; lv_customer bigint; lv_ok boolean; lv_current_approved boolean;
BEGIN
 SELECT * INTO STRICT j FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct');
 nums:=gewerkora_erp.case_number_info(p_job); snap:=gewerkora_erp.order_close_snapshot(p_job);pilot:=gewerkora_erp.is_pilot_case(p_job);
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
(5,2,'qualification','Anfrageprüfung','scope_review','Leistungsumfang geklärt','Gewerk, Leistungsbeschreibung und Ort mit dem Auftraggeber klären.','overview','manual',coalesce((true),false),coalesce((jsonb_build_array(j.title,j.sector,j.region,j.public_description)),'null'::jsonb)),
(6,2,'qualification','Anfrageprüfung','budget_review','Budget und Termine geklärt','Budget, Starttermin und Frist bestätigen oder begründet als noch offen vereinbaren.','customer','manual',coalesce((true),false),coalesce((jsonb_build_array(j.budget_cents,j.deadline,request_data,schedule_data)),'null'::jsonb)),
(7,2,'qualification','Anfrageprüfung','lv_created','Leistungsverzeichnis erstellt','Kundenanforderungen und mindestens eine konkrete Leistungsposition im Leistungsverzeichnis erfassen.','scope','auto',lv_ok,lv_basis),
(8,2,'qualification','Anfrageprüfung','lv_review','Leistungspositionen auf Vollständigkeit geprüft','Mengen, Materialien, Ausschlüsse und offene Fragen kontrollieren. Unbekannte Angaben ausdrücklich kennzeichnen.','scope','manual',lv_ok,lv_basis),
(9,2,'qualification','Anfrageprüfung','lv_customer','Kundenanforderungen bestätigt','Tatsächliche Abstimmung mit dem Kunden dokumentieren; keine automatische Zustimmung.','scope','manual',lv_ok,lv_basis),
(10,2,'qualification','Anfrageprüfung','lv_approved','Leistungsverzeichnis intern freigegeben','Nach Vollständigkeitsprüfung und Kundenabstimmung aktuelle Version intern freigeben. Kein externer Versand.','scope','manual',lv_ok AND lv_review IS NOT NULL AND lv_customer IS NOT NULL,jsonb_build_array(lv_basis,lv_review,lv_customer)),
(11,3,'research','Fachbetriebsrecherche','candidates','Geeignete Fachbetriebe erfasst','Mindestens einen passenden Fachbetrieb im Vorgang recherchieren und zuordnen.','partners','auto',coalesce((candidate_count>0),false),coalesce((candidate_data),'null'::jsonb)),
(12,3,'research','Fachbetriebsrecherche','qualification_review','Qualifikationen geprüft','Mindestens einen geeigneten Betrieb mit geprüftem Nachweis erfassen; die fachliche Eignung zusätzlich prüfen.','partners','manual',coalesce((qualified),false),coalesce((candidate_data),'null'::jsonb)),
(13,3,'research','Fachbetriebsrecherche','capacity','Verfügbarkeit bestätigt','Beim geeigneten, geprüften Betrieb die bestätigte Kapazität dokumentieren.','partners','auto',coalesce((qualified_available),false),coalesce((candidate_data),'null'::jsonb)),
(14,4,'contact','Kontaktaufnahme','contacted','Kontaktaufnahme dokumentiert','Fachbetrieb kontaktieren und Status auf kontaktiert, interessiert, abgelehnt oder Vorauswahl setzen.','partners','auto',coalesce((contacted),false),coalesce((candidate_data),'null'::jsonb)),
(15,4,'contact','Kontaktaufnahme','response','Rückmeldungen dokumentiert','Tatsächliche Rückmeldungen mit Datum und Inhalt festhalten.','communication','manual',coalesce((contacted),false),coalesce((candidate_data),'null'::jsonb)),
(16,4,'contact','Kontaktaufnahme','offers','Angebot hinterlegt','Mindestens ein Angebot erfassen oder geprüften Angebotsentwurf als Nachweis hinterlegen.','partners','auto',coalesce((offer_count>0 or offer_doc),false),coalesce((jsonb_build_array(offer_data,doc_data)),'null'::jsonb)),
(17,5,'selection','Angebotsvergleich & Auswahl','compare','Angebote verglichen','Preis, Leistungsumfang, Qualifikation und Kapazität vergleichen; bei Einzelangebot Auswahl begründen.','partners','manual',coalesce((offer_count>0 or offer_doc),false),coalesce((jsonb_build_array(offer_data,candidate_data,doc_data,lv_basis)),'null'::jsonb)),
(18,5,'selection','Angebotsvergleich & Auswahl','decision','Kundenentscheidung dokumentiert','Auswahlentscheidung des Kunden mit Nachweis festhalten. Keine automatische Auftragsvergabe.','partners','manual',coalesce((offer_count>0 or offer_doc),false),coalesce((jsonb_build_array(offer_data,candidate_data,award_data,lv_basis)),'null'::jsonb)),
(19,6,'contract','Auftrag & Verträge','order_number','Auftragsnummer vergeben','Anfrage intern in einen Auftrag übernehmen oder manuell anlegen.','overview','auto',coalesce((nums->>'order_number' is not null),false),coalesce((nums->'order_number'),'null'::jsonb)),
(20,6,'contract','Auftrag & Verträge','contract_review','Vertragsgrundlagen geprüft','Vermittlungsbedingungen, Rollen und erforderliche Unterlagen prüfen und intern dokumentieren; keine rechtliche Freigabe.','contracts','manual',coalesce((nums->>'order_number' is not null and contract_doc),false),coalesce((jsonb_build_array(award_data,doc_data)),'null'::jsonb)),
(21,6,'contract','Auftrag & Verträge','fee','Vergütung geplant','Gebührenschuldner, Bruttobetrag und Bedingungen im Vergütungsentwurf hinterlegen.','contracts','auto',coalesce((fee_data is not null),false),coalesce((fee_data),'null'::jsonb)),
(22,7,'delivery','Auftragsbegleitung','schedule','Termine abgestimmt','Termine und Zuständigkeit mit den Beteiligten abstimmen und dokumentieren.','tasks','manual',coalesce((nums->>'order_number' is not null),false),coalesce((jsonb_build_array(j.deadline,request_data,schedule_data)),'null'::jsonb)),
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
 RETURN jsonb_build_object('lv',jsonb_build_object('revision',lv_rev::text,'approved',coalesce(lv_current_approved,false),'positions',coalesce(jsonb_array_length(lv_payload->'positions'),0)),'schedule',schedule_data,'request_start',request_data->>'requested_start','request_end',request_data->>'latest_start_local','selected_amount_cents',offer_amount,'commission_ref',commission_ref,'activities',activity_data,'job_id',p_job,'internal_only',true,'pilot',pilot,'steps',out_rows,'phase_count',10,'phase_done',phase_done,'step_count',n,'step_done',done,'next',nxt,'preclose_ready',preclose,'closed',closed,'process_hash',basis_hash,'invoice',invoice_data,'fee_gross_cents',fee_data->>'gross_cents','open_tasks',open_tasks,'overdue_tasks',(SELECT count(*) FROM gewerkora_v2.case_tasks WHERE job_id=p_job AND done_at IS NULL AND due_on<(now() AT TIME ZONE 'Europe/Berlin')::date),'documents',(SELECT coalesce(jsonb_agg(x),'[]'::jsonb) FROM jsonb_array_elements(doc_data)x WHERE x->>'state'<>'deleted'));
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
 return jsonb_build_object('title',label,'body',prefix||content);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_record(p_job uuid, p_doc uuid, p_expected bigint, p_action text, p_data jsonb, p_actor uuid, p_session uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare old gewerkora_erp.order_doc_versions%rowtype; v jsonb; k text; ident uuid; rev bigint; title_value text; body_value text; state_value text:='draft';
begin
 if p_actor is null or p_session is null or p_doc is null or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>40000 then raise exception 'Invalid document';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case required';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-order-doc:'||p_doc,0));
 select * into old from gewerkora_erp.order_doc_versions where document_id=p_doc order by id desc limit 1;
 if old.id is not null and old.job_id<>p_job then raise exception 'Document unavailable';end if;
 if gewerkora_erp.case_number_info(p_job)->>'order_number' is null AND (case when p_action='generate' then p_data->>'kind' else old.kind end IS NULL OR case when p_action='generate' then p_data->>'kind' else old.kind end NOT IN ('scope_description','scope_schedule','scope_request','scope_changes')) then raise exception 'Order required';end if;
 if coalesce(old.id,0) is distinct from p_expected then raise exception 'Document changed' using errcode='40001';end if;
 if old.state='deleted' then raise exception 'Document removed';end if;
 if p_action='generate' then
  if old.id is not null or (select count(*) from (select distinct on(document_id) state from gewerkora_erp.order_doc_versions where job_id=p_job order by document_id,id desc) latest where state<>'deleted')>=100 then raise exception 'Document exists or limit';end if;
  k:=p_data->>'kind';v:=gewerkora_erp.order_doc_template(p_job,k);title_value:=v->>'title';body_value:=v->>'body';
 elsif p_action='delete' then
  if old.id is null then raise exception 'Unknown document';end if;
  k:=old.kind;title_value:='Entfernt';body_value:='Interner Löschvermerk';state_value:='deleted';
 elsif p_action='edit' then
  if old.id is null then raise exception 'Unknown document';end if;
  k:=old.kind;title_value:=btrim(p_data->>'title');body_value:=p_data->>'body';
 elsif p_action='review' then
  if old.id is null or old.state<>'draft' or not exists(select 1 from gewerkora_erp.order_doc_previews where version_id=old.id and actor_id=p_actor and session_id=p_session) then raise exception 'Open current preview first';end if;
  k:=old.kind;title_value:=old.title;body_value:=old.body;state_value:='reviewed';
 else raise exception 'Invalid action';end if;
 insert into gewerkora_erp.order_doc_versions(document_id,job_id,kind,title,body,state,actor_id) values(p_doc,p_job,k,title_value,body_value,state_value,p_actor) returning id into rev;
 return jsonb_build_object('recorded',true,'document_id',p_doc,'revision',rev::text,'state',state_value,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_batch(p_job uuid, p_kinds text[], p_confirm boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); k text; result jsonb:='[]'::jsonb;
begin
 if p_confirm is distinct from true or p_kinds is null or cardinality(p_kinds) not between 1 and 21 or exists(select 1 from unnest(p_kinds) x where x is null) or cardinality(p_kinds)<>(select count(distinct x) from unnest(p_kinds) x) then raise exception 'Invalid document selection';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job for update;
 if not found then raise exception 'Case required';end if;
 if gewerkora_erp.case_number_info(p_job)->>'order_number' is null AND exists(select 1 from unnest(p_kinds) x where x not in ('scope_description','scope_schedule','scope_request','scope_changes')) then raise exception 'Order required';end if;
 foreach k in array p_kinds loop
  result:=result||jsonb_build_array(gewerkora_erp.order_doc_record(p_job,gen_random_uuid(),0,'generate',jsonb_build_object('kind',k),auth.uid(),sid));
 end loop;
 return jsonb_build_object('recorded',true,'draft_only',true,'external_action',false,'documents',result);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_read(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Case required';end if;
 return jsonb_build_object('draft_only',true,'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select distinct on(document_id) id::text revision, id,document_id,kind,title,state,created_at from gewerkora_erp.order_doc_versions where job_id=p_job order by document_id,id desc)x where x.state<>'deleted'),'history_count',(select count(*) from gewerkora_erp.order_doc_versions where job_id=p_job));
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_packet(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); n jsonb;
begin
 n:=gewerkora_erp.case_number_info(p_job);
 if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Case required';end if;
 return jsonb_build_object('draft_only',true,'rows',(select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object('numbers',n) order by x.id),'[]'::jsonb) from (select distinct on(document_id) id,id::text revision,document_id,job_id,kind,title,body,state from gewerkora_erp.order_doc_versions where job_id=p_job order by document_id,id desc)x where x.state<>'deleted'));
end $function$;
