CREATE FUNCTION gewerkora_erp.budget_calendar(p_month date) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); m date:=date_trunc('month',p_month)::date;
BEGIN
 IF auth.uid() IS NULL OR p_month IS NULL OR p_month<'2000-01-01'::date OR p_month>'2100-12-31'::date THEN RAISE EXCEPTION 'Invalid calendar request';END IF;
 RETURN (WITH current_budget AS (SELECT DISTINCT ON(job_id) job_id,payload FROM gewerkora_erp.customer_budget_versions ORDER BY job_id,id DESC),
 events AS (SELECT j.id job_id,j.title||' · '||v.label title,v.day::date due_on,'budget_timing' kind FROM current_budget b JOIN gewerkora_v2.jobs j ON j.id=b.job_id CROSS JOIN LATERAL (VALUES ('Gewünschter Beginn',nullif(b.payload->>'start','')),('Gewünschtes Ende',nullif(b.payload->>'end','')),('Angebotsfrist',nullif(b.payload->>'offer_due','')),('Spätester Beginn',nullif(b.payload->>'latest_start','')))v(label,day) WHERE v.day IS NOT NULL AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition a WHERE a.job_id=j.id AND a.state<>'active')
 UNION ALL SELECT j.id,j.title||' · '||v.label,v.day,'agreed_timing' FROM gewerkora_erp.process_schedules s JOIN gewerkora_v2.jobs j ON j.id=s.job_id CROSS JOIN LATERAL(VALUES ('Vereinbarter Beginn',s.start_on),('Vereinbartes Ende',s.end_on))v(label,day) WHERE v.day IS NOT NULL AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition a WHERE a.job_id=j.id AND a.state<>'active')),
 rows AS (SELECT * FROM events WHERE due_on>=m AND due_on<(m+interval '1 month')::date ORDER BY due_on,job_id,title LIMIT 200)
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.due_on,x.job_id,x.title),'[]') FROM rows x);
END $fn$;
CREATE FUNCTION public.gw_erp_budget_calendar(p_month date) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.budget_calendar(p_month) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.budget_calendar(date),public.gw_erp_budget_calendar(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.budget_calendar(date),public.gw_erp_budget_calendar(date) TO authenticated;