
CREATE TABLE gewerkora_erp.candidate_case_events (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),
 candidate_id uuid NOT NULL REFERENCES gewerkora_v2.case_candidates(id),
 kind text NOT NULL CHECK(kind IN ('status','outgoing','incoming','phone','note','draft','followup','task','contact','availability','document','read')),
 payload jsonb NOT NULL, actor_id uuid NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX candidate_case_events_idx ON gewerkora_erp.candidate_case_events(job_id,candidate_id,id DESC);
ALTER TABLE gewerkora_erp.candidate_case_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.candidate_case_events FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION gewerkora_erp.candidate_case_read_record(p_job uuid) RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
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
 (SELECT coalesce(jsonb_agg(to_jsonb(t)),'[]') FROM (SELECT t.id,t.title,t.due_on,t.done_at FROM gewerkora_v2.case_tasks t WHERE t.job_id=p_job AND EXISTS(SELECT 1 FROM gewerkora_erp.candidate_case_events e WHERE e.job_id=p_job AND e.candidate_id=c.id AND e.kind IN ('task','followup') AND e.payload->>'task_id'=t.id::text) ORDER BY t.done_at NULLS FIRST,t.due_on LIMIT 40)t) tasks,
 (SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY a.id DESC),'[]') FROM (SELECT id,channel,contact_on,content,response_due FROM gewerkora_erp.process_contact_records WHERE job_id=p_job AND candidate_id=c.id ORDER BY id DESC LIMIT 30)a) contacts
 FROM gewerkora_v2.case_candidates c LEFT JOIN gewerkora_v2.candidate_checks q ON q.candidate_id=c.id WHERE c.job_id=p_job ORDER BY c.name LIMIT 100
 )x
$fn$;
CREATE FUNCTION gewerkora_erp.candidate_case_write_record(p_job uuid,p_candidate uuid,p_expected bigint,p_kind text,p_data jsonb,p_actor uuid) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE c gewerkora_v2.case_candidates%rowtype; cur bigint; v jsonb; st jsonb; step jsonb; status text; body text; subject text; day date; due date; tid uuid; old_task uuid; new_id bigint; channel text; draft uuid; res jsonb; doc uuid; rev bigint; email text; contact_id bigint; response_type text;
BEGIN
 IF p_actor IS NULL OR p_expected IS NULL OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR length(p_data::text)>24000 THEN RAISE EXCEPTION 'Invalid candidate data';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;IF NOT FOUND THEN RAISE EXCEPTION 'Case required';END IF;
 IF EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active') THEN RAISE EXCEPTION 'Case is archived';END IF;
 SELECT * INTO STRICT c FROM gewerkora_v2.case_candidates WHERE id=p_candidate AND job_id=p_job FOR UPDATE;
 SELECT coalesce(max(id),0) INTO cur FROM gewerkora_erp.candidate_case_events WHERE job_id=p_job AND candidate_id=p_candidate;
 IF cur<>p_expected THEN RAISE EXCEPTION 'Candidate version changed' USING ERRCODE='40001';END IF;
 body:=btrim(coalesce(p_data->>'body',''));subject:=btrim(coalesce(p_data->>'subject',''));status:=p_data->>'status';
 IF p_kind='status' THEN
  IF status IS NULL OR status NOT IN ('found','review','prepared','sent','waiting','reply','questions','announced','offer','shortlisted','selected','declined','unsuitable') OR length(body) NOT BETWEEN 3 AND 1500 THEN RAISE EXCEPTION 'Status reason required';END IF;
  IF status IN ('sent','waiting') AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.process_contact_records WHERE job_id=p_job AND candidate_id=p_candidate) THEN RAISE EXCEPTION 'Document contact first';END IF;
  IF status IN ('reply','questions','announced','declined') AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.candidate_case_events WHERE job_id=p_job AND candidate_id=p_candidate AND kind IN ('incoming','phone')) AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.process_work_reviews WHERE job_id=p_job AND step_key='response' AND payload->>'candidate'=p_candidate::text) THEN RAISE EXCEPTION 'Document response first';END IF;
  IF status='offer' AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.received_offers WHERE job_id=p_job AND candidate_id=p_candidate) THEN RAISE EXCEPTION 'Record offer first';END IF;
  IF status='selected' AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.process_work_reviews r JOIN gewerkora_erp.received_offers o ON o.id::text=r.payload->>'offer' WHERE r.job_id=p_job AND r.step_key='decision' AND o.candidate_id=p_candidate AND r.event_id=(SELECT max(id) FROM gewerkora_erp.process_events WHERE job_id=p_job AND step_key='decision') AND EXISTS(SELECT 1 FROM jsonb_array_elements(gewerkora_erp.process_state(p_job)->'steps')x WHERE x->>'key'='decision' AND (x->>'done')::boolean)) THEN RAISE EXCEPTION 'Document customer decision first';END IF;
  v:=jsonb_build_object('status',status,'body',body);
 ELSIF p_kind IN ('outgoing','incoming','phone') THEN
  day:=(p_data->>'date')::date;due:=nullif(p_data->>'due','')::date;channel:=CASE WHEN p_kind='phone' THEN 'Telefon' ELSE 'E-Mail' END;
  IF day IS NULL OR day>(now() AT TIME ZONE 'Europe/Berlin')::date OR day<'2000-01-01'::date OR due<day OR length(body) NOT BETWEEN 3 AND 4000 OR length(subject)>200 OR p_data->>'confirmed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Actual communication evidence required';END IF;
  IF p_kind IN ('outgoing','phone') THEN
   INSERT INTO gewerkora_erp.process_contact_records(job_id,candidate_id,channel,contact_on,content,response_due,actor_id) VALUES(p_job,p_candidate,channel,day,left(subject||chr(10)||body,1500),due,p_actor) RETURNING id INTO contact_id;
   UPDATE gewerkora_v2.case_candidates SET status='contacted' WHERE id=p_candidate AND gewerkora_v2.case_candidates.status='found';
  END IF;
  response_type:=p_data->>'response_type';
  IF p_kind='incoming' OR (p_kind='phone' AND coalesce(response_type,'')<>'') THEN
   IF response_type IS NULL OR response_type NOT IN ('Interesse','Rückfrage','Angebot angekündigt','Absage','Angebot erhalten') THEN RAISE EXCEPTION 'Response type required';END IF;
   status:=CASE response_type WHEN 'Rückfrage' THEN 'questions' WHEN 'Angebot angekündigt' THEN 'announced' WHEN 'Absage' THEN 'declined' ELSE 'reply' END;
   IF EXISTS(SELECT 1 FROM gewerkora_erp.process_contact_records WHERE job_id=p_job AND candidate_id=p_candidate) THEN
    st:=gewerkora_erp.process_state(p_job);SELECT x INTO step FROM jsonb_array_elements(st->'steps')x WHERE x->>'key'='response';
    PERFORM gewerkora_erp.process_work_write_record(p_job,'response','review',step->>'hash',jsonb_build_object('confirmed',true,'candidate',p_candidate,'result_type',response_type,'date',day::text,'result',left(body,1500)),p_actor);
   END IF;
  ELSE status:=CASE WHEN due IS NULL THEN 'sent' ELSE 'waiting' END;
  END IF;
  v:=jsonb_build_object('status',status,'subject',subject,'body',body,'date',day,'due',due,'response_type',response_type,'contact_id',contact_id,'manual',true);
 ELSIF p_kind='draft' THEN
  draft:=(p_data->>'draft_id')::uuid;res:=gewerkora_erp.case_quick_record(p_job,'mail',p_data,p_actor);
  v:=jsonb_build_object('draft_id',draft,'recipient',p_data->>'recipient','subject',p_data->>'subject','body',p_data->>'body','attachments',p_data->'attachments','status','prepared','sent',false);
 ELSIF p_kind='note' THEN
  IF length(body) NOT BETWEEN 3 AND 1500 THEN RAISE EXCEPTION 'Note required';END IF;v:=jsonb_build_object('body',body);
 ELSIF p_kind='contact' THEN
  email:=btrim(coalesce(p_data->>'email',''));IF length(email)>254 OR (email<>'' AND email !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$') OR length(coalesce(p_data->>'person',''))>160 OR length(coalesce(p_data->>'phone',''))>80 OR length(coalesce(p_data->>'role',''))>120 THEN RAISE EXCEPTION 'Invalid candidate contact';END IF;
  v:=jsonb_build_object('person',btrim(coalesce(p_data->>'person','')),'email',email,'phone',btrim(coalesce(p_data->>'phone','')),'role',btrim(coalesce(p_data->>'role','')));
 ELSIF p_kind='availability' THEN
  IF coalesce(p_data->>'capacity','') NOT IN ('unknown','requested','available','unavailable') OR length(body) NOT BETWEEN 3 AND 1000 OR nullif(p_data->>'start_on','')::date>nullif(p_data->>'end_on','')::date OR p_data->>'confirmed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Availability evidence required';END IF;
  INSERT INTO gewerkora_v2.candidate_checks(candidate_id,qualification,evidence,capacity,capacity_note,checked_at,checked_by) VALUES(p_candidate,'unknown','',p_data->>'capacity',body,now(),p_actor) ON CONFLICT(candidate_id) DO UPDATE SET capacity=excluded.capacity,capacity_note=excluded.capacity_note,checked_at=excluded.checked_at,checked_by=excluded.checked_by;
  v:=jsonb_build_object('capacity',p_data->>'capacity','body',body,'start_on',nullif(p_data->>'start_on','')::date,'end_on',nullif(p_data->>'end_on','')::date);
 ELSIF p_kind IN ('followup','task') THEN
  due:=nullif(p_data->>'due','')::date;IF length(body) NOT BETWEEN 3 AND 1500 OR (p_kind='followup' AND due IS NULL) THEN RAISE EXCEPTION 'Task details required';END IF;
  IF p_kind='followup' THEN SELECT (payload->>'task_id')::uuid INTO old_task FROM gewerkora_erp.candidate_case_events WHERE job_id=p_job AND candidate_id=p_candidate AND kind='followup' ORDER BY id DESC LIMIT 1;END IF;
  IF old_task IS NOT NULL AND EXISTS(SELECT 1 FROM gewerkora_v2.case_tasks WHERE id=old_task AND job_id=p_job AND done_at IS NULL) THEN UPDATE gewerkora_v2.case_tasks SET due_on=due,title=left(c.name||' · '||body,200) WHERE id=old_task;tid:=old_task;
  ELSE INSERT INTO gewerkora_v2.case_tasks(job_id,title,due_on,created_by) VALUES(p_job,left(c.name||' · '||body,200),due,p_actor) RETURNING id INTO tid;END IF;
  v:=jsonb_build_object('body',body,'due',due,'task_id',tid);
 ELSIF p_kind='document' THEN
  doc:=(p_data->>'document_id')::uuid;rev:=(p_data->>'revision')::bigint;
  IF NOT EXISTS(SELECT 1 FROM gewerkora_erp.order_doc_versions WHERE job_id=p_job AND document_id=doc AND id=rev AND state<>'deleted' AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.order_doc_versions n WHERE n.document_id=doc AND n.id>rev)) THEN RAISE EXCEPTION 'Document revision unavailable';END IF;
  v:=jsonb_build_object('document_id',doc,'revision',rev::text);
 ELSIF p_kind='read' THEN v:='{}'::jsonb;
 ELSE RAISE EXCEPTION 'Invalid candidate action';END IF;
 INSERT INTO gewerkora_erp.candidate_case_events(job_id,candidate_id,kind,payload,actor_id) VALUES(p_job,p_candidate,p_kind,v,p_actor) RETURNING id INTO new_id;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.candidate.'||p_kind,p_job);
 RETURN jsonb_build_object('recorded',true,'external_action',false,'revision',new_id::text);
END $fn$;
CREATE FUNCTION gewerkora_erp.candidate_case_read(p_job uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$ DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.candidate_case_read_record(p_job);END $fn$;
CREATE FUNCTION gewerkora_erp.candidate_case_write(p_job uuid,p_candidate uuid,p_expected bigint,p_kind text,p_data jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$ DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.candidate_case_write_record(p_job,p_candidate,p_expected,p_kind,p_data,auth.uid());END $fn$;
CREATE FUNCTION public.gw_erp_candidate_case_read(p_job uuid) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.candidate_case_read(p_job) $fn$;
CREATE FUNCTION public.gw_erp_candidate_case_write(p_job uuid,p_candidate uuid,p_expected bigint,p_kind text,p_data jsonb) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.candidate_case_write(p_job,p_candidate,p_expected,p_kind,p_data) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.candidate_case_read_record(uuid),gewerkora_erp.candidate_case_write_record(uuid,uuid,bigint,text,jsonb,uuid),gewerkora_erp.candidate_case_read(uuid),gewerkora_erp.candidate_case_write(uuid,uuid,bigint,text,jsonb),public.gw_erp_candidate_case_read(uuid),public.gw_erp_candidate_case_write(uuid,uuid,bigint,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.candidate_case_read(uuid),gewerkora_erp.candidate_case_write(uuid,uuid,bigint,text,jsonb),public.gw_erp_candidate_case_read(uuid),public.gw_erp_candidate_case_write(uuid,uuid,bigint,text,jsonb) TO authenticated;
