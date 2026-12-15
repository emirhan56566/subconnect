-- Read-only batch reconciliation for simulated EUR credits, never an actual bank import.
CREATE FUNCTION gewerkora_erp.bank_batch_preview_record(p_rows jsonb) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
DECLARE result jsonb;
BEGIN
 IF jsonb_typeof(p_rows) IS DISTINCT FROM 'array' OR jsonb_array_length(p_rows) NOT BETWEEN 1 AND 100 OR length(p_rows::text)>100000 THEN RAISE EXCEPTION 'Invalid test payment batch';END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_rows) x WHERE jsonb_typeof(x) IS DISTINCT FROM 'object' OR jsonb_typeof(x->'reference') IS DISTINCT FROM 'string' OR length(btrim(x->>'reference')) NOT BETWEEN 3 AND 500 OR jsonb_typeof(x->'cents') IS DISTINCT FROM 'number' OR coalesce(x->>'cents','') !~ '^[0-9]{1,12}$' OR (x->>'cents')::numeric NOT BETWEEN 1 AND 100000000000) THEN RAISE EXCEPTION 'Invalid test payment row';END IF;
 WITH input AS MATERIALIZED (
 SELECT ordinality::int row_no,btrim(x->>'reference') reference,(x->>'cents')::bigint cents FROM jsonb_array_elements(p_rows) WITH ORDINALITY AS i(x,ordinality)
 ), invoices AS MATERIALIZED (
 SELECT i.job_id,d.id document_id,d.document_number ref,d.gross_cents-coalesce((SELECT sum(p.cents) FROM gewerkora_erp.payment_entries p WHERE p.document_id=d.id),0) open_cents
 FROM gewerkora_erp.case_invoices i JOIN gewerkora_billing.test_documents d ON d.id=i.document_id JOIN gewerkora_v2.jobs j ON j.id=i.job_id LEFT JOIN gewerkora_erp.case_list_disposition a ON a.job_id=i.job_id
 WHERE d.kind='invoice' AND d.currency='EUR' AND j.kind IN ('request','sos','direct') AND coalesce(a.state,'active')='active'
 AND NOT gewerkora_erp.is_pilot_case(i.job_id) AND NOT EXISTS(SELECT 1 FROM gewerkora_billing.test_documents x WHERE x.original_id=d.id AND x.kind='cancellation')
 ), candidates AS MATERIALIZED (
 SELECT p.row_no,i.* FROM input p JOIN invoices i ON strpos(' '||regexp_replace(upper(p.reference),'[^A-Z0-9]+',' ','g')||' ',' '||regexp_replace(upper(i.ref),'[^A-Z0-9]+',' ','g')||' ')>0
 ), stats AS (
 SELECT p.*, (SELECT count(*) FROM candidates c WHERE c.row_no=p.row_no) n,
 (SELECT count(*) FROM input q WHERE q.row_no<>p.row_no AND q.cents=p.cents AND lower(q.reference)=lower(p.reference)) duplicates,
 (SELECT coalesce(jsonb_agg(to_jsonb(c) ORDER BY c.ref),'[]') FROM (SELECT job_id,document_id,ref,open_cents FROM candidates c WHERE c.row_no=p.row_no ORDER BY c.ref LIMIT 20)c) matches
 FROM input p
 ), evaluated AS (
 SELECT s.*,CASE
 WHEN duplicates>0 THEN 'duplicate_input'
 WHEN n=0 THEN 'unmatched'
 WHEN n>1 THEN 'ambiguous'
 WHEN EXISTS(SELECT 1 FROM candidates c JOIN candidates d ON d.document_id=c.document_id AND d.row_no<>c.row_no WHERE c.row_no=s.row_no) THEN 'multiple_payments'
 WHEN (matches->0->>'open_cents')::numeric<=0 THEN 'already_paid'
 WHEN (matches->0->>'open_cents')::numeric=cents THEN 'exact'
 WHEN (matches->0->>'open_cents')::numeric>cents THEN 'partial'
 ELSE 'excess' END state FROM stats s
 )
 SELECT jsonb_build_object('rows',coalesce(jsonb_agg(jsonb_build_object('row_no',row_no,'reference',reference,'cents',cents,'state',state,'matches',matches) ORDER BY row_no),'[]'),'counts',coalesce((SELECT jsonb_object_agg(state,n) FROM (SELECT state,count(*) n FROM evaluated GROUP BY state)x),'{}')) INTO result FROM evaluated;
 RETURN result||jsonb_build_object('read_only',true,'test_only',true,'external_action',false);
END $fn$;
CREATE FUNCTION gewerkora_erp.bank_batch_preview(p_rows jsonb) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.bank_batch_preview_record(p_rows);END $fn$;
CREATE FUNCTION public.gw_erp_bank_batch_preview(p_rows jsonb) RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.bank_batch_preview(p_rows) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.bank_batch_preview_record(jsonb),gewerkora_erp.bank_batch_preview(jsonb),public.gw_erp_bank_batch_preview(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.bank_batch_preview(jsonb),public.gw_erp_bank_batch_preview(jsonb) TO authenticated;
