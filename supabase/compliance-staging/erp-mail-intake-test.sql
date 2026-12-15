-- Owner-only manual test inbox. This does not receive SMTP/webhooks or send mail.
CREATE TABLE gewerkora_erp.mail_intake_test (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),message_key text NOT NULL UNIQUE CHECK(length(message_key) BETWEEN 3 AND 254),
 sender text NOT NULL CHECK(length(sender) BETWEEN 3 AND 254),subject text NOT NULL CHECK(length(subject) BETWEEN 1 AND 200),
 body text NOT NULL CHECK(length(body) BETWEEN 3 AND 4000),received_on date NOT NULL,
 actor_id uuid NOT NULL,created_at timestamptz NOT NULL DEFAULT now(),
 assigned_job uuid REFERENCES gewerkora_v2.jobs(id),assigned_candidate uuid REFERENCES gewerkora_v2.case_candidates(id),
 assigned_event bigint,assigned_at timestamptz,assigned_by uuid,
 CHECK((assigned_job IS NULL AND assigned_candidate IS NULL AND assigned_event IS NULL AND assigned_at IS NULL AND assigned_by IS NULL) OR (assigned_job IS NOT NULL AND assigned_candidate IS NOT NULL AND assigned_event IS NOT NULL AND assigned_at IS NOT NULL AND assigned_by IS NOT NULL))
);
ALTER TABLE gewerkora_erp.mail_intake_test ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.mail_intake_test FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION gewerkora_erp.mail_intake_matches(p_sender text,p_subject text,p_body text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
WITH refs AS (SELECT DISTINCT (regexp_matches(upper(coalesce(p_subject,'')||' '||coalesce(p_body,'')),'(?:AN|AU)-[0-9]{4}-[0-9]{6,}','g'))[1] code),
 jobs AS (SELECT DISTINCT n.job_id FROM refs r JOIN gewerkora_erp.case_numbers n ON n.code=r.code),
 candidates AS (
 SELECT c.id candidate_id,c.job_id,c.name,j.title,
 EXISTS(SELECT 1 FROM jobs WHERE job_id=c.job_id) ref_match,
 (lower(btrim(c.contact_hint))=lower(btrim(p_sender)) OR EXISTS(SELECT 1 FROM (SELECT payload FROM gewerkora_erp.candidate_case_events WHERE candidate_id=c.id AND job_id=c.job_id AND kind='contact' ORDER BY id DESC LIMIT 1)e WHERE lower(btrim(e.payload->>'email'))=lower(btrim(p_sender))) OR EXISTS(SELECT 1 FROM gewerkora_erp.partner_master_links l JOIN LATERAL(SELECT DISTINCT ON(entry_id) payload FROM gewerkora_erp.partner_master_entries WHERE master_id=l.master_id AND kind='contact' ORDER BY entry_id,id DESC)e ON true WHERE l.candidate_id=c.id AND e.payload->>'active' IS DISTINCT FROM 'false' AND lower(btrim(e.payload->>'email'))=lower(btrim(p_sender)))) sender_match
 FROM gewerkora_v2.case_candidates c JOIN gewerkora_v2.jobs j ON j.id=c.job_id
 WHERE j.kind IN ('request','sos','direct') AND NOT gewerkora_erp.is_pilot_case(j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition d WHERE d.job_id=j.id AND d.state<>'active')
 ), result AS (SELECT * FROM candidates WHERE ref_match OR sender_match ORDER BY (ref_match AND sender_match) DESC,ref_match DESC,sender_match DESC,name LIMIT 100)
 SELECT jsonb_build_object('refs',(SELECT coalesce(jsonb_agg(code),'[]') FROM refs),'reference_jobs',(SELECT count(*) FROM jobs),'matches',coalesce(jsonb_agg(to_jsonb(result)),'[]')) FROM result
$fn$;
CREATE FUNCTION gewerkora_erp.mail_intake_read_record(p_query text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT jsonb_build_object('internal_only',true,'test_only',true,'provider_connected',false,'rows',coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC),'[]')) FROM (
 SELECT a.id,a.message_key,a.sender,a.subject,a.body,a.received_on,a.created_at,a.assigned_job,a.assigned_candidate,a.assigned_at,
 CASE WHEN a.assigned_job IS NULL THEN gewerkora_erp.mail_intake_matches(a.sender,a.subject,a.body) ELSE null END suggestions
 FROM gewerkora_erp.mail_intake_test a WHERE btrim(coalesce(p_query,''))='' OR strpos(lower(a.subject||' '||a.sender||' '||a.message_key),lower(left(btrim(p_query),100)))>0
 ORDER BY a.created_at DESC LIMIT 100)x
$fn$;
CREATE FUNCTION gewerkora_erp.mail_intake_write_record(p_id uuid,p_action text,p_data jsonb,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE m gewerkora_erp.mail_intake_test%rowtype; mid uuid; j uuid; c uuid; expected bigint; r jsonb; sender text; sub text; body text; key text; dt date;
BEGIN
 IF p_actor IS NULL OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR length(p_data::text)>13000 OR p_data->>'confirmed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Test confirmation required';END IF;
 IF p_action='import' THEN
  key:=btrim(coalesce(p_data->>'message_key',''));sender:=lower(btrim(coalesce(p_data->>'sender','')));sub:=btrim(coalesce(p_data->>'subject',''));body:=btrim(coalesce(p_data->>'body',''));dt:=(p_data->>'received_on')::date;
  IF length(key) NOT BETWEEN 3 AND 254 OR sender !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' OR length(sender)>254 OR length(sub) NOT BETWEEN 1 AND 200 OR length(body) NOT BETWEEN 3 AND 4000 OR dt IS NULL OR dt>(now() AT TIME ZONE 'Europe/Berlin')::date THEN RAISE EXCEPTION 'Invalid test message';END IF;
  IF EXISTS(SELECT 1 FROM gewerkora_erp.mail_intake_test WHERE message_key=key) THEN RAISE EXCEPTION 'Message already imported';END IF;
  INSERT INTO gewerkora_erp.mail_intake_test(message_key,sender,subject,body,received_on,actor_id) VALUES(key,sender,sub,body,dt,p_actor) RETURNING id INTO mid;
 ELSIF p_action='assign' THEN
  SELECT * INTO STRICT m FROM gewerkora_erp.mail_intake_test WHERE id=p_id FOR UPDATE;
  IF m.assigned_job IS NOT NULL THEN RAISE EXCEPTION 'Message already assigned';END IF;
  c:=(p_data->>'candidate')::uuid;j:=(p_data->>'job')::uuid;
  PERFORM 1 FROM gewerkora_v2.jobs WHERE id=j AND kind IN ('request','sos','direct') FOR UPDATE;IF NOT FOUND OR gewerkora_erp.is_pilot_case(j) THEN RAISE EXCEPTION 'Only test case permitted';END IF;
  IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.case_candidates WHERE id=c AND job_id=j) THEN RAISE EXCEPTION 'Candidate unavailable';END IF;
  SELECT coalesce(max(id),0) INTO expected FROM gewerkora_erp.candidate_case_events WHERE job_id=j AND candidate_id=c;
  r:=gewerkora_erp.candidate_case_write_record(j,c,expected,'incoming',jsonb_build_object('confirmed',true,'subject',m.subject,'body',left('Absender (manuell erfasst, nicht verifiziert): '||m.sender||chr(10)||m.body,4000),'date',m.received_on,'response_type',p_data->>'response_type','due',coalesce(p_data->>'due','')),p_actor);
  IF r->>'recorded' IS DISTINCT FROM 'true' OR r->>'external_action' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'Assignment failed';END IF;
  UPDATE gewerkora_erp.mail_intake_test SET assigned_job=j,assigned_candidate=c,assigned_event=(r->>'revision')::bigint,assigned_at=now(),assigned_by=p_actor WHERE id=p_id;
  mid:=p_id;
 ELSE RAISE EXCEPTION 'Invalid mail action';END IF;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.mail_intake_test.'||p_action,coalesce(j,mid));
 RETURN jsonb_build_object('recorded',true,'external_action',false,'test_only',true,'id',mid,'job_id',j,'candidate_id',c);
END $fn$;
CREATE FUNCTION gewerkora_erp.mail_intake_read(p_query text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$ DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.mail_intake_read_record(p_query);END $fn$;
CREATE FUNCTION gewerkora_erp.mail_intake_write(p_id uuid,p_action text,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$ DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.mail_intake_write_record(p_id,p_action,p_data,auth.uid());END $fn$;
CREATE FUNCTION public.gw_erp_mail_intake_read(p_query text) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.mail_intake_read(p_query) $fn$;
CREATE FUNCTION public.gw_erp_mail_intake_write(p_id uuid,p_action text,p_data jsonb) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.mail_intake_write(p_id,p_action,p_data) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.mail_intake_matches(text,text,text),gewerkora_erp.mail_intake_read_record(text),gewerkora_erp.mail_intake_write_record(uuid,text,jsonb,uuid),gewerkora_erp.mail_intake_read(text),gewerkora_erp.mail_intake_write(uuid,text,jsonb),public.gw_erp_mail_intake_read(text),public.gw_erp_mail_intake_write(uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.mail_intake_read(text),gewerkora_erp.mail_intake_write(uuid,text,jsonb),public.gw_erp_mail_intake_read(text),public.gw_erp_mail_intake_write(uuid,text,jsonb) TO authenticated;
