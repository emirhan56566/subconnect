-- Central document metadata register. File contents remain protected by existing case RPCs.
CREATE OR REPLACE FUNCTION gewerkora_erp.document_center_record(p_kind text,p_query text,p_page integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
DECLARE q text:=lower(btrim(coalesce(p_query,''))); pn int:=greatest(1,least(coalesce(p_page,1),10000)); result jsonb;
BEGIN
 IF p_kind IS NULL OR p_kind NOT IN ('all','draft','file','internal','invoice','pending') OR length(q)>200 THEN RAISE EXCEPTION 'Invalid document query';END IF;
 WITH active AS MATERIALIZED (
  SELECT j.id,j.title,coalesce((SELECT code FROM gewerkora_erp.case_numbers n WHERE n.job_id=j.id AND kind='order'),(SELECT code FROM gewerkora_erp.case_numbers n WHERE n.job_id=j.id AND kind='inquiry'),'') ref
  FROM gewerkora_v2.jobs j LEFT JOIN gewerkora_erp.case_list_disposition d ON d.job_id=j.id
  WHERE j.kind IN ('request','sos','direct') AND coalesce(d.state,'active')='active'
 ), latest AS (
  SELECT DISTINCT ON (v.document_id) v.document_id,v.job_id,v.kind,v.title,v.state,v.created_at,v.id
  FROM gewerkora_erp.order_doc_versions v JOIN active a ON a.id=v.job_id ORDER BY v.document_id,v.id DESC
 ), docs AS MATERIALIZED (
  SELECT 'draft'::text kind,v.document_id id,v.job_id,v.title label,v.kind category,v.state,v.created_at,''::text party
  FROM latest v WHERE v.state<>'deleted'
  UNION ALL
  SELECT 'file',f.id,f.job_id,f.filename,f.category,coalesce(e.kind,'stored'),f.created_at,coalesce(c.name,'')
  FROM gewerkora_erp.case_file_archive f JOIN active a ON a.id=f.job_id
  LEFT JOIN gewerkora_v2.case_candidates c ON c.id=f.candidate_id AND c.job_id=f.job_id
  LEFT JOIN LATERAL (SELECT kind FROM gewerkora_erp.case_file_events WHERE file_id=f.id ORDER BY id DESC LIMIT 1)e ON true
  UNION ALL
  SELECT 'internal',d.id,d.job_id,d.title,d.category,'registered',d.created_at,''
  FROM gewerkora_erp.documents d JOIN active a ON a.id=d.job_id
  UNION ALL
  SELECT 'invoice',d.id,i.job_id,d.document_number,'invoice',CASE WHEN EXISTS(SELECT 1 FROM gewerkora_billing.test_documents x WHERE x.kind='cancellation' AND x.original_id=d.id) THEN 'cancelled' ELSE 'test_invoice' END,d.created_at,''
  FROM gewerkora_erp.case_invoices i JOIN active a ON a.id=i.job_id JOIN gewerkora_billing.test_documents d ON d.id=i.document_id WHERE d.kind='invoice' AND NOT gewerkora_erp.is_pilot_case(i.job_id)
 ), enriched AS MATERIALIZED (
  SELECT d.*,a.ref,a.title case_title FROM docs d JOIN active a ON a.id=d.job_id
  WHERE q='' OR strpos(lower(concat_ws(' ',d.label,d.category,d.party,a.ref,a.title)),q)>0
 ), filtered AS MATERIALIZED (
  SELECT * FROM enriched WHERE p_kind='all' OR kind=p_kind OR (p_kind='pending' AND ((kind='draft' AND state='draft') OR (kind='file' AND state='stored')))
 )
 SELECT jsonb_build_object('total',(SELECT count(*) FROM filtered),'page',pn,'counts',jsonb_build_object('all',(SELECT count(*) FROM enriched),'draft',(SELECT count(*) FROM enriched WHERE kind='draft'),'file',(SELECT count(*) FROM enriched WHERE kind='file'),'internal',(SELECT count(*) FROM enriched WHERE kind='internal'),'invoice',(SELECT count(*) FROM enriched WHERE kind='invoice'),'pending',(SELECT count(*) FROM enriched WHERE (kind='draft' AND state='draft') OR (kind='file' AND state='stored'))),
 'rows',coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC,x.kind,x.id) FROM (SELECT * FROM filtered ORDER BY created_at DESC,kind,id LIMIT 40 OFFSET (pn-1)*40)x),'[]'::jsonb))
 INTO result;
 RETURN result||jsonb_build_object('read_only',true,'external_action',false,'test_finance_only',true);
END $fn$;
CREATE OR REPLACE FUNCTION gewerkora_erp.document_center_read(p_kind text,p_query text,p_page integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF; RETURN gewerkora_erp.document_center_record(p_kind,p_query,p_page);END $fn$;
CREATE OR REPLACE FUNCTION public.gw_erp_document_center_read(p_kind text,p_query text,p_page integer)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $fn$
 SELECT gewerkora_erp.document_center_read(p_kind,p_query,p_page)
$fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.document_center_record(text,text,integer),gewerkora_erp.document_center_read(text,text,integer),public.gw_erp_document_center_read(text,text,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.document_center_read(text,text,integer),public.gw_erp_document_center_read(text,text,integer) TO authenticated;
