-- Explicitly shared, non-binding customer document previews for synthetic cases only.
CREATE TABLE gewerkora_erp.portal_document_shares (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),
 customer_id uuid NOT NULL,document_id uuid NOT NULL,version_id bigint NOT NULL REFERENCES gewerkora_erp.order_doc_versions(id),
 actor_id uuid NOT NULL,created_at timestamptz NOT NULL DEFAULT now(),
 revoked_at timestamptz,revoked_by uuid,UNIQUE(job_id,version_id,customer_id)
);
CREATE TABLE gewerkora_erp.portal_document_responses(
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,share_id uuid NOT NULL REFERENCES gewerkora_erp.portal_document_shares(id),
 actor_id uuid NOT NULL,decision text NOT NULL CHECK(decision IN ('received','question')),
 note text NOT NULL CHECK(length(note)<=1000),created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE gewerkora_erp.portal_document_shares ENABLE ROW LEVEL SECURITY;
ALTER TABLE gewerkora_erp.portal_document_responses ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.portal_document_shares,gewerkora_erp.portal_document_responses FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION gewerkora_erp.portal_doc_share_current(p_share uuid) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT EXISTS(SELECT 1 FROM gewerkora_erp.portal_document_shares s JOIN gewerkora_erp.order_doc_versions v ON v.id=s.version_id AND v.job_id=s.job_id AND v.document_id=s.document_id
 JOIN gewerkora_v2.test_request_details d ON d.job_id=s.job_id AND d.actor=s.customer_id
 WHERE s.id=p_share AND s.revoked_at IS NULL AND v.state='reviewed' AND v.kind IN ('scope_description','scope_schedule')
 AND v.id=(SELECT max(x.id) FROM gewerkora_erp.order_doc_versions x WHERE x.job_id=s.job_id AND x.document_id=s.document_id)
 AND NOT gewerkora_erp.is_pilot_case(s.job_id) AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition x WHERE x.job_id=s.job_id AND x.state<>'active'))
$fn$;
CREATE FUNCTION gewerkora_erp.portal_docs_owner_record(p_job uuid) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT jsonb_build_object('internal_only',true,'test_only',true,'job_id',p_job,
 'eligible',NOT gewerkora_erp.is_pilot_case(p_job) AND EXISTS(SELECT 1 FROM gewerkora_v2.test_request_details d JOIN gewerkora_v2.cloud_testers t ON t.user_id=d.actor WHERE d.job_id=p_job) AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition x WHERE x.job_id=p_job AND x.state<>'active'),
 'shares',coalesce(jsonb_agg(to_jsonb(x)),'[]')) FROM (
 SELECT s.id,s.document_id,s.version_id::text revision,v.title,s.created_at,s.revoked_at,gewerkora_erp.portal_doc_share_current(s.id) current,
 (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY r.id DESC),'[]') FROM (SELECT id,decision,note,created_at FROM gewerkora_erp.portal_document_responses WHERE share_id=s.id ORDER BY id DESC LIMIT 20)r) responses
 FROM gewerkora_erp.portal_document_shares s JOIN gewerkora_erp.order_doc_versions v ON v.id=s.version_id WHERE s.job_id=p_job ORDER BY s.created_at DESC LIMIT 100)x
$fn$;
CREATE FUNCTION gewerkora_erp.portal_docs_owner_write_record(p_job uuid,p_version bigint,p_share uuid,p_action text,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE c uuid; v gewerkora_erp.order_doc_versions%rowtype; i uuid;
BEGIN
 IF p_actor IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;IF NOT FOUND OR gewerkora_erp.is_pilot_case(p_job) THEN RAISE EXCEPTION 'Test case required';END IF;
 IF p_action='share' THEN
  IF EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active') THEN RAISE EXCEPTION 'Case is archived';END IF;
  SELECT d.actor INTO STRICT c FROM gewerkora_v2.test_request_details d JOIN gewerkora_v2.cloud_testers t ON t.user_id=d.actor WHERE d.job_id=p_job;
  SELECT * INTO STRICT v FROM gewerkora_erp.order_doc_versions WHERE id=p_version AND job_id=p_job AND state='reviewed' AND kind IN ('scope_description','scope_schedule');
  IF v.id<>(SELECT max(id) FROM gewerkora_erp.order_doc_versions WHERE job_id=p_job AND document_id=v.document_id) THEN RAISE EXCEPTION 'Version changed';END IF;
  INSERT INTO gewerkora_erp.portal_document_shares(job_id,customer_id,document_id,version_id,actor_id) VALUES(p_job,c,v.document_id,v.id,p_actor) RETURNING id INTO i;
 ELSIF p_action='revoke' THEN
  UPDATE gewerkora_erp.portal_document_shares SET revoked_at=now(),revoked_by=p_actor WHERE id=p_share AND job_id=p_job AND revoked_at IS NULL RETURNING id INTO i;
  IF NOT FOUND THEN RAISE EXCEPTION 'Share unavailable';END IF;
 ELSE RAISE EXCEPTION 'Invalid action';END IF;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.portal_document.'||p_action,p_job);
 RETURN jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'id',i);
END $fn$;
CREATE FUNCTION gewerkora_erp.portal_docs_customer_record(p_job uuid,p_actor uuid) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT jsonb_build_object('test_only',true,'job_id',p_job,'rows',coalesce(jsonb_agg(to_jsonb(x)),'[]')) FROM (
 SELECT s.id,v.title,v.body,s.version_id::text revision,s.created_at,
 (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY r.id DESC),'[]') FROM (SELECT id,decision,note,created_at FROM gewerkora_erp.portal_document_responses WHERE share_id=s.id ORDER BY id DESC LIMIT 20)r) responses
 FROM gewerkora_erp.portal_document_shares s JOIN gewerkora_erp.order_doc_versions v ON v.id=s.version_id
 WHERE s.job_id=p_job AND s.customer_id=p_actor AND gewerkora_erp.portal_doc_share_current(s.id)
 ORDER BY s.created_at DESC LIMIT 50)x
$fn$;
CREATE FUNCTION gewerkora_erp.portal_docs_customer_write_record(p_job uuid,p_share uuid,p_decision text,p_note text,p_expected text,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE i bigint; last text;
BEGIN
 IF p_actor IS NULL OR coalesce(p_decision,'') NOT IN ('received','question') OR length(coalesce(p_note,''))>1000 OR (p_decision='question' AND length(btrim(coalesce(p_note,'')))<3) THEN RAISE EXCEPTION 'Invalid response';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job FOR UPDATE;
 PERFORM 1 FROM gewerkora_erp.portal_document_shares WHERE id=p_share AND job_id=p_job AND customer_id=p_actor FOR UPDATE;
 IF NOT FOUND OR NOT gewerkora_erp.portal_doc_share_current(p_share) THEN RAISE EXCEPTION 'Share unavailable';END IF;
 SELECT coalesce(max(id),0)::text INTO last FROM gewerkora_erp.portal_document_responses WHERE share_id=p_share;
 IF last IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Response changed';END IF;
 INSERT INTO gewerkora_erp.portal_document_responses(share_id,actor_id,decision,note) VALUES(p_share,p_actor,p_decision,btrim(coalesce(p_note,''))) RETURNING id INTO i;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.portal_document.response',p_job);
 RETURN jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'revision',i::text);
END $fn$;
CREATE FUNCTION gewerkora_erp.portal_docs_owner(p_job uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL OR NOT EXISTS(SELECT 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct')) THEN RAISE EXCEPTION 'Case required';END IF; RETURN gewerkora_erp.portal_docs_owner_record(p_job);END $fn$;
CREATE FUNCTION gewerkora_erp.portal_docs_owner_write(p_job uuid,p_version bigint,p_share uuid,p_action text,p_confirm boolean) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL OR p_confirm IS DISTINCT FROM true THEN RAISE EXCEPTION 'Confirmation required';END IF;RETURN gewerkora_erp.portal_docs_owner_write_record(p_job,p_version,p_share,p_action,auth.uid());END $fn$;
CREATE FUNCTION gewerkora_erp.portal_docs_customer(p_job uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE a uuid:=auth.uid();BEGIN IF a IS NULL OR NOT public.gw_v2_cloud_allowed(a) OR NOT EXISTS(SELECT 1 FROM gewerkora_v2.test_request_details WHERE job_id=p_job AND actor=a) OR gewerkora_erp.is_pilot_case(p_job) THEN RAISE EXCEPTION 'Request unavailable';END IF;RETURN gewerkora_erp.portal_docs_customer_record(p_job,a);END $fn$;
CREATE FUNCTION gewerkora_erp.portal_docs_customer_write(p_job uuid,p_share uuid,p_decision text,p_note text,p_expected text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE a uuid:=auth.uid();BEGIN IF a IS NULL OR NOT public.gw_v2_cloud_allowed(a) OR NOT EXISTS(SELECT 1 FROM gewerkora_v2.test_request_details WHERE job_id=p_job AND actor=a) OR gewerkora_erp.is_pilot_case(p_job) THEN RAISE EXCEPTION 'Request unavailable';END IF;RETURN gewerkora_erp.portal_docs_customer_write_record(p_job,p_share,p_decision,p_note,p_expected,a);END $fn$;
CREATE FUNCTION public.gw_erp_portal_docs_owner(p_job uuid) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.portal_docs_owner(p_job) $fn$;
CREATE FUNCTION public.gw_erp_portal_docs_owner_write(p_job uuid,p_version bigint,p_share uuid,p_action text,p_confirm boolean) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.portal_docs_owner_write(p_job,p_version,p_share,p_action,p_confirm) $fn$;
CREATE FUNCTION public.gw_erp_portal_docs_customer(p_job uuid) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.portal_docs_customer(p_job) $fn$;
CREATE FUNCTION public.gw_erp_portal_docs_customer_write(p_job uuid,p_share uuid,p_decision text,p_note text,p_expected text) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.portal_docs_customer_write(p_job,p_share,p_decision,p_note,p_expected) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.portal_doc_share_current(uuid),gewerkora_erp.portal_docs_owner_record(uuid),gewerkora_erp.portal_docs_owner_write_record(uuid,bigint,uuid,text,uuid),gewerkora_erp.portal_docs_customer_record(uuid,uuid),gewerkora_erp.portal_docs_customer_write_record(uuid,uuid,text,text,text,uuid),gewerkora_erp.portal_docs_owner(uuid),gewerkora_erp.portal_docs_owner_write(uuid,bigint,uuid,text,boolean),gewerkora_erp.portal_docs_customer(uuid),gewerkora_erp.portal_docs_customer_write(uuid,uuid,text,text,text),public.gw_erp_portal_docs_owner(uuid),public.gw_erp_portal_docs_owner_write(uuid,bigint,uuid,text,boolean),public.gw_erp_portal_docs_customer(uuid),public.gw_erp_portal_docs_customer_write(uuid,uuid,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.portal_docs_owner(uuid),gewerkora_erp.portal_docs_owner_write(uuid,bigint,uuid,text,boolean),gewerkora_erp.portal_docs_customer(uuid),gewerkora_erp.portal_docs_customer_write(uuid,uuid,text,text,text),public.gw_erp_portal_docs_owner(uuid),public.gw_erp_portal_docs_owner_write(uuid,bigint,uuid,text,boolean),public.gw_erp_portal_docs_customer(uuid),public.gw_erp_portal_docs_customer_write(uuid,uuid,text,text,text) TO authenticated;
