CREATE TABLE gewerkora_erp.case_quick_task_details(
 task_id uuid PRIMARY KEY REFERENCES gewerkora_v2.case_tasks(id),
 priority text NOT NULL CHECK(priority IN ('low','normal','high','urgent')),
 description text NOT NULL CHECK(length(description)<=1500)
);
CREATE TABLE gewerkora_erp.case_mail_drafts(
 id uuid PRIMARY KEY,job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),
 recipient text NOT NULL,subject text NOT NULL,body text NOT NULL,
 attachments jsonb NOT NULL,actor_id uuid NOT NULL,created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE gewerkora_erp.case_quick_task_details ENABLE ROW LEVEL SECURITY;
ALTER TABLE gewerkora_erp.case_mail_drafts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.case_quick_task_details,gewerkora_erp.case_mail_drafts FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION gewerkora_erp.case_quick_context(p_job uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); j gewerkora_v2.jobs%rowtype; w gewerkora_v2.case_work%rowtype; s text; pr jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;
 SELECT * INTO STRICT j FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct');
 SELECT * INTO w FROM gewerkora_v2.case_work WHERE job_id=p_job;
 SELECT state INTO s FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job;
 pr:=gewerkora_erp.process_state(p_job);
 RETURN jsonb_build_object('id',p_job,'internal_only',true,'title',j.title,'status',j.status,'numbers',gewerkora_erp.case_number_info(p_job),'pilot',gewerkora_erp.is_pilot_case(p_job),'disposition',coalesce(s,'active'),'can_trash',gewerkora_erp.case_list_can_trash(p_job),'process',pr,'paid_cents',(SELECT coalesce(sum(e.cents),0)::text FROM gewerkora_erp.payment_entries e WHERE e.document_id=(pr->'invoice'->>'id')::uuid),'work',jsonb_build_object('followup_on',w.followup_on,'next_action',coalesce(w.next_action,''),'revision',w.updated_at),'staff',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',m.user_id,'name',m.display_name) ORDER BY m.display_name),'[]') FROM gewerkora_v2.staff_members m WHERE m.active),'task_details',(SELECT coalesce(jsonb_object_agg(t.id::text,jsonb_build_object('description',q.description,'priority',q.priority,'assignee',m.display_name)),'{}') FROM gewerkora_v2.case_tasks t LEFT JOIN gewerkora_erp.case_quick_task_details q ON q.task_id=t.id LEFT JOIN gewerkora_v2.staff_assignments a ON a.task_id=t.id LEFT JOIN gewerkora_v2.staff_members m ON m.user_id=a.assignee WHERE t.job_id=p_job),'drafts',(SELECT coalesce(jsonb_agg(to_jsonb(d) ORDER BY d.created_at DESC),'[]') FROM (SELECT id,recipient,subject,body,attachments,created_at FROM gewerkora_erp.case_mail_drafts WHERE job_id=p_job ORDER BY created_at DESC LIMIT 20)d));
END $fn$;
CREATE FUNCTION gewerkora_erp.case_quick_record(p_job uuid,p_action text,p_data jsonb,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE j gewerkora_v2.jobs%rowtype; w gewerkora_v2.case_work%rowtype; tid uuid; note text; category text; title text; description text; priority text; recipient text; item jsonb; attachments jsonb; draft_id uuid;
BEGIN
 IF p_actor IS NULL OR p_action NOT IN ('note','task','followup','mail') OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR length(p_data::text)>24000 THEN RAISE EXCEPTION 'Invalid quick action';END IF;
 SELECT * INTO STRICT j FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;
 IF EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active') THEN RAISE EXCEPTION 'Case is archived';END IF;
 IF p_action='note' THEN
  category:=p_data->>'category';title:=btrim(coalesce(p_data->>'title',''));note:=btrim(coalesce(p_data->>'body',''));
  IF category NOT IN ('Telefonat Kunde','Telefonat Fachbetrieb','Kundenabsprache','Interne Notiz','Rückmeldung','Sonstiges') OR length(title) NOT BETWEEN 1 AND 160 OR length(note) NOT BETWEEN 1 AND 1750 THEN RAISE EXCEPTION 'Invalid note';END IF;
  INSERT INTO gewerkora_v2.case_notes(job_id,body,actor) VALUES(p_job,category||' – '||title||chr(10)||note,p_actor);
 ELSIF p_action='task' THEN
  title:=btrim(coalesce(p_data->>'title',''));description:=btrim(coalesce(p_data->>'description',''));priority:=p_data->>'priority';
  IF length(title) NOT BETWEEN 1 AND 200 OR length(description)>1500 OR priority NOT IN ('low','normal','high','urgent') THEN RAISE EXCEPTION 'Invalid task';END IF;
  INSERT INTO gewerkora_v2.case_tasks(job_id,title,due_on,created_by) VALUES(p_job,title,nullif(p_data->>'due_on','')::date,p_actor) RETURNING id INTO tid;
  INSERT INTO gewerkora_erp.case_quick_task_details VALUES(tid,priority,description);
  IF coalesce(p_data->>'assignee','')<>'' THEN
   IF gewerkora_erp.is_pilot_case(p_job) THEN RAISE EXCEPTION 'Pilot assignment unavailable';END IF;
   IF length(description)<1 THEN RAISE EXCEPTION 'Staff brief required';END IF;
   PERFORM public.gw_v37_team(p_actor,'assign',jsonb_build_object('task_id',tid,'assignee',p_data->>'assignee','brief',description));
  END IF;
 ELSIF p_action='followup' THEN
  SELECT * INTO w FROM gewerkora_v2.case_work WHERE job_id=p_job;
  IF coalesce(w.updated_at::text,'') IS DISTINCT FROM coalesce(nullif(p_data->>'revision','')::timestamptz::text,'') THEN RAISE EXCEPTION 'Work status changed' USING ERRCODE='40001';END IF;
  IF length(coalesce(p_data->>'next_action',''))>300 THEN RAISE EXCEPTION 'Invalid followup';END IF;
  INSERT INTO gewerkora_v2.case_work(job_id,stage,priority,next_action,followup_on,updated_by) VALUES(p_job,coalesce(w.stage,'new'),coalesce(w.priority,'normal'),coalesce(p_data->>'next_action',''),nullif(p_data->>'due_on','')::date,p_actor)
  ON CONFLICT(job_id) DO UPDATE SET next_action=excluded.next_action,followup_on=excluded.followup_on,updated_at=now(),updated_by=p_actor;
 ELSIF p_action='mail' THEN
  recipient:=btrim(coalesce(p_data->>'recipient',''));title:=btrim(coalesce(p_data->>'subject',''));description:=btrim(coalesce(p_data->>'body',''));attachments:=p_data->'attachments';draft_id:=(p_data->>'draft_id')::uuid;
  IF length(recipient)>254 OR recipient !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' OR length(title) NOT BETWEEN 1 AND 200 OR length(description) NOT BETWEEN 1 AND 4000 OR jsonb_typeof(attachments) IS DISTINCT FROM 'array' OR jsonb_array_length(attachments)>20 THEN RAISE EXCEPTION 'Invalid mail draft';END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(attachments) LOOP
   IF NOT EXISTS(SELECT 1 FROM gewerkora_erp.order_doc_versions v WHERE v.job_id=p_job AND v.document_id=(item->>'document_id')::uuid AND v.id=(item->>'revision')::bigint AND v.state='reviewed' AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.order_doc_versions n WHERE n.document_id=v.document_id AND n.id>v.id)) THEN RAISE EXCEPTION 'Attachment revision unavailable';END IF;
  END LOOP;
  INSERT INTO gewerkora_erp.case_mail_drafts(id,job_id,recipient,subject,body,attachments,actor_id) VALUES(draft_id,p_job,recipient,title,description,attachments,p_actor) ON CONFLICT(id) DO NOTHING;
  IF NOT FOUND THEN RAISE EXCEPTION 'Draft already saved';END IF;
 END IF;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.case.quick.'||p_action,p_job);
 RETURN jsonb_build_object('recorded',true,'external_action',false,'task_id',tid,'draft_id',draft_id);
END $fn$;
CREATE FUNCTION gewerkora_erp.case_quick_write(p_job uuid,p_action text,p_data jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF; RETURN gewerkora_erp.case_quick_record(p_job,p_action,p_data,auth.uid());END $fn$;
CREATE FUNCTION public.gw_erp_case_quick_context(p_job uuid) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.case_quick_context(p_job) $fn$;
CREATE FUNCTION public.gw_erp_case_quick_write(p_job uuid,p_action text,p_data jsonb) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.case_quick_write(p_job,p_action,p_data) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.case_quick_context(uuid),gewerkora_erp.case_quick_record(uuid,text,jsonb,uuid),gewerkora_erp.case_quick_write(uuid,text,jsonb),public.gw_erp_case_quick_context(uuid),public.gw_erp_case_quick_write(uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.case_quick_context(uuid),gewerkora_erp.case_quick_write(uuid,text,jsonb),public.gw_erp_case_quick_context(uuid),public.gw_erp_case_quick_write(uuid,text,jsonb) TO authenticated;
