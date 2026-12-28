-- Expand LV comparisons to manually received offers without changing portal offers.
CREATE TABLE gewerkora_erp.lv_received_offer_reviews (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),
 offer_id uuid NOT NULL REFERENCES gewerkora_erp.received_offers(id),
 lv_revision bigint NOT NULL REFERENCES gewerkora_erp.lv_versions(id),
 positions jsonb NOT NULL CHECK(jsonb_typeof(positions)='array'),
 actor_id uuid NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX lv_received_offer_latest ON gewerkora_erp.lv_received_offer_reviews(job_id,lv_revision,offer_id,id DESC);
ALTER TABLE gewerkora_erp.lv_received_offer_reviews ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.lv_received_offer_reviews FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION gewerkora_erp.lv_received_offer_save_record(p_job uuid, p_offer uuid, p_lv bigint, p_expected bigint, p_positions jsonb, p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v gewerkora_erp.lv_versions%rowtype; last bigint; x jsonb; r bigint; n int; pos int; seen int[]:='{}';
BEGIN
 IF p_actor IS NULL OR p_expected IS NULL OR jsonb_typeof(p_positions) IS DISTINCT FROM 'array' OR length(p_positions::text)>24000 THEN RAISE EXCEPTION 'Invalid offer comparison';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Case required';END IF;
 IF EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active') THEN RAISE EXCEPTION 'Case is archived';END IF;
 SELECT * INTO STRICT v FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 IF v.id IS DISTINCT FROM p_lv THEN RAISE EXCEPTION 'Scope version changed' USING ERRCODE='40001';END IF;
 IF NOT EXISTS(SELECT 1 FROM gewerkora_erp.received_offers o WHERE o.id=p_offer AND o.job_id=p_job) THEN RAISE EXCEPTION 'Offer unavailable';END IF;
 n:=jsonb_array_length(v.payload->'positions');
 IF n<1 OR jsonb_array_length(p_positions)<>n THEN RAISE EXCEPTION 'Offer position count invalid';END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(p_positions) LOOP
  IF jsonb_typeof(x) IS DISTINCT FROM 'object' OR EXISTS(SELECT 1 FROM jsonb_object_keys(x) k WHERE k NOT IN ('position','status','price','note')) OR jsonb_typeof(x->'position') IS DISTINCT FROM 'number' OR jsonb_typeof(x->'status') IS DISTINCT FROM 'string' OR jsonb_typeof(x->'price') IS DISTINCT FROM 'string' OR jsonb_typeof(x->'note') IS DISTINCT FROM 'string' THEN RAISE EXCEPTION 'Invalid offer position';END IF;
  pos:=(x->>'position')::int;
  IF pos NOT BETWEEN 1 AND n OR pos=ANY(seen) OR x->>'status' NOT IN ('unknown','included','partial','excluded','alternative') OR length(x->>'note')>400 OR ((x->>'price')<>'' AND x->>'price' !~ '^[0-9]{1,9}([.][0-9]{1,2})?$') THEN RAISE EXCEPTION 'Invalid offer position value';END IF;
  seen:=array_append(seen,pos);
 END LOOP;
 SELECT id INTO last FROM gewerkora_erp.lv_received_offer_reviews WHERE job_id=p_job AND lv_revision=p_lv AND offer_id=p_offer ORDER BY id DESC LIMIT 1;
 IF coalesce(last,0) IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Offer comparison changed' USING ERRCODE='40001';END IF;
 INSERT INTO gewerkora_erp.lv_received_offer_reviews(job_id,offer_id,lv_revision,positions,actor_id) VALUES(p_job,p_offer,p_lv,p_positions,p_actor) RETURNING id INTO r;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.lv.received_offer_review',p_job);
 RETURN jsonb_build_object('recorded',true,'revision',r::text,'external_action',false);
END $function$
;
REVOKE ALL ON FUNCTION gewerkora_erp.lv_received_offer_save_record(uuid,uuid,bigint,bigint,jsonb,uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION gewerkora_erp.lv_offer_read(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); v bigint;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;
 IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct')) THEN RAISE EXCEPTION 'Case required';END IF;
 SELECT id INTO v FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 RETURN jsonb_build_object('job_id',p_job,'lv_revision',coalesce(v,0)::text,'internal_only',true,'offers',(SELECT coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.name,t.offer_id),'[]'::jsonb) FROM (SELECT * FROM (SELECT o.id offer_id,coalesce(c.name,'Fachbetrieb') name,o.amount_cents::text amount_cents,coalesce(r.id,0)::text revision,r.positions,r.created_at,'portal'::text source_kind,''::text reference FROM gewerkora_v2.offers o LEFT JOIN gewerkora_v2.companies c ON c.id=o.company_id LEFT JOIN LATERAL(SELECT id,positions,created_at FROM gewerkora_erp.lv_offer_reviews WHERE job_id=p_job AND lv_revision=v AND offer_id=o.id ORDER BY id DESC LIMIT 1)r ON true WHERE o.job_id=p_job UNION ALL SELECT o.id,coalesce(c.name,'Fachbetrieb'),o.amount_cents::text,coalesce(r.id,0)::text,r.positions,r.created_at,'received'::text,o.reference FROM gewerkora_erp.received_offers o JOIN gewerkora_v2.case_candidates c ON c.id=o.candidate_id AND c.job_id=o.job_id LEFT JOIN LATERAL(SELECT id,positions,created_at FROM gewerkora_erp.lv_received_offer_reviews WHERE job_id=p_job AND lv_revision=v AND offer_id=o.id ORDER BY id DESC LIMIT 1)r ON true WHERE o.job_id=p_job) q ORDER BY q.name,q.offer_id LIMIT 80)t));
END $function$
;
CREATE OR REPLACE FUNCTION gewerkora_erp.lv_offer_save(p_job uuid, p_offer uuid, p_lv bigint, p_expected bigint, p_positions jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF; IF EXISTS(SELECT 1 FROM gewerkora_erp.received_offers WHERE id=p_offer AND job_id=p_job) THEN RETURN gewerkora_erp.lv_received_offer_save_record(p_job,p_offer,p_lv,p_expected,p_positions,auth.uid()); END IF; RETURN gewerkora_erp.lv_offer_save_record(p_job,p_offer,p_lv,p_expected,p_positions,auth.uid());END $function$
;
-- Verified account relationship only, no fuzzy email identity matching.
CREATE FUNCTION gewerkora_erp.customer_history_record(p_customer uuid) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
WITH cases AS MATERIALIZED (
 SELECT j.id,j.title,j.status,j.region,j.kind,j.created_at,coalesce(w.stage,'new') stage,w.followup_on,
 gewerkora_erp.case_number_info(j.id) numbers,
 (SELECT count(*) FROM gewerkora_v2.case_tasks t WHERE t.job_id=j.id AND t.done_at IS NULL) open_tasks,
 (SELECT count(*) FROM gewerkora_v2.case_tasks t WHERE t.job_id=j.id AND t.done_at IS NULL AND t.due_on<=(now() AT TIME ZONE 'Europe/Berlin')::date) due_tasks,
 (SELECT max(m.created_at) FROM gewerkora_v2.customer_messages m WHERE m.job_id=j.id) last_message,
 (SELECT rating FROM gewerkora_erp.case_feedback f WHERE f.job_id=j.id AND f.kind='customer' ORDER BY f.id DESC LIMIT 1) feedback
 FROM gewerkora_v2.test_request_details d JOIN gewerkora_v2.jobs j ON j.id=d.job_id LEFT JOIN gewerkora_v2.case_work w ON w.job_id=j.id
 WHERE d.actor=p_customer AND j.kind IN ('request','sos','direct')
)
SELECT jsonb_build_object('internal_only',true,'customer_id',p_customer,'total',(SELECT count(*) FROM cases),
 'active',(SELECT count(*) FROM cases WHERE stage<>'done' AND status NOT IN ('rejected','expired','released')),
 'open_tasks',(SELECT coalesce(sum(open_tasks),0) FROM cases),
 'due_tasks',(SELECT coalesce(sum(due_tasks),0) FROM cases),
 'feedback_count',(SELECT count(feedback) FROM cases),'feedback_average',(SELECT round(avg(feedback),1) FROM cases),
 'rows',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC,x.id),'[]') FROM (SELECT * FROM cases ORDER BY created_at DESC,id LIMIT 100)x))
$fn$;
CREATE FUNCTION gewerkora_erp.customer_history(p_customer uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN
 IF auth.uid() IS NULL OR NOT EXISTS(SELECT 1 FROM gewerkora_v2.customer_profiles WHERE user_id=p_customer) THEN RAISE EXCEPTION 'Customer unavailable';END IF;
 RETURN gewerkora_erp.customer_history_record(p_customer);
END $fn$;
CREATE FUNCTION public.gw_erp_customer_history(p_customer uuid) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.customer_history(p_customer) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.customer_history_record(uuid),gewerkora_erp.customer_history(uuid),public.gw_erp_customer_history(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.customer_history(uuid),public.gw_erp_customer_history(uuid) TO authenticated;
