-- Owner-only internal registry. Registered marketplace accounts are not created or modified.
CREATE TABLE gewerkora_erp.partner_master (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text NOT NULL CHECK(length(btrim(name)) BETWEEN 1 AND 160),
 website text NOT NULL DEFAULT '' CHECK(length(website)<=500),
 name_key text NOT NULL, web_key text NOT NULL DEFAULT '', created_by uuid NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(name_key,web_key)
);
CREATE TABLE gewerkora_erp.partner_master_links (
 candidate_id uuid PRIMARY KEY REFERENCES gewerkora_v2.case_candidates(id) ON DELETE CASCADE,
 master_id uuid NOT NULL REFERENCES gewerkora_erp.partner_master(id),
 job_id uuid NOT NULL REFERENCES gewerkora_v2.jobs(id) ON DELETE CASCADE,
 actor_id uuid NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(master_id,job_id)
);
CREATE TABLE gewerkora_erp.partner_master_entries (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 master_id uuid NOT NULL REFERENCES gewerkora_erp.partner_master(id),
 entry_id uuid NOT NULL, kind text NOT NULL CHECK(kind IN ('contact','certificate','rating')),
 job_id uuid REFERENCES gewerkora_v2.jobs(id) ON DELETE SET NULL,
 payload jsonb NOT NULL CHECK(jsonb_typeof(payload)='object' AND length(payload::text)<=6000),
 actor_id uuid NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX partner_master_entry_idx ON gewerkora_erp.partner_master_entries(master_id,entry_id,id DESC);
ALTER TABLE gewerkora_erp.partner_master ENABLE ROW LEVEL SECURITY;
ALTER TABLE gewerkora_erp.partner_master_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE gewerkora_erp.partner_master_entries ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON gewerkora_erp.partner_master,gewerkora_erp.partner_master_links,gewerkora_erp.partner_master_entries FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION gewerkora_erp.partner_master_read_record(p_job uuid,p_query text,p_master uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
DECLARE q text:=left(lower(btrim(coalesce(p_query,''))),100);
BEGIN
 IF p_job IS NOT NULL AND NOT EXISTS(SELECT 1 FROM gewerkora_v2.jobs WHERE id=p_job AND kind IN ('request','sos','direct')) THEN RAISE EXCEPTION 'Case required';END IF;
 RETURN jsonb_build_object('internal_only',true,'job_id',p_job,
 'rows',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.name),'[]') FROM (SELECT m.id,m.name,m.website,(SELECT count(*) FROM gewerkora_erp.partner_master_links l WHERE l.master_id=m.id) case_count FROM gewerkora_erp.partner_master m WHERE q='' OR strpos(lower(m.name||' '||m.website),q)>0 ORDER BY m.name,m.id LIMIT 100)x),
 'links',(SELECT coalesce(jsonb_agg(to_jsonb(x)),'[]') FROM (SELECT l.candidate_id,l.master_id,m.name FROM gewerkora_erp.partner_master_links l JOIN gewerkora_erp.partner_master m ON m.id=l.master_id WHERE l.job_id=p_job)x),
 'detail',(SELECT jsonb_build_object('id',m.id,'name',m.name,'website',m.website,
 'entries',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.id DESC),'[]') FROM (SELECT DISTINCT ON(e.entry_id) e.id::text,e.entry_id,e.kind,e.job_id,e.payload,e.created_at FROM gewerkora_erp.partner_master_entries e WHERE e.master_id=m.id ORDER BY e.entry_id,e.id DESC LIMIT 200)x),
 'cases',(SELECT coalesce(jsonb_agg(to_jsonb(x)),'[]') FROM (SELECT j.id,j.title,j.status,l.candidate_id,(SELECT code FROM gewerkora_erp.case_numbers n WHERE n.job_id=j.id AND kind='order' LIMIT 1) order_number FROM gewerkora_erp.partner_master_links l JOIN gewerkora_v2.jobs j ON j.id=l.job_id WHERE l.master_id=m.id ORDER BY j.created_at DESC LIMIT 100)x)) FROM gewerkora_erp.partner_master m WHERE m.id=p_master));
END $fn$;

CREATE FUNCTION gewerkora_erp.partner_master_write_record(p_job uuid,p_master uuid,p_action text,p_data jsonb,p_actor uuid) RETURNS jsonb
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
  IF FOUND AND (old.kind<>p_action OR old.id::text IS DISTINCT FROM p_data->>'expected') THEN RAISE EXCEPTION 'Master entry changed' USING ERRCODE='40001';END IF;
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

CREATE FUNCTION gewerkora_erp.partner_master_read(p_job uuid,p_query text,p_master uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.partner_master_read_record(p_job,p_query,p_master);END $fn$;
CREATE FUNCTION gewerkora_erp.partner_master_write(p_job uuid,p_master uuid,p_action text,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease(); BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required';END IF;RETURN gewerkora_erp.partner_master_write_record(p_job,p_master,p_action,p_data,auth.uid());END $fn$;
CREATE FUNCTION public.gw_erp_partner_master_read(p_job uuid,p_query text,p_master uuid) RETURNS jsonb
LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.partner_master_read(p_job,p_query,p_master) $fn$;
CREATE FUNCTION public.gw_erp_partner_master_write(p_job uuid,p_master uuid,p_action text,p_data jsonb) RETURNS jsonb
LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.partner_master_write(p_job,p_master,p_action,p_data) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.partner_master_read_record(uuid,text,uuid),gewerkora_erp.partner_master_write_record(uuid,uuid,text,jsonb,uuid),gewerkora_erp.partner_master_read(uuid,text,uuid),gewerkora_erp.partner_master_write(uuid,uuid,text,jsonb),public.gw_erp_partner_master_read(uuid,text,uuid),public.gw_erp_partner_master_write(uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.partner_master_read(uuid,text,uuid),gewerkora_erp.partner_master_write(uuid,uuid,text,jsonb),public.gw_erp_partner_master_read(uuid,text,uuid),public.gw_erp_partner_master_write(uuid,uuid,text,jsonb) TO authenticated;
