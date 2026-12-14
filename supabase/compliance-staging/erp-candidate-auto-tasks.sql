-- Per-candidate internal reminders, derived only from confirmed recorded communication.
-- No network, external mail, or edits to existing communications.
CREATE OR REPLACE FUNCTION gewerkora_erp.candidate_case_auto_task()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE k text; label text; due date; tid uuid; firm text; today date:=(now() AT TIME ZONE 'Europe/Berlin')::date;
BEGIN
 IF NEW.kind NOT IN ('outgoing','incoming','phone') OR NEW.payload->>'manual' IS DISTINCT FROM 'true' THEN RETURN NEW; END IF;
 SELECT name INTO STRICT firm FROM gewerkora_v2.case_candidates WHERE id=NEW.candidate_id AND job_id=NEW.job_id;
 IF NEW.kind='incoming' OR (NEW.kind='phone' AND coalesce(NEW.payload->>'response_type','')<>'') THEN
   -- The documented response completes only the automatically generated waiting task.
   UPDATE gewerkora_v2.case_tasks t SET done_at=now()
    WHERE t.job_id=NEW.job_id AND t.done_at IS NULL AND EXISTS(
      SELECT 1 FROM gewerkora_erp.candidate_case_events e
      WHERE e.job_id=NEW.job_id AND e.candidate_id=NEW.candidate_id
        AND e.payload->>'auto_task'='await_reply' AND e.payload->>'task_id'=t.id::text);
   CASE NEW.payload->>'status'
    WHEN 'questions' THEN k:='clarify';label:='Rückfrage klären';
    WHEN 'announced' THEN k:='await_offer';label:='Angekündigtes Angebot nachverfolgen';
    WHEN 'declined' THEN RETURN NEW;
    ELSE k:='review_reply';label:='Rückmeldung auswerten';
   END CASE;
   due:=coalesce(nullif(NEW.payload->>'due','')::date,today);
 ELSE
   due:=nullif(NEW.payload->>'due','')::date;
   IF due IS NULL THEN RETURN NEW; END IF;
   k:='await_reply';label:='Rückmeldefrist prüfen';
 END IF;
 SELECT t.id INTO tid FROM gewerkora_v2.case_tasks t
  WHERE t.job_id=NEW.job_id AND t.done_at IS NULL AND EXISTS(
    SELECT 1 FROM gewerkora_erp.candidate_case_events e
    WHERE e.job_id=NEW.job_id AND e.candidate_id=NEW.candidate_id
      AND e.payload->>'auto_task'=k AND e.payload->>'task_id'=t.id::text)
  ORDER BY t.created_at DESC LIMIT 1;
 IF tid IS NULL THEN
  INSERT INTO gewerkora_v2.case_tasks(job_id,title,due_on,created_by)
   VALUES(NEW.job_id,left(firm||' · '||label,200),due,NEW.actor_id) RETURNING id INTO tid;
 ELSE
  UPDATE gewerkora_v2.case_tasks SET due_on=due WHERE id=tid AND job_id=NEW.job_id;
 END IF;
 NEW.payload:=NEW.payload||jsonb_build_object('auto_task',k,'task_id',tid);
 RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.candidate_case_auto_task() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS candidate_case_auto_task ON gewerkora_erp.candidate_case_events;
CREATE TRIGGER candidate_case_auto_task BEFORE INSERT ON gewerkora_erp.candidate_case_events FOR EACH ROW EXECUTE FUNCTION gewerkora_erp.candidate_case_auto_task();
CREATE OR REPLACE FUNCTION gewerkora_erp.candidate_case_read_record(p_job uuid) RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT jsonb_build_object('job_id',p_job,'internal_only',true,'rows',coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.name),'[]')) FROM (
 SELECT c.id,c.name,c.website,c.contact_hint,c.notes,c.status legacy_status,c.created_at,q.qualification,q.evidence,q.capacity,q.capacity_note,q.checked_at,
 coalesce((SELECT id::text FROM gewerkora_erp.candidate_case_events WHERE candidate_id=c.id AND job_id=p_job ORDER BY id DESC LIMIT 1),'0') revision,
 (SELECT payload FROM gewerkora_erp.candidate_case_events WHERE candidate_id=c.id AND job_id=p_job AND kind='contact' ORDER BY id DESC LIMIT 1) contact,
 (SELECT payload FROM gewerkora_erp.candidate_case_events WHERE candidate_id=c.id AND job_id=p_job AND kind='availability' ORDER BY id DESC LIMIT 1) availability,
 (SELECT payload FROM gewerkora_erp.candidate_case_events WHERE candidate_id=c.id AND job_id=p_job AND kind='followup' ORDER BY id DESC LIMIT 1) followup,
 (SELECT payload->>'status' FROM gewerkora_erp.candidate_case_events WHERE candidate_id=c.id AND job_id=p_job AND kind IN ('status','outgoing','incoming','phone','draft') AND payload ? 'status' ORDER BY id DESC LIMIT 1) pipeline,
 (SELECT count(*) FROM gewerkora_erp.candidate_case_events e WHERE e.candidate_id=c.id AND e.job_id=p_job AND e.kind='incoming' AND e.id>coalesce((SELECT max(id) FROM gewerkora_erp.candidate_case_events WHERE job_id=p_job AND candidate_id=c.id AND kind='read'),0)) unread,
 (SELECT count(*) FROM gewerkora_erp.process_contact_records WHERE job_id=p_job AND candidate_id=c.id) actual_contacts,
 (SELECT coalesce(jsonb_agg(to_jsonb(e) ORDER BY e.id DESC),'[]') FROM (SELECT id::text,kind,payload,created_at FROM gewerkora_erp.candidate_case_events WHERE candidate_id=c.id AND job_id=p_job ORDER BY id DESC LIMIT 60)e) events,
 (SELECT coalesce(jsonb_agg(to_jsonb(o) ORDER BY o.created_at DESC),'[]') FROM (SELECT id,reference,received_on,valid_until,amount_cents::text,basis,start_on,end_on,description,source_note,created_at FROM gewerkora_erp.received_offers WHERE job_id=p_job AND candidate_id=c.id ORDER BY created_at DESC LIMIT 40)o) offers,
 (SELECT coalesce(jsonb_agg(to_jsonb(t)),'[]') FROM (SELECT t.id,t.title,t.due_on,t.done_at FROM gewerkora_v2.case_tasks t WHERE t.job_id=p_job AND EXISTS(SELECT 1 FROM gewerkora_erp.candidate_case_events e WHERE e.job_id=p_job AND e.candidate_id=c.id AND e.payload ? 'task_id' AND e.payload->>'task_id'=t.id::text) ORDER BY t.done_at NULLS FIRST,t.due_on LIMIT 40)t) tasks,
 (SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY a.id DESC),'[]') FROM (SELECT id,channel,contact_on,content,response_due FROM gewerkora_erp.process_contact_records WHERE job_id=p_job AND candidate_id=c.id ORDER BY id DESC LIMIT 30)a) contacts
 FROM gewerkora_v2.case_candidates c LEFT JOIN gewerkora_v2.candidate_checks q ON q.candidate_id=c.id WHERE c.job_id=p_job ORDER BY c.name LIMIT 100
 )x
$fn$;
