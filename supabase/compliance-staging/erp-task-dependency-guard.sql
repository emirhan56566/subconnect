-- Explicit internal task dependencies, scoped to synthetic cases. No automatic task completion.
CREATE TABLE gewerkora_erp.task_dependency_events(
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),
 task_id uuid NOT NULL REFERENCES gewerkora_v2.case_tasks(id),
 prerequisite_id uuid NOT NULL REFERENCES gewerkora_v2.case_tasks(id),
 active boolean NOT NULL,reason text NOT NULL CHECK(length(btrim(reason)) BETWEEN 3 AND 500),
 actor_id uuid NOT NULL,created_at timestamptz NOT NULL DEFAULT now(),
 CHECK(task_id<>prerequisite_id)
);
CREATE INDEX task_dependency_events_lookup ON gewerkora_erp.task_dependency_events(job_id,task_id,prerequisite_id,id DESC);
ALTER TABLE gewerkora_erp.task_dependency_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.task_dependency_events FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION gewerkora_erp.task_dependencies(p_job uuid) RETURNS TABLE(task_id uuid,prerequisite_id uuid,revision text,active boolean,reason text)
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT DISTINCT ON(e.task_id,e.prerequisite_id) e.task_id,e.prerequisite_id,e.id::text,e.active,e.reason
 FROM gewerkora_erp.task_dependency_events e WHERE e.job_id=p_job ORDER BY e.task_id,e.prerequisite_id,e.id DESC
$fn$;
CREATE FUNCTION gewerkora_erp.task_dependency_read_record(p_job uuid) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT jsonb_build_object('internal_only',true,'job_id',p_job,'pilot_locked',gewerkora_erp.is_pilot_case(p_job),
 'rows',coalesce(jsonb_agg(to_jsonb(x)),'[]')) FROM (
 SELECT d.*,t.title task_title,p.title prerequisite_title,p.done_at prerequisite_done,t.done_at task_done FROM gewerkora_erp.task_dependencies(p_job)d
 JOIN gewerkora_v2.case_tasks t ON t.id=d.task_id AND t.job_id=p_job
 JOIN gewerkora_v2.case_tasks p ON p.id=d.prerequisite_id AND p.job_id=p_job
 WHERE d.active ORDER BY t.title,p.title LIMIT 200)x
$fn$;
CREATE FUNCTION gewerkora_erp.task_dependency_write_record(p_job uuid,p_task uuid,p_prerequisite uuid,p_expected text,p_active boolean,p_reason text,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE old record; r bigint; t gewerkora_v2.case_tasks%rowtype; p gewerkora_v2.case_tasks%rowtype;
BEGIN
 IF p_actor IS NULL OR p_active IS NULL OR p_task=p_prerequisite OR length(btrim(coalesce(p_reason,''))) NOT BETWEEN 3 AND 500 THEN RAISE EXCEPTION 'Invalid dependency';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;IF NOT FOUND OR gewerkora_erp.is_pilot_case(p_job) THEN RAISE EXCEPTION 'Test case required';END IF;
 IF EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active') THEN RAISE EXCEPTION 'Case is archived';END IF;
 SELECT * INTO STRICT t FROM gewerkora_v2.case_tasks WHERE id=p_task AND job_id=p_job FOR UPDATE;
 SELECT * INTO STRICT p FROM gewerkora_v2.case_tasks WHERE id=p_prerequisite AND job_id=p_job FOR UPDATE;
 SELECT * INTO old FROM gewerkora_erp.task_dependencies(p_job)d WHERE d.task_id=p_task AND d.prerequisite_id=p_prerequisite;
 IF coalesce(old.revision,'0') IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Dependency changed';END IF;
 IF coalesce(old.active,false)=p_active THEN RAISE EXCEPTION 'Dependency unchanged';END IF;
 IF p_active AND (t.done_at IS NOT NULL OR p.done_at IS NOT NULL) THEN RAISE EXCEPTION 'Both tasks must be open';END IF;
 IF p_active AND (SELECT count(*) FROM gewerkora_erp.task_dependencies(p_job) WHERE active)>=200 THEN RAISE EXCEPTION 'Dependency limit';END IF;
 IF p_active AND EXISTS(WITH RECURSIVE reach(x) AS (SELECT p_prerequisite UNION SELECT d.prerequisite_id FROM reach r JOIN gewerkora_erp.task_dependencies(p_job)d ON d.task_id=r.x AND d.active) SELECT 1 FROM reach WHERE x=p_task) THEN RAISE EXCEPTION 'Circular dependency';END IF;
 INSERT INTO gewerkora_erp.task_dependency_events(job_id,task_id,prerequisite_id,active,reason,actor_id) VALUES(p_job,p_task,p_prerequisite,p_active,btrim(p_reason),p_actor) RETURNING id INTO r;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.task_dependency',p_job);
 RETURN jsonb_build_object('recorded',true,'external_action',false,'revision',r::text);
END $fn$;
-- A task marked complete must have no outstanding explicitly linked prerequisites.
-- Never auto-complete a task or force another task open.
CREATE FUNCTION gewerkora_erp.task_dependency_guard() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
BEGIN
 IF NEW.job_id IS NULL THEN RETURN NEW;END IF;
 IF NEW.done_at IS DISTINCT FROM OLD.done_at THEN
  PERFORM 1 FROM gewerkora_v2.jobs WHERE id=NEW.job_id FOR UPDATE;
  IF NEW.done_at IS NOT NULL AND EXISTS(SELECT 1 FROM gewerkora_erp.task_dependencies(NEW.job_id)d JOIN gewerkora_v2.case_tasks p ON p.id=d.prerequisite_id WHERE d.active AND d.task_id=NEW.id AND p.done_at IS NULL) THEN RAISE EXCEPTION 'Open prerequisite tasks';END IF;
  IF NEW.done_at IS NULL AND EXISTS(SELECT 1 FROM gewerkora_erp.task_dependencies(NEW.job_id)d JOIN gewerkora_v2.case_tasks t ON t.id=d.task_id WHERE d.active AND d.prerequisite_id=NEW.id AND t.done_at IS NOT NULL) THEN RAISE EXCEPTION 'Reopen dependent task first';END IF;
 END IF;
 RETURN NEW;
END $fn$;
CREATE TRIGGER gw_task_dependency_guard BEFORE UPDATE OF done_at ON gewerkora_v2.case_tasks FOR EACH ROW EXECUTE FUNCTION gewerkora_erp.task_dependency_guard();
CREATE FUNCTION gewerkora_erp.task_dependency_read(p_job uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL OR NOT EXISTS(SELECT 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct')) THEN RAISE EXCEPTION 'Case required';END IF; RETURN gewerkora_erp.task_dependency_read_record(p_job);END $fn$;
CREATE FUNCTION gewerkora_erp.task_dependency_write(p_job uuid,p_task uuid,p_prerequisite uuid,p_expected text,p_active boolean,p_reason text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF; RETURN gewerkora_erp.task_dependency_write_record(p_job,p_task,p_prerequisite,p_expected,p_active,p_reason,auth.uid());END $fn$;
CREATE FUNCTION public.gw_erp_task_dependency_read(p_job uuid) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.task_dependency_read(p_job) $fn$;
CREATE FUNCTION public.gw_erp_task_dependency_write(p_job uuid,p_task uuid,p_prerequisite uuid,p_expected text,p_active boolean,p_reason text) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.task_dependency_write(p_job,p_task,p_prerequisite,p_expected,p_active,p_reason) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.task_dependencies(uuid),gewerkora_erp.task_dependency_read_record(uuid),gewerkora_erp.task_dependency_write_record(uuid,uuid,uuid,text,boolean,text,uuid),gewerkora_erp.task_dependency_guard(),gewerkora_erp.task_dependency_read(uuid),gewerkora_erp.task_dependency_write(uuid,uuid,uuid,text,boolean,text),public.gw_erp_task_dependency_read(uuid),public.gw_erp_task_dependency_write(uuid,uuid,uuid,text,boolean,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.task_dependency_read(uuid),gewerkora_erp.task_dependency_write(uuid,uuid,uuid,text,boolean,text),public.gw_erp_task_dependency_read(uuid),public.gw_erp_task_dependency_write(uuid,uuid,uuid,text,boolean,text) TO authenticated;
