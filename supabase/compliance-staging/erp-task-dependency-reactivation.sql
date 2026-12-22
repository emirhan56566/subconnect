CREATE OR REPLACE FUNCTION gewerkora_erp.task_dependency_read_record(p_job uuid) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT jsonb_build_object('internal_only',true,'job_id',p_job,'pilot_locked',gewerkora_erp.is_pilot_case(p_job),
 'rows',coalesce(jsonb_agg(to_jsonb(x)),'[]')) FROM (
 SELECT d.*,t.title task_title,p.title prerequisite_title,p.done_at prerequisite_done,t.done_at task_done FROM gewerkora_erp.task_dependencies(p_job)d
 JOIN gewerkora_v2.case_tasks t ON t.id=d.task_id AND t.job_id=p_job
 JOIN gewerkora_v2.case_tasks p ON p.id=d.prerequisite_id AND p.job_id=p_job
 ORDER BY d.active DESC,t.title,p.title LIMIT 400)x
$fn$;
