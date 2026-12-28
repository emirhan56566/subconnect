-- Staging only: atomic reply draft / attachment links for assigned test inbox messages.
CREATE TABLE gewerkora_erp.mail_intake_artifacts (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 message_id uuid NOT NULL REFERENCES gewerkora_erp.mail_intake_test(id) ON DELETE RESTRICT,
 draft_id uuid UNIQUE REFERENCES gewerkora_erp.case_mail_drafts(id) ON DELETE RESTRICT,
 file_id uuid UNIQUE REFERENCES gewerkora_erp.case_file_archive(id) ON DELETE RESTRICT,
 actor_id uuid NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
 CHECK (num_nonnulls(draft_id,file_id)=1)
);
CREATE INDEX gw_mail_artifacts_message_idx ON gewerkora_erp.mail_intake_artifacts(message_id,id);
ALTER TABLE gewerkora_erp.mail_intake_artifacts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.mail_intake_artifacts FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION gewerkora_erp.mail_artifact_read_record(p_job uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct')) THEN RAISE EXCEPTION 'Case required';END IF;
 RETURN jsonb_build_object('test_only',true,'external_action',false,'job_id',p_job,
 'locked',gewerkora_erp.is_pilot_case(p_job) OR EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active'),
 'rows',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.received_on DESC,x.created_at DESC) FROM (
 SELECT m.id,m.sender,m.subject,m.body,m.received_on,m.created_at,m.assigned_candidate,c.name candidate_name,
 (SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY a.id DESC),'[]') FROM (
 SELECT l.id::text,l.draft_id,l.file_id,d.subject draft_subject,f.filename,
 CASE WHEN l.file_id IS NOT NULL THEN coalesce((SELECT kind FROM gewerkora_erp.case_file_events e WHERE e.file_id=l.file_id ORDER BY id DESC LIMIT 1),'stored') ELSE 'draft' END state,l.created_at
 FROM gewerkora_erp.mail_intake_artifacts l LEFT JOIN gewerkora_erp.case_mail_drafts d ON d.id=l.draft_id LEFT JOIN gewerkora_erp.case_file_archive f ON f.id=l.file_id WHERE l.message_id=m.id ORDER BY l.id DESC LIMIT 100)a) artifacts
 FROM gewerkora_erp.mail_intake_test m JOIN gewerkora_v2.case_candidates c ON c.id=m.assigned_candidate AND c.job_id=p_job
 WHERE m.assigned_job=p_job ORDER BY m.received_on DESC,m.created_at DESC LIMIT 100)x),'[]'));
END $fn$;

CREATE FUNCTION gewerkora_erp.mail_artifact_write_record(p_job uuid,p_message uuid,p_action text,p_data jsonb,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE m gewerkora_erp.mail_intake_test%rowtype; r jsonb; rev bigint; did uuid; fid uuid; subj text; note text;
BEGIN
 IF p_actor IS NULL OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR length(p_data::text)>2900000 OR p_data->>'confirmed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Test confirmation required';END IF;
 SELECT * INTO STRICT m FROM gewerkora_erp.mail_intake_test WHERE id=p_message AND assigned_job=p_job FOR UPDATE;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;
 IF NOT FOUND OR gewerkora_erp.is_pilot_case(p_job) OR EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active') THEN RAISE EXCEPTION 'Only active test case permitted';END IF;
 IF (SELECT count(*) FROM gewerkora_erp.mail_intake_artifacts WHERE message_id=p_message)>=100 THEN RAISE EXCEPTION 'Message artifact limit';END IF;
 IF p_action='reply' THEN
  did:=(p_data->>'draft_id')::uuid;subj:=btrim(coalesce(p_data->>'subject',''));
  IF did IS NULL OR length(subj) NOT BETWEEN 1 AND 200 OR length(btrim(coalesce(p_data->>'body',''))) NOT BETWEEN 1 AND 4000 THEN RAISE EXCEPTION 'Invalid reply';END IF;
  SELECT coalesce(max(id),0) INTO rev FROM gewerkora_erp.candidate_case_events WHERE job_id=p_job AND candidate_id=m.assigned_candidate;
  r:=gewerkora_erp.candidate_case_write_record(p_job,m.assigned_candidate,rev,'draft',jsonb_build_object('confirmed',true,'draft_id',did,'recipient',m.sender,'subject',subj,'body',p_data->>'body','attachments','[]'::jsonb),p_actor);
  IF r->>'recorded' IS DISTINCT FROM 'true' OR r->>'external_action' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'Draft failed';END IF;
 ELSIF p_action='attachment' THEN
  note:=btrim(coalesce(p_data->>'note',''));IF length(note) NOT BETWEEN 3 AND 500 THEN RAISE EXCEPTION 'Attachment source evidence required';END IF;
  r:=gewerkora_erp.case_file_write_record(p_job,'upload',jsonb_build_object('confirmed',true,'candidate',m.assigned_candidate,'offer','','category','email_attachment','filename',p_data->>'filename','mime',p_data->>'mime','data',p_data->>'data','sha256',p_data->>'sha256','note',left('Test-Nachricht '||m.id||' · '||m.sender||' · '||m.received_on||' · '||note,1000)),p_actor);
  IF r->>'recorded' IS DISTINCT FROM 'true' OR r->>'external_action' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'Archive failed';END IF;
  fid:=(r->>'file_id')::uuid;
 ELSE RAISE EXCEPTION 'Invalid artifact action';END IF;
 INSERT INTO gewerkora_erp.mail_intake_artifacts(message_id,draft_id,file_id,actor_id) VALUES(m.id,did,fid,p_actor);
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.mail_artifact.'||p_action,p_job);
 RETURN jsonb_build_object('recorded',true,'external_action',false,'test_only',true,'job_id',p_job,'message_id',m.id,'draft_id',did,'file_id',fid);
END $fn$;

CREATE FUNCTION gewerkora_erp.mail_artifact_read(p_job uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.mail_artifact_read_record(p_job);END $fn$;
CREATE FUNCTION gewerkora_erp.mail_artifact_write(p_job uuid,p_message uuid,p_action text,p_data jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.mail_artifact_write_record(p_job,p_message,p_action,p_data,auth.uid());END $fn$;
CREATE FUNCTION public.gw_erp_mail_artifact_read(p_job uuid) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.mail_artifact_read(p_job) $fn$;
CREATE FUNCTION public.gw_erp_mail_artifact_write(p_job uuid,p_message uuid,p_action text,p_data jsonb) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.mail_artifact_write(p_job,p_message,p_action,p_data) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.mail_artifact_read_record(uuid),gewerkora_erp.mail_artifact_write_record(uuid,uuid,text,jsonb,uuid),gewerkora_erp.mail_artifact_read(uuid),gewerkora_erp.mail_artifact_write(uuid,uuid,text,jsonb),public.gw_erp_mail_artifact_read(uuid),public.gw_erp_mail_artifact_write(uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.mail_artifact_read(uuid),gewerkora_erp.mail_artifact_write(uuid,uuid,text,jsonb),public.gw_erp_mail_artifact_read(uuid),public.gw_erp_mail_artifact_write(uuid,uuid,text,jsonb) TO authenticated;
