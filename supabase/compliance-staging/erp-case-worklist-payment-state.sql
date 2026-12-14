CREATE OR REPLACE FUNCTION gewerkora_erp.case_worklist_record(p_scope text, p_filter text, p_query text, p_page integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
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
 SELECT b.*,coalesce((process->>'closed')::boolean,false) closed,(SELECT coalesce(sum(e.cents),0)::text FROM gewerkora_erp.payment_entries e WHERE e.document_id=(b.process->'invoice'->>'id')::uuid) paid_cents,
 CASE WHEN disposition<>'active' THEN 'grey' WHEN coalesce((process->>'closed')::boolean,false) THEN 'green' WHEN status='disputed' OR due_tasks>0 OR followup_on<=today OR priority='urgent' THEN 'red' WHEN status IN ('rejected','expired') THEN 'grey' ELSE 'yellow' END traffic,
 CASE WHEN disposition='trash' THEN 'trash' WHEN disposition='archived' THEN 'archived' WHEN coalesce((process->>'closed')::boolean,false) THEN 'done' WHEN status IN ('rejected','expired') THEN 'ended' ELSE 'active' END workflow_status
 FROM base b
 ), matched AS (SELECT * FROM classified WHERE CASE WHEN p_filter IN ('archived','trash') THEN disposition=p_filter ELSE disposition='active' AND (p_filter='all' OR p_filter=traffic OR p_filter='active' AND workflow_status='active' OR p_filter='done' AND closed OR p_filter='overdue' AND NOT closed AND (overdue_tasks>0 OR followup_on<today) OR p_filter='due' AND NOT closed AND (due_tasks>0 OR followup_on<=today) OR p_filter='sos' AND kind='sos' OR p_filter='new' AND stage='new' AND status='pending') END),
 page_rows AS (SELECT * FROM matched ORDER BY CASE traffic WHEN 'red' THEN 0 WHEN 'yellow' THEN 1 WHEN 'green' THEN 2 ELSE 3 END, due_tasks DESC,followup_on NULLS LAST,created_at DESC,id LIMIT 40 OFFSET (p-1)*40)
 SELECT jsonb_build_object('total',(SELECT count(*) FROM matched),'page',p,'traffic_counts',(SELECT jsonb_build_object('all',count(*) FILTER(WHERE disposition='active'),'active',count(*) FILTER(WHERE workflow_status='active'),'done',count(*) FILTER(WHERE workflow_status='done'),'overdue',count(*) FILTER(WHERE workflow_status='active' AND (overdue_tasks>0 OR followup_on<today)),'archived',count(*) FILTER(WHERE disposition='archived'),'trash',count(*) FILTER(WHERE disposition='trash')) FROM classified),'items',coalesce((SELECT jsonb_agg(to_jsonb(x)) FROM page_rows x),'[]')));
END $function$;
