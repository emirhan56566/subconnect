-- Consolidated internal correspondence only. No external mailbox connection or sending.
CREATE OR REPLACE FUNCTION gewerkora_erp.communication_center_record(p_filter text, p_query text, p_page integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE q text:=lower(left(btrim(coalesce(p_query,'')),100)); page_no integer:=greatest(1,least(coalesce(p_page,1),10000)); result jsonb;
BEGIN
 IF coalesce(p_filter,'') NOT IN ('all','unread','incoming','outgoing','draft','phone','portal') THEN RAISE EXCEPTION 'Invalid communication filter';END IF;
 WITH eligible AS MATERIALIZED (
 SELECT j.id,j.title,coalesce((SELECT code FROM gewerkora_erp.case_numbers n WHERE n.job_id=j.id AND kind='order'),(SELECT code FROM gewerkora_erp.case_numbers n WHERE n.job_id=j.id AND kind='inquiry'),'') ref
 FROM gewerkora_v2.jobs j LEFT JOIN gewerkora_erp.case_list_disposition d ON d.job_id=j.id
 WHERE j.kind IN ('request','sos','direct') AND coalesce(d.state,'active')='active'
 ), events AS (
 SELECT 'candidate:'||e.id AS id,e.job_id,e.candidate_id,c.name party,e.kind AS kind,coalesce(e.payload->>'subject','') subject,
 left(coalesce(e.payload->>'body',''),4000) body,e.created_at,
 (e.kind='incoming' AND e.id>coalesce((SELECT max(v.id) FROM gewerkora_erp.candidate_case_events v WHERE v.candidate_id=e.candidate_id AND v.job_id=e.job_id AND v.kind='read'),0)) AS unread,
 CASE WHEN e.kind='incoming' THEN 'manual_incoming' WHEN e.kind='outgoing' THEN 'manual_outgoing' ELSE 'manual_phone' END source,
 coalesce(e.payload->>'date','') event_date
 FROM gewerkora_erp.candidate_case_events e JOIN eligible j ON j.id=e.job_id JOIN gewerkora_v2.case_candidates c ON c.id=e.candidate_id AND c.job_id=e.job_id
 WHERE e.kind IN ('incoming','outgoing','phone')
 UNION ALL
 SELECT 'draft:'||d.id,d.job_id,c.candidate_id,coalesce(c.name,d.recipient),'draft',d.subject,left(d.body,4000),d.created_at,false,'unsent_draft',''
 FROM gewerkora_erp.case_mail_drafts d JOIN eligible j ON j.id=d.job_id
 LEFT JOIN LATERAL (SELECT e.candidate_id,cc.name FROM gewerkora_erp.candidate_case_events e JOIN gewerkora_v2.case_candidates cc ON cc.id=e.candidate_id AND cc.job_id=e.job_id WHERE e.job_id=d.job_id AND e.kind='draft' AND e.payload->>'draft_id'=d.id::text ORDER BY e.id DESC LIMIT 1)c ON true
 UNION ALL
 SELECT 'portal:'||m.id,m.job_id,NULL::uuid,'Kundenportal',CASE WHEN m.from_owner THEN 'outgoing' ELSE 'incoming' END,'Portalnachricht',left(m.body,4000),m.created_at,(NOT m.from_owner AND m.read_at IS NULL),'portal',''
 FROM gewerkora_v2.customer_messages m JOIN eligible j ON j.id=m.job_id
 ), enriched AS MATERIALIZED (
 SELECT e.*,j.ref,j.title FROM events e JOIN eligible j ON j.id=e.job_id
 WHERE q='' OR strpos(lower(concat_ws(' ',e.party,e.subject,e.body,j.ref,j.title)),q)>0
 ), filtered AS MATERIALIZED (
 SELECT * FROM enriched WHERE p_filter='all' OR (p_filter='unread' AND unread) OR (p_filter='portal' AND source='portal') OR kind=p_filter
 )
 SELECT jsonb_build_object('internal_only',true,'external_mail_connected',false,'external_action',false,
 'counts',(SELECT jsonb_build_object('all',count(*),'unread',count(*) FILTER(WHERE unread),'incoming',count(*) FILTER(WHERE kind='incoming'),'outgoing',count(*) FILTER(WHERE kind='outgoing'),'draft',count(*) FILTER(WHERE kind='draft'),'phone',count(*) FILTER(WHERE kind='phone'),'portal',count(*) FILTER(WHERE source='portal')) FROM enriched),
 'total',(SELECT count(*) FROM filtered),'page',page_no,
 'rows',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC,x.id),'[]'::jsonb) FROM (SELECT * FROM filtered ORDER BY created_at DESC,id LIMIT 40 OFFSET (page_no-1)*40)x))
 INTO result;
 RETURN result;
END $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.communication_center_read(p_filter text, p_query text, p_page integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.communication_center_record(p_filter,p_query,p_page);END $function$;

CREATE OR REPLACE FUNCTION public.gw_erp_communication_center_read(p_filter text, p_query text, p_page integer)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog'
AS $function$ SELECT gewerkora_erp.communication_center_read(p_filter,p_query,p_page) $function$;

REVOKE ALL ON FUNCTION gewerkora_erp.communication_center_record(text,text,integer),gewerkora_erp.communication_center_read(text,text,integer),public.gw_erp_communication_center_read(text,text,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.communication_center_read(text,text,integer),public.gw_erp_communication_center_read(text,text,integer) TO authenticated;
