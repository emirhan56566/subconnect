CREATE OR REPLACE FUNCTION gewerkora_erp.process_write_record(p_job uuid, p_step text, p_action text, p_hash text, p_note text, p_due date, p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql

 SET search_path TO 'pg_catalog'
AS $function$
DECLARE st jsonb; step jsonb; tid uuid; note_text text:=btrim(coalesce(p_note,''));
BEGIN
 IF p_actor IS NULL OR p_action NOT IN ('confirm','reopen','waiting','task') OR length(btrim(coalesce(p_note,'')))>1500 THEN RAISE EXCEPTION 'Invalid process operation';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job FOR UPDATE;
 st:=gewerkora_erp.process_state(p_job);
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
 st:=gewerkora_erp.process_state(p_job);
 SELECT x INTO STRICT step FROM jsonb_array_elements(st->'steps')x WHERE x->>'key'=p_step;
 IF p_action='confirm' AND NOT (step->>'done')::boolean THEN RAISE EXCEPTION 'Process confirmation not reflected';END IF;
 RETURN jsonb_build_object('recorded',true,'external_action',false,'task_id',tid,'step',step,'phase_done',st->'phase_done');
END $function$;
REVOKE ALL ON FUNCTION gewerkora_erp.process_write_record(uuid,text,text,text,text,date,uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION gewerkora_erp.process_write(p_job uuid,p_step text,p_action text,p_hash text,p_note text,p_due date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required' USING ERRCODE='42501';END IF;
 RETURN gewerkora_erp.process_write_record(p_job,p_step,p_action,p_hash,p_note,p_due,auth.uid());
END $fn$;
