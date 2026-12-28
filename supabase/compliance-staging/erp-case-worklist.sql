CREATE TABLE gewerkora_erp.case_list_disposition (
 job_id uuid PRIMARY KEY REFERENCES gewerkora_v2.jobs(id),
 state text NOT NULL CHECK(state IN ('active','archived','trash')),
 reason text NOT NULL CHECK(length(btrim(reason)) BETWEEN 3 AND 500),
 actor_id uuid NOT NULL, updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE gewerkora_erp.case_list_disposition ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.case_list_disposition FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION gewerkora_erp.case_list_can_trash(p_job uuid) RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT EXISTS(SELECT 1 FROM gewerkora_v2.jobs j WHERE j.id=p_job AND j.kind IN ('request','sos','direct') AND j.status='pending' AND NOT gewerkora_erp.is_pilot_case(j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_v2.offers o WHERE o.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_v2.awards a WHERE a.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_v2.commissions c WHERE c.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_invoices i WHERE i.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.order_doc_versions d WHERE d.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.order_closure_reviews c WHERE c.job_id=j.id)
 AND NOT EXISTS(SELECT 1 FROM gewerkora_v2.case_tasks t WHERE t.job_id=j.id AND t.done_at IS NULL))
$fn$;
CREATE FUNCTION gewerkora_erp.case_list_dispose_record(p_job uuid,p_action text,p_reason text,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE old_state text; new_state text;
BEGIN
 IF p_actor IS NULL OR p_action NOT IN ('archive','trash','restore') OR length(btrim(coalesce(p_reason,''))) NOT BETWEEN 3 AND 500 THEN RAISE EXCEPTION 'Invalid disposition';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Case required';END IF;
 SELECT state INTO old_state FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job;
 old_state:=coalesce(old_state,'active');
 IF p_action='trash' AND NOT gewerkora_erp.case_list_can_trash(p_job) THEN RAISE EXCEPTION 'Case must be archived';END IF;
 IF p_action='restore' AND old_state='active' THEN RAISE EXCEPTION 'Case already active';END IF;
 new_state:=CASE p_action WHEN 'archive' THEN 'archived' WHEN 'trash' THEN 'trash' ELSE 'active' END;
 INSERT INTO gewerkora_erp.case_list_disposition(job_id,state,reason,actor_id) VALUES(p_job,new_state,btrim(p_reason),p_actor)
 ON CONFLICT(job_id) DO UPDATE SET state=excluded.state,reason=excluded.reason,actor_id=excluded.actor_id,updated_at=now();
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.case_list.'||p_action,p_job);
 RETURN jsonb_build_object('recorded',true,'state',new_state,'external_action',false,'hard_deleted',false);
END $fn$;
CREATE FUNCTION gewerkora_erp.case_list_dispose(p_job uuid,p_action text,p_reason text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF; RETURN gewerkora_erp.case_list_dispose_record(p_job,p_action,p_reason,auth.uid());END $fn$;
CREATE FUNCTION gewerkora_erp.case_worklist_record(p_scope text,p_filter text,p_query text,p_page int) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
DECLARE q text:=lower(left(coalesce(p_query,''),100)); today date:=(now() AT TIME ZONE 'Europe/Berlin')::date; p int:=greatest(1,least(10000,coalesce(p_page,1)));
BEGIN
 IF p_scope NOT IN ('orders','inquiries','converted') OR p_filter NOT IN ('all','active','done','due','overdue','new','sos','red','yellow','green','grey','archived','trash') THEN RAISE EXCEPTION 'Invalid filter';END IF;
 RETURN (WITH base AS MATERIALIZED (
 SELECT j.id,j.title,j.kind,j.sector,j.region,j.status,j.budget_cents,j.fee_bps,j.created_at,gewerkora_erp.case_number_info(j.id) numbers,gewerkora_erp.is_pilot_case(j.id) pilot,coalesce(w.stage,'new') stage,coalesce(w.priority,CASE WHEN j.kind='sos' THEN 'urgent' ELSE 'normal' END) priority,w.next_action,w.followup_on,coalesce(rc.contact_name,'') customer_name,coalesce(a.state,'active') disposition,
 (SELECT count(*) FROM gewerkora_v2.case_tasks t WHERE t.job_id=j.id AND t.done_at IS NULL) open_tasks,
 (SELECT count(*) FROM gewerkora_v2.case_tasks t WHERE t.job_id=j.id AND t.done_at IS NULL AND t.due_on<=today) due_tasks,
 (SELECT count(*) FROM gewerkora_v2.case_tasks t WHERE t.job_id=j.id AND t.done_at IS NULL AND t.due_on<today) overdue_tasks,
 gewerkora_erp.process_state(j.id) process,gewerkora_erp.case_list_can_trash(j.id) can_trash
 FROM gewerkora_v2.jobs j LEFT JOIN gewerkora_v2.case_work w ON w.job_id=j.id LEFT JOIN gewerkora_v2.request_contacts rc ON rc.job_id=j.id LEFT JOIN gewerkora_erp.case_list_disposition a ON a.job_id=j.id
 WHERE j.kind IN ('request','sos','direct') AND ((p_scope='inquiries' AND gewerkora_erp.case_number_info(j.id)->>'order_number' IS NULL) OR (p_scope IN ('orders','converted') AND gewerkora_erp.case_number_info(j.id)->>'order_number' IS NOT NULL))
 AND (q='' OR position(q IN lower(j.title||' '||j.region||' '||j.sector))>0 OR position(q IN lower(gewerkora_erp.case_number_info(j.id)::text))>0 OR position(q IN lower(coalesce(rc.contact_name,'')||' '||coalesce(rc.contact_email,'')))>0)
 ), classified AS (
 SELECT b.*,coalesce((process->>'closed')::boolean,false) closed,
 CASE WHEN disposition<>'active' THEN 'grey' WHEN coalesce((process->>'closed')::boolean,false) THEN 'green' WHEN status='disputed' OR due_tasks>0 OR followup_on<=today OR priority='urgent' THEN 'red' WHEN status IN ('rejected','expired') THEN 'grey' ELSE 'yellow' END traffic,
 CASE WHEN disposition='trash' THEN 'trash' WHEN disposition='archived' THEN 'archived' WHEN coalesce((process->>'closed')::boolean,false) THEN 'done' WHEN status IN ('rejected','expired') THEN 'ended' ELSE 'active' END workflow_status
 FROM base b
 ), matched AS (SELECT * FROM classified WHERE CASE WHEN p_filter IN ('archived','trash') THEN disposition=p_filter ELSE disposition='active' AND (p_filter='all' OR p_filter=traffic OR p_filter='active' AND workflow_status='active' OR p_filter='done' AND closed OR p_filter='overdue' AND NOT closed AND (overdue_tasks>0 OR followup_on<today) OR p_filter='due' AND NOT closed AND (due_tasks>0 OR followup_on<=today) OR p_filter='sos' AND kind='sos' OR p_filter='new' AND stage='new' AND status='pending') END),
 page_rows AS (SELECT * FROM matched ORDER BY CASE traffic WHEN 'red' THEN 0 WHEN 'yellow' THEN 1 WHEN 'green' THEN 2 ELSE 3 END, due_tasks DESC,followup_on NULLS LAST,created_at DESC,id LIMIT 40 OFFSET (p-1)*40)
 SELECT jsonb_build_object('total',(SELECT count(*) FROM matched),'page',p,'traffic_counts',(SELECT jsonb_build_object('all',count(*) FILTER(WHERE disposition='active'),'active',count(*) FILTER(WHERE workflow_status='active'),'done',count(*) FILTER(WHERE workflow_status='done'),'overdue',count(*) FILTER(WHERE workflow_status='active' AND (overdue_tasks>0 OR followup_on<today)),'archived',count(*) FILTER(WHERE disposition='archived'),'trash',count(*) FILTER(WHERE disposition='trash')) FROM classified),'items',coalesce((SELECT jsonb_agg(to_jsonb(x)) FROM page_rows x),'[]')));
END $fn$;
CREATE FUNCTION gewerkora_erp.case_worklist(p_scope text,p_filter text,p_query text,p_page int) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF; RETURN gewerkora_erp.case_worklist_record(p_scope,p_filter,p_query,p_page);END $fn$;
CREATE FUNCTION public.gw_erp_case_worklist(p_scope text,p_filter text,p_query text,p_page int) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.case_worklist(p_scope,p_filter,p_query,p_page) $fn$;
CREATE FUNCTION public.gw_erp_case_list_dispose(p_job uuid,p_action text,p_reason text) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.case_list_dispose(p_job,p_action,p_reason) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.case_list_can_trash(uuid),gewerkora_erp.case_list_dispose_record(uuid,text,text,uuid),gewerkora_erp.case_worklist_record(text,text,text,int),gewerkora_erp.case_list_dispose(uuid,text,text),gewerkora_erp.case_worklist(text,text,text,int),public.gw_erp_case_worklist(text,text,text,int),public.gw_erp_case_list_dispose(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.case_list_dispose(uuid,text,text),gewerkora_erp.case_worklist(text,text,text,int),public.gw_erp_case_worklist(text,text,text,int),public.gw_erp_case_list_dispose(uuid,text,text) TO authenticated;
