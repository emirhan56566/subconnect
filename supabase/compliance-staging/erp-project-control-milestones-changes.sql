-- Internal project control: versioned milestones, changes and deviations.
-- No contractual acceptance, payment, document release or process completion.
CREATE TABLE gewerkora_erp.project_control_events(
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 entry_id uuid NOT NULL,job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),
 kind text NOT NULL CHECK(kind IN ('milestone','change','deviation')),
 state text NOT NULL CHECK(state IN ('open','review','resolved','withdrawn')),
 title text NOT NULL CHECK(length(btrim(title)) BETWEEN 1 AND 160),
 due_on date, note text NOT NULL CHECK(length(btrim(note)) BETWEEN 3 AND 1500),
 evidence text NOT NULL DEFAULT '' CHECK(length(evidence)<=1000),
 actor_id uuid NOT NULL,created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX project_control_events_latest ON gewerkora_erp.project_control_events(job_id,entry_id,id DESC);
ALTER TABLE gewerkora_erp.project_control_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.project_control_events FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION gewerkora_erp.project_control_read_record(p_job uuid) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
WITH latest AS MATERIALIZED(SELECT DISTINCT ON(entry_id) * FROM gewerkora_erp.project_control_events WHERE job_id=p_job ORDER BY entry_id,id DESC)
SELECT jsonb_build_object('internal_only',true,'job_id',p_job,'pilot_locked',gewerkora_erp.is_pilot_case(p_job),'total',(SELECT count(*) FROM latest),
 'open',(SELECT count(*) FROM latest WHERE state IN ('open','review')),
 'overdue',(SELECT count(*) FROM latest WHERE state IN ('open','review') AND due_on<(now() AT TIME ZONE 'Europe/Berlin')::date),
 'rows',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC,x.entry_id),'[]') FROM (SELECT l.id::text revision,l.entry_id,l.kind,l.state,l.title,l.due_on,l.note,l.evidence,l.created_at,(SELECT count(*) FROM gewerkora_erp.project_control_events e WHERE e.job_id=p_job AND e.entry_id=l.entry_id) versions FROM latest l ORDER BY l.created_at DESC LIMIT 100)x))
$fn$;
CREATE FUNCTION gewerkora_erp.project_control_write_record(p_job uuid,p_entry uuid,p_expected text,p_data jsonb,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE old gewerkora_erp.project_control_events%rowtype; entry uuid:=coalesce(p_entry,gen_random_uuid());r bigint;k text;st text;title text;note text;ev text;due date;
BEGIN
 IF p_actor IS NULL OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR length(p_data::text)>10000 OR p_data->>'confirmed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Confirmation required';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;
 IF NOT FOUND OR gewerkora_erp.is_pilot_case(p_job) THEN RAISE EXCEPTION 'Test case required';END IF;
 IF EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active') THEN RAISE EXCEPTION 'Case is archived';END IF;
 SELECT * INTO old FROM gewerkora_erp.project_control_events WHERE job_id=p_job AND entry_id=entry ORDER BY id DESC LIMIT 1;
 IF p_entry IS NOT NULL AND old.id IS NULL THEN RAISE EXCEPTION 'Entry unavailable';END IF;
 IF coalesce(old.id::text,'0') IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Project entry changed';END IF;
 k:=p_data->>'kind';st:=p_data->>'state';title:=btrim(coalesce(p_data->>'title',''));note:=btrim(coalesce(p_data->>'note',''));ev:=btrim(coalesce(p_data->>'evidence',''));due:=nullif(p_data->>'due_on','')::date;
 IF coalesce(k,'') NOT IN ('milestone','change','deviation') OR coalesce(st,'') NOT IN ('open','review','resolved','withdrawn') OR length(title) NOT BETWEEN 1 AND 160 OR length(note) NOT BETWEEN 3 AND 1500 OR length(ev)>1000 THEN RAISE EXCEPTION 'Invalid project entry';END IF;
 IF k='milestone' AND due IS NULL THEN RAISE EXCEPTION 'Milestone requires date';END IF;
 IF st IN ('resolved','withdrawn') AND length(ev)<3 THEN RAISE EXCEPTION 'Resolution evidence required';END IF;
 IF old.id IS NOT NULL AND old.kind<>k THEN RAISE EXCEPTION 'Entry kind cannot change';END IF;
 IF old.id IS NULL AND (SELECT count(DISTINCT entry_id) FROM gewerkora_erp.project_control_events WHERE job_id=p_job)>=100 THEN RAISE EXCEPTION 'Project register limit';END IF;
 INSERT INTO gewerkora_erp.project_control_events(entry_id,job_id,kind,state,title,due_on,note,evidence,actor_id) VALUES(entry,p_job,k,st,title,due,note,ev,p_actor) RETURNING id INTO r;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.project_control.'||k,p_job);
 RETURN jsonb_build_object('recorded',true,'external_action',false,'entry_id',entry,'revision',r::text);
END $fn$;
CREATE FUNCTION gewerkora_erp.project_control_read(p_job uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL OR NOT EXISTS(SELECT 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct')) THEN RAISE EXCEPTION 'Case required';END IF; RETURN gewerkora_erp.project_control_read_record(p_job);END $fn$;
CREATE FUNCTION gewerkora_erp.project_control_write(p_job uuid,p_entry uuid,p_expected text,p_data jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF; RETURN gewerkora_erp.project_control_write_record(p_job,p_entry,p_expected,p_data,auth.uid());END $fn$;
CREATE FUNCTION public.gw_erp_project_control_read(p_job uuid) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.project_control_read(p_job) $fn$;
CREATE FUNCTION public.gw_erp_project_control_write(p_job uuid,p_entry uuid,p_expected text,p_data jsonb) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.project_control_write(p_job,p_entry,p_expected,p_data) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.project_control_read_record(uuid),gewerkora_erp.project_control_write_record(uuid,uuid,text,jsonb,uuid),gewerkora_erp.project_control_read(uuid),gewerkora_erp.project_control_write(uuid,uuid,text,jsonb),public.gw_erp_project_control_read(uuid),public.gw_erp_project_control_write(uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.project_control_read(uuid),gewerkora_erp.project_control_write(uuid,uuid,text,jsonb),public.gw_erp_project_control_read(uuid),public.gw_erp_project_control_write(uuid,uuid,text,jsonb) TO authenticated;
