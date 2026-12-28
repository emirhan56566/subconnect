-- Small private staging archive. Files are untrusted; no inline rendering, no public URLs.
CREATE TABLE gewerkora_erp.case_file_archive (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),
 candidate_id uuid REFERENCES gewerkora_v2.case_candidates(id),offer_id uuid REFERENCES gewerkora_erp.received_offers(id),
 filename text NOT NULL CHECK(length(filename) BETWEEN 1 AND 180),
 mime text NOT NULL CHECK(mime IN ('application/pdf','image/png','image/jpeg')),
 category text NOT NULL CHECK(category IN ('offer','email_attachment','qualification','photo','other')),
 source_note text NOT NULL CHECK(length(source_note) BETWEEN 3 AND 1000),
 bytes bytea NOT NULL CHECK(octet_length(bytes) BETWEEN 1 AND 2097152),
 sha256 text NOT NULL CHECK(sha256 ~ '^[0-9a-f]{64}$'),
 actor_id uuid NOT NULL,created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(job_id,sha256)
);
CREATE INDEX case_file_archive_job ON gewerkora_erp.case_file_archive(job_id,created_at DESC);
CREATE TABLE gewerkora_erp.case_file_events (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,file_id uuid NOT NULL REFERENCES gewerkora_erp.case_file_archive(id),
 job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id),kind text NOT NULL CHECK(kind IN ('reviewed','rejected','withdrawn')),
 note text NOT NULL CHECK(length(note) BETWEEN 3 AND 1000),actor_id uuid NOT NULL,created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX case_file_events_idx ON gewerkora_erp.case_file_events(file_id,id DESC);
ALTER TABLE gewerkora_erp.case_file_archive ENABLE ROW LEVEL SECURITY;
ALTER TABLE gewerkora_erp.case_file_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.case_file_archive,gewerkora_erp.case_file_events FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION gewerkora_erp.case_file_read_record(p_job uuid,p_file uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
DECLARE r jsonb;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct')) THEN RAISE EXCEPTION 'Case required';END IF;
 IF p_file IS NOT NULL THEN
  SELECT jsonb_build_object('id',a.id,'job_id',a.job_id,'filename',a.filename,'mime',a.mime,'sha256',a.sha256,'data',encode(a.bytes,'base64')) INTO r FROM gewerkora_erp.case_file_archive a WHERE a.id=p_file AND a.job_id=p_job AND coalesce((SELECT kind FROM gewerkora_erp.case_file_events e WHERE e.file_id=a.id ORDER BY id DESC LIMIT 1),'stored') NOT IN ('rejected','withdrawn');
  IF r IS NULL THEN RAISE EXCEPTION 'File unavailable';END IF;
  RETURN r||jsonb_build_object('internal_only',true);
 END IF;
 RETURN jsonb_build_object('internal_only',true,'job_id',p_job,'pilot_locked',gewerkora_erp.is_pilot_case(p_job),
 'rows',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC),'[]') FROM (SELECT a.id,a.candidate_id,c.name candidate_name,a.offer_id,a.filename,a.mime,a.category,a.source_note,a.sha256,octet_length(a.bytes) size_bytes,a.created_at,coalesce(e.kind,'stored') state,coalesce(e.id::text,'0') revision,e.note review_note FROM gewerkora_erp.case_file_archive a LEFT JOIN gewerkora_v2.case_candidates c ON c.id=a.candidate_id LEFT JOIN LATERAL(SELECT id,kind,note FROM gewerkora_erp.case_file_events e WHERE e.file_id=a.id ORDER BY id DESC LIMIT 1)e ON true WHERE a.job_id=p_job ORDER BY a.created_at DESC LIMIT 100)x));
END $fn$;

CREATE FUNCTION gewerkora_erp.case_file_write_record(p_job uuid,p_action text,p_data jsonb,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE f gewerkora_erp.case_file_archive%rowtype; fid uuid; cid uuid; oid uuid; nm text; mt text; cat text; note text; b bytea; h text; cur bigint; previous text;
BEGIN
 IF p_actor IS NULL OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR length(p_data::text)>2900000 OR p_data->>'confirmed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Confirmation required';END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;IF NOT FOUND THEN RAISE EXCEPTION 'Case required';END IF;
 IF gewerkora_erp.is_pilot_case(p_job) THEN RAISE EXCEPTION 'Real file upload not released';END IF;
 IF EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active') THEN RAISE EXCEPTION 'Case is archived';END IF;
 note:=btrim(coalesce(p_data->>'note',''));IF length(note) NOT BETWEEN 3 AND 1000 THEN RAISE EXCEPTION 'File evidence required';END IF;
 IF p_action='upload' THEN
  nm:=btrim(coalesce(p_data->>'filename',''));mt:=p_data->>'mime';cat:=p_data->>'category';cid:=nullif(p_data->>'candidate','')::uuid;oid:=nullif(p_data->>'offer','')::uuid;
  IF length(nm) NOT BETWEEN 1 AND 180 OR nm ~ '[[:cntrl:]/\\]' OR coalesce(cat,'') NOT IN ('offer','email_attachment','qualification','photo','other') OR coalesce(mt,'') NOT IN ('application/pdf','image/png','image/jpeg') THEN RAISE EXCEPTION 'Invalid file metadata';END IF;
  IF cid IS NOT NULL AND NOT EXISTS(SELECT 1 FROM gewerkora_v2.case_candidates WHERE id=cid AND job_id=p_job) THEN RAISE EXCEPTION 'Candidate unavailable';END IF;
  IF oid IS NOT NULL THEN
   IF cid IS NULL OR NOT EXISTS(SELECT 1 FROM gewerkora_erp.received_offers WHERE id=oid AND job_id=p_job AND candidate_id=cid) THEN RAISE EXCEPTION 'Offer unavailable';END IF;
  END IF;
  IF cat='offer' AND oid IS NULL THEN RAISE EXCEPTION 'Record received offer first';END IF;
  IF length(coalesce(p_data->>'data',''))>2796204 THEN RAISE EXCEPTION 'File too large';END IF;
  b:=decode(p_data->>'data','base64');IF b IS NULL OR octet_length(b) NOT BETWEEN 8 AND 2097152 THEN RAISE EXCEPTION 'Invalid file size';END IF;
  IF NOT ((mt='application/pdf' AND lower(nm) LIKE '%.pdf' AND substring(b FROM 1 FOR 5)=decode('255044462d','hex')) OR
   (mt='image/png' AND lower(nm) LIKE '%.png' AND substring(b FROM 1 FOR 8)=decode('89504e470d0a1a0a','hex')) OR
   (mt='image/jpeg' AND (lower(nm) LIKE '%.jpg' OR lower(nm) LIKE '%.jpeg') AND substring(b FROM 1 FOR 3)=decode('ffd8ff','hex'))) THEN RAISE EXCEPTION 'File type mismatch';END IF;
  h:=encode(extensions.digest(b,'sha256'),'hex');
  IF h IS DISTINCT FROM p_data->>'sha256' THEN RAISE EXCEPTION 'File hash mismatch';END IF;
  IF EXISTS(SELECT 1 FROM gewerkora_erp.case_file_archive WHERE job_id=p_job AND sha256=h) THEN RAISE EXCEPTION 'File already archived';END IF;
  IF (SELECT count(*) FROM gewerkora_erp.case_file_archive WHERE job_id=p_job)>=100 OR (SELECT coalesce(sum(octet_length(bytes)),0) FROM gewerkora_erp.case_file_archive WHERE job_id=p_job)+octet_length(b)>20971520 THEN RAISE EXCEPTION 'Case archive limit reached';END IF;
  INSERT INTO gewerkora_erp.case_file_archive(job_id,candidate_id,offer_id,filename,mime,category,source_note,bytes,sha256,actor_id) VALUES(p_job,cid,oid,nm,mt,cat,note,b,h,p_actor) RETURNING id INTO fid;
 ELSIF p_action IN ('reviewed','rejected','withdrawn') THEN
  fid:=(p_data->>'file')::uuid;SELECT * INTO STRICT f FROM gewerkora_erp.case_file_archive WHERE id=fid AND job_id=p_job FOR UPDATE;
  SELECT id,kind INTO cur,previous FROM gewerkora_erp.case_file_events WHERE file_id=fid ORDER BY id DESC LIMIT 1;
  IF coalesce(cur,0)::text IS DISTINCT FROM p_data->>'expected' OR previous='withdrawn' THEN RAISE EXCEPTION 'File revision changed';END IF;
  INSERT INTO gewerkora_erp.case_file_events(file_id,job_id,kind,note,actor_id) VALUES(fid,p_job,p_action,note,p_actor);
 ELSE RAISE EXCEPTION 'Invalid file action';END IF;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.case_file.'||p_action,p_job);
 RETURN jsonb_build_object('recorded',true,'external_action',false,'file_id',fid);
END $fn$;

CREATE FUNCTION gewerkora_erp.case_file_read(p_job uuid,p_file uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.case_file_read_record(p_job,p_file);END $fn$;
CREATE FUNCTION gewerkora_erp.case_file_write(p_job uuid,p_action text,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.case_file_write_record(p_job,p_action,p_data,auth.uid());END $fn$;
CREATE FUNCTION public.gw_erp_case_file_read(p_job uuid,p_file uuid) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.case_file_read(p_job,p_file) $fn$;
CREATE FUNCTION public.gw_erp_case_file_write(p_job uuid,p_action text,p_data jsonb) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.case_file_write(p_job,p_action,p_data) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.case_file_read_record(uuid,uuid),gewerkora_erp.case_file_write_record(uuid,text,jsonb,uuid),gewerkora_erp.case_file_read(uuid,uuid),gewerkora_erp.case_file_write(uuid,text,jsonb),public.gw_erp_case_file_read(uuid,uuid),public.gw_erp_case_file_write(uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.case_file_read(uuid,uuid),gewerkora_erp.case_file_write(uuid,text,jsonb),public.gw_erp_case_file_read(uuid,uuid),public.gw_erp_case_file_write(uuid,text,jsonb) TO authenticated;

-- Include new case evidence in the existing explicitly incomplete privacy inventory.
CREATE OR REPLACE FUNCTION gewerkora_privacy.case_inventory(p_job uuid) RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
select jsonb_build_object(
 'case_exists',exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')),
 'contact',(select count(*) from gewerkora_v2.request_contacts where job_id=p_job)+(select count(*) from gewerkora_admin_security.case_contact_history where job_id=p_job),
 'messages',(select count(*) from gewerkora_v2.customer_messages where job_id=p_job)+(select count(*) from gewerkora_v2.messages where job_id=p_job)+(select count(*) from gewerkora_v2.case_notes where job_id=p_job)+(select count(*) from gewerkora_erp.candidate_case_events where job_id=p_job),
 'tasks',(select count(*) from gewerkora_v2.case_tasks where job_id=p_job),
 'documents',(select count(*) from gewerkora_erp.documents where job_id=p_job)+(select count(*) from gewerkora_erp.order_doc_versions where job_id=p_job)+(select count(*) from gewerkora_erp.case_file_archive where job_id=p_job)+(select count(*) from gewerkora_erp.case_file_events where job_id=p_job),
 'finance',(select count(*) from gewerkora_erp.fee_plans where job_id=p_job)+(select count(*) from gewerkora_erp.case_invoices where job_id=p_job)+(select count(*) from gewerkora_billing.fee_drafts where job_id=p_job)+(select count(*) from gewerkora_v2.commissions where job_id=p_job),
 'offers_awards',(select count(*) from gewerkora_v2.offers where job_id=p_job)+(select count(*) from gewerkora_v2.awards where job_id=p_job)+(select count(*) from gewerkora_erp.received_offers where job_id=p_job),
 'mail',(select count(*) from gewerkora_mail.outbox where job_id=p_job),
 'support',(select count(*) from gewerkora_erp.support_tickets where job_id=p_job),
 'codes',(select count(*) from gewerkora_v2.guest_test_codes where job_id=p_job)+(select count(*) from gewerkora_erp.pilot_intake_log where job_id=p_job)+(select count(*) from gewerkora_erp.public_test_intake_log where job_id=p_job),
 'audit',(select count(*) from gewerkora_v2.audit_log where entity_id=p_job)+(select count(*) from gewerkora_erp.workspace_events where entity_id=p_job)+(select count(*) from gewerkora_admin_security.approval_intents where target_id=p_job)+(select count(*) from gewerkora_admin_security.approval_events where target_id=p_job)+(select count(*) from gewerkora_erp.partner_master_links where job_id=p_job)+(select count(*) from gewerkora_erp.partner_master_entries where job_id=p_job),
 'external_review_required',true,'complete_inventory',false)
$fn$;
