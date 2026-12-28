CREATE OR REPLACE FUNCTION gewerkora_erp.partner_master_write_record(p_job uuid,p_master uuid,p_action text,p_data jsonb,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE c gewerkora_v2.case_candidates%rowtype; m gewerkora_erp.partner_master%rowtype; mid uuid:=p_master; cid uuid; eid uuid; old gewerkora_erp.partner_master_entries%rowtype; v jsonb; nk text; wk text; d date; exp date; nm text; em text; ph text; score int;
BEGIN
 IF p_actor IS NULL OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR length(p_data::text)>10000 OR p_data->>'confirmed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Confirmation required';END IF;
 IF p_job IS NOT NULL THEN
  PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct') FOR UPDATE;IF NOT FOUND THEN RAISE EXCEPTION 'Case required';END IF;
  IF EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition WHERE job_id=p_job AND state<>'active') THEN RAISE EXCEPTION 'Case is archived';END IF;
 END IF;
 IF p_action IN ('create','link','reuse') THEN
  IF p_job IS NULL THEN RAISE EXCEPTION 'Case required';END IF;
  IF p_action<>'reuse' THEN
   SELECT * INTO STRICT c FROM gewerkora_v2.case_candidates WHERE id=(p_data->>'candidate')::uuid AND job_id=p_job FOR UPDATE;
   cid:=c.id;
   IF EXISTS(SELECT 1 FROM gewerkora_erp.partner_master_links WHERE candidate_id=cid) THEN RAISE EXCEPTION 'Already linked';END IF;
  END IF;
  IF p_action='create' THEN
   LOCK TABLE gewerkora_erp.partner_master IN SHARE ROW EXCLUSIVE MODE;
   nk:=lower(regexp_replace(btrim(c.name),'[[:space:]]+',' ','g'));
   wk:=lower(regexp_replace(regexp_replace(btrim(c.website),'^https?://(www[.])?','','i'),'[/]+$','','g'));
   IF EXISTS(SELECT 1 FROM gewerkora_erp.partner_master WHERE name_key=nk AND (web_key=wk OR web_key='' OR wk='')) OR (wk<>'' AND EXISTS(SELECT 1 FROM gewerkora_erp.partner_master WHERE web_key=wk)) THEN RAISE EXCEPTION 'Possible duplicate: inspect and link existing master';END IF;
   INSERT INTO gewerkora_erp.partner_master(name,website,name_key,web_key,created_by) VALUES(c.name,c.website,nk,wk,p_actor) RETURNING id INTO mid;
  ELSE
   SELECT * INTO STRICT m FROM gewerkora_erp.partner_master WHERE id=mid FOR UPDATE;
   IF p_action='reuse' THEN
    IF EXISTS(SELECT 1 FROM gewerkora_erp.partner_master_links WHERE master_id=mid AND job_id=p_job) THEN RAISE EXCEPTION 'Already linked';END IF;
    IF EXISTS(SELECT 1 FROM gewerkora_v2.case_candidates x WHERE x.job_id=p_job AND lower(regexp_replace(btrim(x.name),'[[:space:]]+',' ','g'))=m.name_key) THEN RAISE EXCEPTION 'Possible duplicate: link existing candidate';END IF;
    INSERT INTO gewerkora_v2.case_candidates(job_id,name,website,notes,created_by) VALUES(p_job,m.name,m.website,'Aus zentraler Fachbetriebsakte übernommen; neue auftragsbezogene Prüfung erforderlich.',p_actor) RETURNING id INTO cid;
   END IF;
  END IF;
  INSERT INTO gewerkora_erp.partner_master_links(candidate_id,master_id,job_id,actor_id) VALUES(cid,mid,p_job,p_actor);
 ELSIF p_action IN ('contact','certificate','rating') THEN
  SELECT * INTO STRICT m FROM gewerkora_erp.partner_master WHERE id=mid FOR UPDATE;
  eid:=coalesce(nullif(p_data->>'entry_id','')::uuid,gen_random_uuid());
  SELECT * INTO old FROM gewerkora_erp.partner_master_entries WHERE master_id=mid AND entry_id=eid ORDER BY id DESC LIMIT 1;
  IF FOUND AND (old.kind<>p_action OR (p_action='rating' AND old.job_id IS DISTINCT FROM p_job) OR old.id::text IS DISTINCT FROM p_data->>'expected') THEN RAISE EXCEPTION 'Master entry changed' USING ERRCODE='40001';END IF;
  IF NOT FOUND AND coalesce(p_data->>'expected','0')<>'0' THEN RAISE EXCEPTION 'Master entry missing';END IF;
  IF p_action='contact' THEN
   nm:=btrim(coalesce(p_data->>'name',''));em:=btrim(coalesce(p_data->>'email',''));ph:=btrim(coalesce(p_data->>'phone',''));
   IF length(nm) NOT BETWEEN 1 AND 160 OR length(em)>254 OR length(ph)>80 OR length(coalesce(p_data->>'role',''))>120 OR (em<>'' AND em !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$') THEN RAISE EXCEPTION 'Invalid contact';END IF;
   v:=jsonb_build_object('name',nm,'role',coalesce(p_data->>'role',''),'email',em,'phone',ph,'active',p_data->>'active' IS DISTINCT FROM 'no');
  ELSIF p_action='certificate' THEN
   nm:=btrim(coalesce(p_data->>'name',''));d:=(p_data->>'checked_on')::date;exp:=nullif(p_data->>'expires_on','')::date;
   IF length(nm) NOT BETWEEN 1 AND 160 OR d IS NULL OR d>(now() AT TIME ZONE 'Europe/Berlin')::date OR length(btrim(coalesce(p_data->>'evidence',''))) NOT BETWEEN 3 AND 1500 OR coalesce(p_data->>'status','') NOT IN ('recorded','verified','withdrawn') THEN RAISE EXCEPTION 'Certificate evidence required';END IF;
   v:=jsonb_build_object('name',nm,'checked_on',d,'expires_on',exp,'evidence',p_data->>'evidence','status',p_data->>'status');
  ELSE
   IF p_job IS NULL OR NOT EXISTS(SELECT 1 FROM gewerkora_erp.partner_master_links WHERE master_id=mid AND job_id=p_job) THEN RAISE EXCEPTION 'Linked case required';END IF;
   score:=(p_data->>'score')::int;
   IF score IS NULL OR score NOT BETWEEN 1 AND 5 OR length(btrim(coalesce(p_data->>'note',''))) NOT BETWEEN 3 AND 1500 THEN RAISE EXCEPTION 'Rating evidence required';END IF;
   v:=jsonb_build_object('score',score,'note',p_data->>'note');
  END IF;
  INSERT INTO gewerkora_erp.partner_master_entries(master_id,entry_id,kind,job_id,payload,actor_id) VALUES(mid,eid,p_action,CASE WHEN p_action='rating' THEN p_job ELSE NULL END,v,p_actor);
 ELSE RAISE EXCEPTION 'Invalid master action';END IF;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.partner_master.'||p_action,coalesce(p_job,mid));
 RETURN jsonb_build_object('recorded',true,'external_action',false,'master_id',mid,'candidate_id',cid);
END $fn$;

