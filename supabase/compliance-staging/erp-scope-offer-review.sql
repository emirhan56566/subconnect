CREATE TABLE gewerkora_erp.lv_offer_reviews (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),
 offer_id uuid NOT NULL REFERENCES gewerkora_v2.offers(id),
 lv_revision bigint NOT NULL REFERENCES gewerkora_erp.lv_versions(id),
 positions jsonb NOT NULL CHECK(jsonb_typeof(positions)='array'),
 actor_id uuid NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX lv_offer_reviews_latest ON gewerkora_erp.lv_offer_reviews(job_id,lv_revision,offer_id,id DESC);
ALTER TABLE gewerkora_erp.lv_offer_reviews ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.lv_offer_reviews FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION gewerkora_erp.lv_offer_save_record(p_job uuid,p_offer uuid,p_lv bigint,p_expected bigint,p_positions jsonb,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE v gewerkora_erp.lv_versions%rowtype; last bigint; x jsonb; r bigint; n int; pos int; seen int[]:='{}';
BEGIN
 IF p_actor IS NULL OR p_expected IS NULL OR jsonb_typeof(p_positions) IS DISTINCT FROM 'array' OR length(p_positions::text)>24000 THEN RAISE EXCEPTION 'Invalid offer comparison';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Case required';END IF;
 SELECT * INTO STRICT v FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 IF v.id IS DISTINCT FROM p_lv THEN RAISE EXCEPTION 'Scope version changed' USING ERRCODE='40001';END IF;
 IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.offers o WHERE o.id=p_offer AND o.job_id=p_job) THEN RAISE EXCEPTION 'Offer unavailable';END IF;
 n:=jsonb_array_length(v.payload->'positions');
 IF n<1 OR jsonb_array_length(p_positions)<>n THEN RAISE EXCEPTION 'Offer position count invalid';END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(p_positions) LOOP
  IF jsonb_typeof(x) IS DISTINCT FROM 'object' OR EXISTS(SELECT 1 FROM jsonb_object_keys(x) k WHERE k NOT IN ('position','status','price','note')) OR jsonb_typeof(x->'position') IS DISTINCT FROM 'number' OR jsonb_typeof(x->'status') IS DISTINCT FROM 'string' OR jsonb_typeof(x->'price') IS DISTINCT FROM 'string' OR jsonb_typeof(x->'note') IS DISTINCT FROM 'string' THEN RAISE EXCEPTION 'Invalid offer position';END IF;
  pos:=(x->>'position')::int;
  IF pos NOT BETWEEN 1 AND n OR pos=ANY(seen) OR x->>'status' NOT IN ('unknown','included','partial','excluded','alternative') OR length(x->>'note')>400 OR ((x->>'price')<>'' AND x->>'price' !~ '^[0-9]{1,9}([.][0-9]{1,2})?$') THEN RAISE EXCEPTION 'Invalid offer position value';END IF;
  seen:=array_append(seen,pos);
 END LOOP;
 SELECT id INTO last FROM gewerkora_erp.lv_offer_reviews WHERE job_id=p_job AND lv_revision=p_lv AND offer_id=p_offer ORDER BY id DESC LIMIT 1;
 IF coalesce(last,0) IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Offer comparison changed' USING ERRCODE='40001';END IF;
 INSERT INTO gewerkora_erp.lv_offer_reviews(job_id,offer_id,lv_revision,positions,actor_id) VALUES(p_job,p_offer,p_lv,p_positions,p_actor) RETURNING id INTO r;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.lv.offer_review',p_job);
 RETURN jsonb_build_object('recorded',true,'revision',r::text,'external_action',false);
END $fn$;
CREATE FUNCTION gewerkora_erp.lv_offer_save(p_job uuid,p_offer uuid,p_lv bigint,p_expected bigint,p_positions jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF; RETURN gewerkora_erp.lv_offer_save_record(p_job,p_offer,p_lv,p_expected,p_positions,auth.uid());END $fn$;
CREATE FUNCTION gewerkora_erp.lv_offer_read(p_job uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); v bigint;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;
 IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct')) THEN RAISE EXCEPTION 'Case required';END IF;
 SELECT id INTO v FROM gewerkora_erp.lv_versions WHERE job_id=p_job ORDER BY id DESC LIMIT 1;
 RETURN jsonb_build_object('job_id',p_job,'lv_revision',coalesce(v,0)::text,'internal_only',true,'offers',(SELECT coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.name,t.offer_id),'[]'::jsonb) FROM (SELECT o.id offer_id,coalesce(c.name,'Fachbetrieb') name,o.amount_cents::text amount_cents,coalesce(r.id,0)::text revision,r.positions,r.created_at FROM gewerkora_v2.offers o LEFT JOIN gewerkora_v2.companies c ON c.id=o.company_id LEFT JOIN LATERAL(SELECT id,positions,created_at FROM gewerkora_erp.lv_offer_reviews WHERE job_id=p_job AND lv_revision=v AND offer_id=o.id ORDER BY id DESC LIMIT 1)r ON true WHERE o.job_id=p_job ORDER BY o.id LIMIT 40)t));
END $fn$;
CREATE FUNCTION public.gw_erp_lv_offer_read(p_job uuid) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.lv_offer_read(p_job) $fn$;
CREATE FUNCTION public.gw_erp_lv_offer_save(p_job uuid,p_offer uuid,p_lv bigint,p_expected bigint,p_positions jsonb) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.lv_offer_save(p_job,p_offer,p_lv,p_expected,p_positions) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.lv_offer_save_record(uuid,uuid,bigint,bigint,jsonb,uuid),gewerkora_erp.lv_offer_read(uuid),gewerkora_erp.lv_offer_save(uuid,uuid,bigint,bigint,jsonb),public.gw_erp_lv_offer_read(uuid),public.gw_erp_lv_offer_save(uuid,uuid,bigint,bigint,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.lv_offer_read(uuid),gewerkora_erp.lv_offer_save(uuid,uuid,bigint,bigint,jsonb),public.gw_erp_lv_offer_read(uuid),public.gw_erp_lv_offer_save(uuid,uuid,bigint,bigint,jsonb) TO authenticated;
