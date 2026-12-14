-- Owner-only manual creation, all external processing remains disabled.
CREATE FUNCTION gewerkora_erp.manual_case_contacts() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN
 RETURN (SELECT coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) FROM (SELECT c.job_id,c.contact_name,j.title FROM gewerkora_v2.request_contacts c JOIN gewerkora_v2.jobs j ON j.id=c.job_id WHERE j.kind IN ('request','sos','direct') AND NOT gewerkora_erp.is_pilot_case(j.id) ORDER BY j.created_at DESC LIMIT 100)x);
END $fn$;
CREATE FUNCTION gewerkora_erp.manual_case_create_record(p_id uuid,p_data jsonb,p_actor uuid) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
DECLARE typ text:=p_data->>'type'; name text:=btrim(coalesce(p_data->>'name','')); em text:=nullif(lower(btrim(coalesce(p_data->>'email',''))),''); phone text:=nullif(btrim(coalesce(p_data->>'phone','')),''); src uuid:=nullif(p_data->>'contact_job','')::uuid; amount bigint:=nullif(p_data->>'budget_cents','')::bigint; fee bigint:=nullif(p_data->>'fee_cents','')::bigint; existing gewerkora_v2.request_contacts%rowtype;
BEGIN
 IF p_actor IS NULL OR p_id IS NULL OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR length(p_data::text)>16000 OR p_data->'test' IS DISTINCT FROM 'true'::jsonb OR typ NOT IN ('inquiry','order') OR typ IS NULL THEN RAISE EXCEPTION 'Manual test inquiry/order required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.settings WHERE singleton AND staging_enabled) OR NOT EXISTS(SELECT 1 FROM gewerkora_billing.issuer_profile WHERE singleton AND NOT issuance_enabled) THEN RAISE EXCEPTION 'Test gate closed';END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(p_id::text,0));
 IF EXISTS(SELECT 1 FROM gewerkora_v2.jobs WHERE id=p_id) THEN
  IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.audit_log WHERE entity_id=p_id AND actor=p_actor AND action='erp.manual_case.'||typ) THEN RAISE EXCEPTION 'Request key conflict';END IF;
  RETURN gewerkora_erp.case_number_info(p_id)||jsonb_build_object('id',p_id,'recorded',true,'test_only',true,'external_action',false,'replayed',true);
 END IF;
 IF src IS NOT NULL THEN
  SELECT c.* INTO STRICT existing FROM gewerkora_v2.request_contacts c JOIN gewerkora_v2.jobs j ON j.id=c.job_id WHERE c.job_id=src AND j.kind IN ('request','sos','direct') AND NOT gewerkora_erp.is_pilot_case(j.id);
  name:=existing.contact_name;em:=existing.contact_email;phone:=existing.contact_phone;
 END IF;
 IF length(name) NOT BETWEEN 1 AND 150 OR (em IS NULL AND phone IS NULL) OR (em IS NOT NULL AND (length(em)>254 OR em !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$')) OR (phone IS NOT NULL AND length(phone) NOT BETWEEN 5 AND 40) THEN RAISE EXCEPTION 'Invalid contact'; END IF;
 IF p_data->>'sector' NOT IN ('construction','transport','it','cleaning','industry','garden','courier','translation','support','services','other') OR length(btrim(coalesce(p_data->>'title',''))) NOT BETWEEN 1 AND 120 OR length(btrim(coalesce(p_data->>'region',''))) NOT BETWEEN 1 AND 150 OR length(btrim(coalesce(p_data->>'description',''))) NOT BETWEEN 1 AND 2000 OR length(coalesce(p_data->>'note',''))>2000 THEN RAISE EXCEPTION 'Invalid project data'; END IF;
 INSERT INTO gewerkora_v2.jobs(id,kind,title,sector,region,public_description,budget_cents,fee_bps,status) VALUES(p_id,'request',btrim(p_data->>'title'),p_data->>'sector',btrim(p_data->>'region'),btrim(p_data->>'description'),amount,1,'pending');
 INSERT INTO gewerkora_v2.request_contacts(job_id,contact_name,contact_email,contact_phone) VALUES(p_id,name,em,phone);
 INSERT INTO gewerkora_v2.case_work(job_id,stage,priority,next_action,followup_on,updated_by) VALUES(p_id,'new',coalesce(nullif(p_data->>'priority',''),'normal'),'Intern erfasst',nullif(p_data->>'followup_on','')::date,p_actor) ON CONFLICT(job_id) DO UPDATE SET followup_on=excluded.followup_on,priority=excluded.priority,updated_by=excluded.updated_by,next_action=excluded.next_action;
 IF length(btrim(coalesce(p_data->>'note','')))>0 THEN INSERT INTO gewerkora_v2.case_notes(job_id,body,actor) VALUES(p_id,btrim(p_data->>'note'),p_actor);END IF;
 IF fee IS NOT NULL THEN
  INSERT INTO gewerkora_erp.fee_plans(job_id,actor_id,payer_side,gross_cents,scope,success_condition,due_condition) VALUES(p_id,p_actor,p_data->>'payer_side',fee,btrim(p_data->>'scope'),btrim(p_data->>'success_condition'),btrim(p_data->>'due_condition'));
 END IF;
 PERFORM gewerkora_erp.issue_case_number(p_id,'inquiry','intake');
 IF typ='order' THEN PERFORM gewerkora_erp.issue_case_number(p_id,'order','owner_conversion');END IF;
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.manual_case.'||typ,p_id);
 RETURN gewerkora_erp.case_number_info(p_id)||jsonb_build_object('id',p_id,'recorded',true,'test_only',true,'external_action',false);
END $fn$;
CREATE FUNCTION gewerkora_erp.manual_case_create(p_id uuid,p_data jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sid uuid:=gewerkora_admin_security.require_lease();
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Owner required'; END IF;
 RETURN gewerkora_erp.manual_case_create_record(p_id,p_data,auth.uid());
END $fn$;
CREATE FUNCTION public.gw_erp_manual_case_contacts() RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.manual_case_contacts() $fn$;
CREATE FUNCTION public.gw_erp_manual_case_create(p_id uuid,p_data jsonb) RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $fn$ SELECT gewerkora_erp.manual_case_create(p_id,p_data) $fn$;
REVOKE ALL ON FUNCTION gewerkora_erp.manual_case_create_record(uuid,jsonb,uuid) FROM public,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION gewerkora_erp.manual_case_create(uuid,jsonb),gewerkora_erp.manual_case_contacts(),public.gw_erp_manual_case_create(uuid,jsonb),public.gw_erp_manual_case_contacts() FROM public,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION gewerkora_erp.manual_case_create(uuid,jsonb),gewerkora_erp.manual_case_contacts(),public.gw_erp_manual_case_create(uuid,jsonb),public.gw_erp_manual_case_contacts() TO authenticated;

CREATE OR REPLACE FUNCTION gewerkora_erp.case_data(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.owner_session(); i record; p record; paid bigint; rev bigint; col jsonb;
begin
 if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Unknown case' using errcode='42501';end if;
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 select f.id::text revision,f.payer_side,f.gross_cents::text,f.scope,f.success_condition,f.due_condition,f.created_at into p from gewerkora_erp.fee_plans f where job_id=p_job order by id desc limit 1;
 select l.document_id,d.document_number,l.due_on,exists(select 1 from gewerkora_admin_security.approval_events a where a.target_id=d.id and a.kind='test_invoice_review' and a.outcome='test_review_only') approved,d.gross_cents::text as gross_cents,d.net_cents::text as net_cents,d.vat_cents::text as vat_cents,d.issue_date,exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') cancelled into i from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id where l.job_id=p_job;
 select coalesce(sum(cents),0),coalesce(max(id),0) into paid,rev from gewerkora_erp.payment_entries where document_id=i.document_id;
 select to_jsonb(x) into col from (select state,note,effective_on,id::text revision from gewerkora_erp.collection_events where document_id=i.document_id order by id desc limit 1)x;
 return jsonb_build_object('locked',false,'test_only',true,'job_id',p_job,'reference',(select gewerkora_erp.ref_code(kind,serial) from gewerkora_erp.references where kind='case' and entity_id=p_job),'plan',case when p.revision is not null then to_jsonb(p) else null end,'invoice',case when i.document_id is not null then to_jsonb(i) else null end,'paid_cents',paid::text,'available_documents',case when i.document_id is null and p.revision is not null and p.payer_side='supplier' and not gewerkora_erp.is_pilot_case(p_job) then (select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (select d.id,d.document_number,d.issue_date,d.gross_cents::text gross_cents from gewerkora_billing.test_documents d where d.kind in ('invoice','replacement') and d.gross_cents=p.gross_cents::bigint and not exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') and not exists(select 1 from gewerkora_erp.case_invoices l where l.document_id=d.id) and exists(select 1 from gewerkora_billing.test_artifacts a where a.document_id=d.id and a.format='pdf_preview') order by d.created_at desc limit 100)x) else '[]'::jsonb end,'payment_revision',rev::text,'open_cents',case when i.document_id is not null and not i.cancelled then (i.gross_cents::bigint-paid)::text else null end,'collection',col,
 'payments',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select id,cents::text,effective_on,note,recorded_at from gewerkora_erp.payment_entries where document_id=i.document_id order by id desc limit 20)x),
 'entries',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select id,kind,title,note,event_on,recorded_at from gewerkora_erp.case_entries where job_id=p_job order by id desc limit 50)x));
end $function$;
