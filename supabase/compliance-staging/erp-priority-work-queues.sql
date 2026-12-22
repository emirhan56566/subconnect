-- Owner-only, read-only work queues and reference matching. No external actions.
CREATE OR REPLACE FUNCTION gewerkora_erp.priority_work_record(p_mode text,p_query text,p_cents bigint)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
DECLARE day date:=(now() AT TIME ZONE 'Europe/Berlin')::date; q text:=btrim(coalesce(p_query,'')); result jsonb;
BEGIN
 IF p_mode IS NULL OR p_mode NOT IN ('summary','mail','bank') OR length(q)>500 THEN RAISE EXCEPTION 'Invalid priority query';END IF;
 IF p_mode='summary' THEN
  WITH active AS MATERIALIZED (
   SELECT j.id,j.title,coalesce((SELECT code FROM gewerkora_erp.case_numbers n WHERE n.job_id=j.id AND kind='order'),(SELECT code FROM gewerkora_erp.case_numbers n WHERE n.job_id=j.id AND kind='inquiry'),'') ref
   FROM gewerkora_v2.jobs j LEFT JOIN gewerkora_erp.case_list_disposition d ON d.job_id=j.id
   WHERE j.kind IN ('request','sos','direct') AND coalesce(d.state,'active')='active'
  ), last_comm AS (
   SELECT DISTINCT ON (e.candidate_id) e.job_id,e.candidate_id,e.payload,e.kind
   FROM gewerkora_erp.candidate_case_events e JOIN active a ON a.id=e.job_id
   WHERE e.kind IN ('incoming','outgoing','phone','status') AND e.payload ? 'status'
   ORDER BY e.candidate_id,e.id DESC
  ), contact_due AS (
   SELECT l.job_id,l.candidate_id,coalesce(nullif(l.payload->>'due','')::date,(l.payload->>'date')::date+5) due
   FROM last_comm l WHERE l.kind IN ('outgoing','phone') AND l.payload->>'status' IN ('sent','waiting')
  ), cert AS (
   SELECT DISTINCT ON (entry_id) entry_id,master_id,payload FROM gewerkora_erp.partner_master_entries
   WHERE kind='certificate' ORDER BY entry_id,id DESC
  ), invoices AS (
   SELECT a.id job_id,a.ref,d.document_number,i.due_on,d.gross_cents-coalesce((SELECT sum(p.cents) FROM gewerkora_erp.payment_entries p WHERE p.document_id=d.id),0) open_cents
   FROM gewerkora_erp.case_invoices i JOIN active a ON a.id=i.job_id JOIN gewerkora_billing.test_documents d ON d.id=i.document_id
   WHERE d.kind='invoice' AND d.currency='EUR' AND NOT gewerkora_erp.is_pilot_case(a.id)
   AND NOT EXISTS(SELECT 1 FROM gewerkora_billing.test_documents x WHERE x.kind='cancellation' AND x.original_id=d.id)
  ), queue AS (
   SELECT 'reminder'::text kind,a.id job_id,c.id candidate_id,NULL::uuid master_id,a.ref,c.name label,x.due due,NULL::numeric cents
   FROM contact_due x JOIN active a ON a.id=x.job_id JOIN gewerkora_v2.case_candidates c ON c.id=x.candidate_id AND c.job_id=a.id
   WHERE x.due<=day
   UNION ALL
   SELECT 'certificate',NULL,NULL,m.id,'',m.name||' · '||coalesce(c.payload->>'name','Nachweis'),(c.payload->>'expires_on')::date,NULL
   FROM cert c JOIN gewerkora_erp.partner_master m ON m.id=c.master_id WHERE c.payload->>'status'<>'withdrawn' AND (c.payload->>'expires_on')::date<=day+30
   UNION ALL
   SELECT 'duplicate',NULL,NULL,m.id,'',m.name,NULL,NULL
   FROM gewerkora_erp.partner_master m WHERE EXISTS(SELECT 1 FROM gewerkora_erp.partner_master b WHERE b.id<>m.id AND (b.name_key=m.name_key OR (m.web_key<>'' AND b.web_key=m.web_key)))
   UNION ALL
   SELECT 'file',a.id,f.candidate_id,NULL,a.ref,f.filename,NULL,NULL
   FROM gewerkora_erp.case_file_archive f JOIN active a ON a.id=f.job_id
   WHERE coalesce((SELECT e.kind FROM gewerkora_erp.case_file_events e WHERE e.file_id=f.id ORDER BY e.id DESC LIMIT 1),'stored')='stored'
   UNION ALL
   SELECT 'receivable',i.job_id,NULL,NULL,i.ref,i.document_number,i.due_on,i.open_cents FROM invoices i WHERE i.open_cents>0
  )
  SELECT jsonb_build_object('counts',coalesce((SELECT jsonb_object_agg(kind,n) FROM (SELECT kind,count(*) n FROM queue GROUP BY kind) c),'{}'::jsonb),
   'rows',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.kind,x.due NULLS LAST,x.label) FROM (SELECT * FROM (SELECT queue.*,row_number() OVER(PARTITION BY kind ORDER BY due NULLS LAST,label,job_id,master_id) rn FROM queue) numbered WHERE rn<=40)x),'[]'::jsonb))
  INTO result;
 ELSIF p_mode='mail' THEN
  IF length(q)<3 THEN RAISE EXCEPTION 'Reference required';END IF;
  -- Match complete case numbers only; no fuzzy guess or automatic attachment.
  SELECT jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb)) INTO result
  FROM (SELECT DISTINCT j.id job_id,j.title,n.code ref FROM gewerkora_erp.case_numbers n JOIN gewerkora_v2.jobs j ON j.id=n.job_id
  LEFT JOIN gewerkora_erp.case_list_disposition d ON d.job_id=j.id
  WHERE j.kind IN ('request','sos','direct') AND coalesce(d.state,'active')='active'
   AND strpos(' '||regexp_replace(upper(q),'[^A-Z0-9]+',' ','g')||' ',' '||regexp_replace(upper(n.code),'[^A-Z0-9]+',' ','g')||' ')>0
  ORDER BY n.code LIMIT 41)x;
 ELSE
  IF length(q)<3 OR p_cents IS NULL OR p_cents<=0 OR p_cents>100000000000 THEN RAISE EXCEPTION 'Reference and positive amount required';END IF;
  SELECT jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb)) INTO result
  FROM (SELECT i.job_id,d.document_number ref,d.gross_cents-coalesce((SELECT sum(p.cents) FROM gewerkora_erp.payment_entries p WHERE p.document_id=d.id),0) open_cents
   FROM gewerkora_erp.case_invoices i JOIN gewerkora_billing.test_documents d ON d.id=i.document_id
   JOIN gewerkora_v2.jobs j ON j.id=i.job_id LEFT JOIN gewerkora_erp.case_list_disposition a ON a.job_id=i.job_id
   WHERE d.kind='invoice' AND d.currency='EUR' AND j.kind IN ('request','sos','direct') AND coalesce(a.state,'active')='active'
    AND NOT gewerkora_erp.is_pilot_case(i.job_id) AND NOT EXISTS(SELECT 1 FROM gewerkora_billing.test_documents x WHERE x.original_id=d.id AND x.kind='cancellation')
    AND strpos(' '||regexp_replace(upper(q),'[^A-Z0-9]+',' ','g')||' ',' '||regexp_replace(upper(d.document_number),'[^A-Z0-9]+',' ','g')||' ')>0
    AND d.gross_cents-coalesce((SELECT sum(p.cents) FROM gewerkora_erp.payment_entries p WHERE p.document_id=d.id),0)=p_cents
   ORDER BY d.document_number LIMIT 41)x;
 END IF;
 RETURN result||jsonb_build_object('mode',p_mode,'read_only',true,'external_action',false,'test_finance_only',true,'as_of',day);
END $fn$;
CREATE OR REPLACE FUNCTION gewerkora_erp.priority_work_read(p_mode text,p_query text,p_cents bigint)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;
 RETURN gewerkora_erp.priority_work_record(p_mode,p_query,p_cents);
END $fn$;
CREATE OR REPLACE FUNCTION public.gw_erp_priority_work_read(p_mode text,p_query text,p_cents bigint)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $fn$
 SELECT gewerkora_erp.priority_work_read(p_mode,p_query,p_cents)
$fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.priority_work_record(text,text,bigint),gewerkora_erp.priority_work_read(text,text,bigint),public.gw_erp_priority_work_read(text,text,bigint) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.priority_work_read(text,text,bigint),public.gw_erp_priority_work_read(text,text,bigint) TO authenticated;
