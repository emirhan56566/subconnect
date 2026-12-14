-- An issued test PDF is pending internal review until the existing owner confirmation event.
CREATE OR REPLACE FUNCTION gewerkora_erp.commission_rows()
 RETURNS TABLE(job_id uuid, title text, stage text, job_status text, plan_gross_cents bigint, legacy_cents bigint, legacy_status text, document_id uuid, document_number text, net_cents bigint, gross_cents bigint, paid_cents bigint, open_cents bigint, commission_state text, mail_state text, conflict boolean)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
with plans as (select distinct on(job_id) job_id,gross_cents from gewerkora_erp.fee_plans order by job_id,id desc),
docs as (select l.job_id,d.id,d.document_number,d.net_cents,d.gross_cents,exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') cancelled,
 exists(select 1 from gewerkora_admin_security.approval_events a where a.target_id=d.id and a.kind='test_invoice_review' and a.outcome='test_review_only') approved,
 coalesce((select sum(p.cents)::bigint from gewerkora_erp.payment_entries p where p.document_id=d.id),0) paid,
 (select e.event from gewerkora_admin_security.invoice_mail_attempts a join gewerkora_admin_security.invoice_mail_events e on e.attempt_id=a.id where a.document_id=d.id order by e.recorded_at desc,e.id desc limit 1) mail
 from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id),
legacy as (select job_id,sum(amount_cents)::bigint amount,case when bool_and(status='paid') then 'paid' when bool_and(status='unpaid') then 'unpaid' else 'review' end status from gewerkora_v2.commissions group by job_id)
select j.id,j.title,coalesce(w.stage,'new'),j.status,p.gross_cents,c.amount,c.status,d.id,d.document_number,d.net_cents,d.gross_cents,d.paid,
 case when d.id is not null and not d.cancelled and (d.approved or d.paid>0) then greatest(d.gross_cents-d.paid,0) end,
 case when d.cancelled then 'cancelled' when d.id is not null and d.paid=d.gross_cents then 'paid' when d.id is not null and d.paid>0 then 'partial' when d.id is not null and not d.approved then 'review_pending' when d.id is not null then 'invoiced' when c.job_id is not null and p.job_id is not null then 'review' when c.job_id is not null then 'legacy' when p.job_id is not null and w.stage='done' then 'closed_planned' when p.job_id is not null then 'planned' else 'missing' end,
 coalesce(d.mail,'not_recorded'), c.job_id is not null and (p.job_id is not null or d.job_id is not null)
from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id left join plans p on p.job_id=j.id left join docs d on d.job_id=j.id left join legacy c on c.job_id=j.id
where j.kind in ('request','sos','direct') and (p.job_id is not null or d.job_id is not null or c.job_id is not null or w.stage='done')
$function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.commission_overview()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 return (with rows as materialized (select x.*,gewerkora_erp.is_pilot_case(x.job_id) pilot from gewerkora_erp.commission_rows() x)
 select jsonb_build_object('test_only',true,'verified_billing',false,
 'planned_gross_cents',coalesce(sum(plan_gross_cents) filter(where not pilot and commission_state in ('planned','closed_planned')),0)::text,
 'pilot_planned_gross_cents',coalesce(sum(plan_gross_cents) filter(where pilot and commission_state in ('planned','closed_planned')),0)::text,
 'pending_review_gross_cents',coalesce(sum(gross_cents) filter(where commission_state='review_pending'),0)::text,
 'invoiced_net_cents',coalesce(sum(net_cents) filter(where commission_state in ('invoiced','partial','paid')),0)::text,
 'invoiced_gross_cents',coalesce(sum(gross_cents) filter(where commission_state in ('invoiced','partial','paid')),0)::text,
 'fully_paid_gross_cents',coalesce(sum(gross_cents) filter(where commission_state='paid'),0)::text,
 'paid_gross_cents',coalesce(sum(paid_cents) filter(where commission_state in ('invoiced','partial','paid')),0)::text,
 'open_gross_cents',coalesce(sum(open_cents),0)::text,
 'closed_missing',count(*) filter(where commission_state='missing'),
 'legacy_count',count(*) filter(where legacy_cents is not null),'conflicts',count(*) filter(where conflict),
 'total',count(*),
 'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.title,x.job_id),'[]'::jsonb) from (select job_id,title,stage,job_status,plan_gross_cents::text plan_gross_cents,legacy_cents::text legacy_cents,legacy_status,document_id,document_number,net_cents::text net_cents,gross_cents::text gross_cents,paid_cents::text paid_cents,open_cents::text open_cents,commission_state,mail_state,conflict,pilot from rows order by title,job_id limit 200)x),
 'unlinked_documents',(select coalesce(jsonb_agg(to_jsonb(x) order by x.document_number),'[]'::jsonb) from (select d.document_number,d.kind,d.gross_cents::text gross_cents,exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') cancelled from gewerkora_billing.test_documents d where d.kind in ('invoice','replacement') and not exists(select 1 from gewerkora_erp.case_invoices l where l.document_id=d.id) order by d.created_at desc limit 100)x))
 from rows);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.invoice_test_action_record(p_job uuid, p_doc uuid, p_mode text, p_expected bigint, p_note text, p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE orig gewerkora_billing.test_documents%rowtype; c gewerkora_billing.test_documents%rowtype; paid bigint; rev bigint; status_rev bigint; prev text; today date:=(now() at time zone 'Europe/Berlin')::date; stream text; body text:='%PDF-1.4'||chr(10); objs text[]; offs integer[]:=array[]::integer[]; i integer; xref integer; label text;
BEGIN
 IF p_actor IS NULL OR p_mode NOT IN ('paid','cancel','withdraw') OR p_note IS NULL OR length(btrim(p_note)) NOT BETWEEN 3 AND 250 THEN RAISE EXCEPTION 'Invalid invoice action'; END IF;
 IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.settings WHERE singleton AND staging_enabled) OR NOT EXISTS(SELECT 1 FROM gewerkora_billing.issuer_profile WHERE singleton AND NOT issuance_enabled) OR NOT EXISTS(SELECT 1 FROM gewerkora_billing.compliance_profile WHERE singleton AND NOT legal_release_enabled AND mediation_fee_policy='one_party_only') THEN RAISE EXCEPTION 'Test-only guard'; END IF;
 PERFORM 1 FROM gewerkora_v2.jobs WHERE id=p_job FOR UPDATE;
 IF NOT FOUND OR gewerkora_erp.is_pilot_case(p_job) OR NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_invoices WHERE job_id=p_job AND document_id=p_doc) THEN RAISE EXCEPTION 'Linked test invoice required'; END IF;
 SELECT * INTO STRICT orig FROM gewerkora_billing.test_documents WHERE id=p_doc FOR UPDATE;
 IF orig.kind NOT IN ('invoice','replacement') OR EXISTS(SELECT 1 FROM gewerkora_billing.test_documents WHERE original_id=p_doc AND kind='cancellation') THEN RAISE EXCEPTION 'Invoice not active'; END IF;
 SELECT coalesce(sum(cents),0),coalesce(max(id),0) INTO paid,rev FROM gewerkora_erp.payment_entries WHERE document_id=p_doc;
 IF rev IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Payment changed; refresh first' USING errcode='40001'; END IF;
 SELECT status,id INTO prev,status_rev FROM gewerkora_admin_security.invoice_status_history WHERE document_id=p_doc ORDER BY id DESC LIMIT 1;
 IF p_mode='paid' THEN
  IF NOT EXISTS(SELECT 1 FROM gewerkora_admin_security.approval_events a WHERE a.target_id=p_doc AND a.kind='test_invoice_review' AND a.outcome='test_review_only') THEN RAISE EXCEPTION 'Approve invoice in order first'; END IF;
  IF paid<0 OR paid>orig.gross_cents THEN RAISE EXCEPTION 'Payment reconciliation required'; END IF;
  IF paid<orig.gross_cents THEN INSERT INTO gewerkora_erp.payment_entries(document_id,actor_id,request_key,cents,effective_on,note) VALUES(p_doc,p_actor,gen_random_uuid(),orig.gross_cents-paid,today,btrim(p_note)); END IF;
  INSERT INTO gewerkora_admin_security.invoice_status_history(document_id,actor_id,previous_status,status,effective_date,note) VALUES(p_doc,p_actor,coalesce(prev,'draft'),'paid',today,btrim(p_note));
  RETURN jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'state','paid');
 END IF;
 IF paid<>0 OR EXISTS(SELECT 1 FROM gewerkora_erp.journal_document_links WHERE document_id=p_doc) THEN RAISE EXCEPTION 'Reconcile payments and journal first'; END IF;
 IF p_mode='withdraw' AND (EXISTS(SELECT 1 FROM gewerkora_admin_security.invoice_mail_attempts WHERE document_id=p_doc) OR coalesce(prev,'draft') IN ('sent','delivered','paid','part_paid','reminder_1','reminder_2','collection')) THEN RAISE EXCEPTION 'Withdrawal only before dispatch'; END IF;
 IF EXISTS(SELECT 1 FROM gewerkora_admin_security.invoice_mail_attempts a WHERE a.document_id=p_doc AND NOT EXISTS(SELECT 1 FROM gewerkora_admin_security.invoice_mail_events e WHERE e.attempt_id=a.id AND e.event IN ('accepted','rejected'))) THEN RAISE EXCEPTION 'Mail attempt requires reconciliation'; END IF;
 label:=case p_mode when 'withdraw' then 'Widerruf vor Versand' else 'Storno' end;
 c:=gewerkora_billing.make_test_document('erp-reverse-'||p_doc::text,'cancellation',-orig.gross_cents,p_doc,NULL,label||': '||btrim(p_note));
 IF c.net_cents IS DISTINCT FROM -orig.net_cents OR c.vat_cents IS DISTINCT FROM -orig.vat_cents THEN RAISE EXCEPTION 'Reversal mismatch'; END IF;
 -- All strings in the PDF are fixed or generated from validated internal numbers.
 stream:='BT /F1 22 Tf 48 780 Td (GEWERKORA - TESTBELEG) Tj 0 -35 Td (Test-Stornobeleg) Tj /F1 12 Tf 0 -36 Td ('||c.document_number||') Tj 0 -22 Td (Original: '||orig.document_number||') Tj 0 -22 Td (Datum: '||c.issue_date::text||') Tj 0 -22 Td ('||label||') Tj 0 -36 Td (Netto EUR: '||to_char(c.net_cents/100.0,'FM9999999990.00')||') Tj 0 -22 Td (USt EUR: '||to_char(c.vat_cents/100.0,'FM9999999990.00')||') Tj 0 -22 Td (Brutto EUR: '||to_char(c.gross_cents/100.0,'FM9999999990.00')||') Tj 0 -45 Td (Nur interne Simulation - keine Kundenrechnung.) Tj ET'||chr(10);
 objs:=array['<< /Type /Catalog /Pages 2 0 R >>','<< /Type /Pages /Kids [3 0 R] /Count 1 >>','<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>','<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>','<< /Length '||octet_length(stream)||' >>'||chr(10)||'stream'||chr(10)||stream||'endstream'];
 FOR i IN 1..array_length(objs,1) LOOP offs:=array_append(offs,octet_length(body));body:=body||i||' 0 obj'||chr(10)||objs[i]||chr(10)||'endobj'||chr(10);END LOOP;
 xref:=octet_length(body);body:=body||'xref'||chr(10)||'0 6'||chr(10)||'0000000000 65535 f '||chr(10);FOREACH i IN ARRAY offs LOOP body:=body||lpad(i::text,10,'0')||' 00000 n '||chr(10);END LOOP;
 INSERT INTO gewerkora_billing.test_artifacts(document_id,format,content) VALUES(c.id,'pdf_preview',convert_to(body||'trailer'||chr(10)||'<< /Size 6 /Root 1 0 R >>'||chr(10)||'startxref'||chr(10)||xref||chr(10)||'%%EOF'||chr(10),'UTF8'));
 INSERT INTO gewerkora_admin_security.invoice_status_history(document_id,actor_id,previous_status,status,effective_date,note) VALUES(p_doc,p_actor,coalesce(prev,'draft'),'cancelled',today,label||': '||btrim(p_note));
 INSERT INTO gewerkora_v2.audit_log(actor,action,entity_id) VALUES(p_actor,'erp.test_invoice.'||p_mode,p_doc);
 RETURN jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'state','cancelled','cancellation_id',c.id);
END $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.write_case(p_job uuid, p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); v_plan gewerkora_erp.fee_plans%rowtype; link gewerkora_erp.case_invoices%rowtype; doc gewerkora_billing.test_documents%rowtype; code text; amount bigint; paid bigint; rev bigint; dt date; today date:=(now() at time zone 'Europe/Berlin')::date; note text; req uuid;
begin
 perform gewerkora_admin_security.require_lease();
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled and mediation_fee_policy='one_party_only') then raise exception 'Test-only guard' using errcode='42501';end if;
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Invalid payload';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Unknown case' using errcode='42501';end if;
 select * into v_plan from gewerkora_erp.fee_plans where job_id=p_job order by id desc limit 1;
 select * into link from gewerkora_erp.case_invoices where job_id=p_job;
 if p_action='fee_plan' then
 if link.document_id is not null then raise exception 'Test invoice already created';end if;
 if coalesce(v_plan.id,0) is distinct from (p_data->>'expected')::bigint then raise exception 'Plan changed' using errcode='40001';end if;
 insert into gewerkora_erp.fee_plans(job_id,actor_id,payer_side,gross_cents,scope,success_condition,due_condition) values(p_job,auth.uid(),p_data->>'payer_side',(p_data->>'gross_cents')::bigint,btrim(p_data->>'scope'),btrim(p_data->>'success_condition'),btrim(p_data->>'due_condition'));
 elsif p_action='make_test_invoice' then
 if p_data->'explicit_test' is distinct from 'true'::jsonb or v_plan.id is null or v_plan.id is distinct from (p_data->>'expected')::bigint or link.document_id is not null then raise exception 'Explicit current simulation required';end if;
 if v_plan.payer_side<>'supplier' then raise exception 'Buyer PDF fixture not yet supported';end if;
 dt:=(p_data->>'due_on')::date;if dt is null or dt<today or dt>today+365 then raise exception 'Invalid test due date';end if;
 code:=(gewerkora_erp.case_number_info(p_job)->>'inquiry_number')||' / '||(gewerkora_erp.case_number_info(p_job)->>'order_number');
 if code is null then raise exception 'Convert inquiry to order before invoicing';end if;
 doc:=gewerkora_billing.make_test_document('erp-case-'||p_job::text,'invoice',v_plan.gross_cents,null,null,null);
 insert into gewerkora_erp.case_invoices(job_id,plan_id,document_id,actor_id,due_on) values(p_job,v_plan.id,doc.id,auth.uid(),dt);
 insert into gewerkora_billing.test_artifacts(document_id,format,content) values(doc.id,'pdf_preview',gewerkora_erp.test_pdf(doc.document_number,code,doc.issue_date,dt,doc.gross_cents,doc.net_cents,doc.vat_cents));
 elsif p_action='link_test_invoice' then
 if gewerkora_erp.case_number_info(p_job)->>'order_number' is null then raise exception 'Convert inquiry to order before linking invoice';end if;
 if p_data->'explicit_test' is distinct from 'true'::jsonb or v_plan.id is null or v_plan.id is distinct from (p_data->>'expected')::bigint or link.document_id is not null or v_plan.payer_side<>'supplier' or gewerkora_erp.is_pilot_case(p_job) then raise exception 'Explicit current test plan required';end if;
 select * into strict doc from gewerkora_billing.test_documents where id=(p_data->>'document_id')::uuid for update;
 dt:=(p_data->>'due_on')::date;
 if doc.kind not in ('invoice','replacement') or doc.gross_cents<>v_plan.gross_cents or dt is null or dt<doc.issue_date or dt>today+365 or exists(select 1 from gewerkora_billing.test_documents c where c.original_id=doc.id and c.kind='cancellation') or exists(select 1 from gewerkora_erp.case_invoices l where l.document_id=doc.id) or not exists(select 1 from gewerkora_billing.test_artifacts a where a.document_id=doc.id and a.format='pdf_preview') then raise exception 'Invoice not eligible for link';end if;
 insert into gewerkora_erp.case_invoices(job_id,plan_id,document_id,actor_id,due_on) values(p_job,v_plan.id,doc.id,auth.uid(),dt);
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),'erp.case.existing_test_invoice_link',p_job);
 elsif p_action='payment' then
 if not exists(select 1 from gewerkora_admin_security.approval_events a where a.target_id=link.document_id and a.kind='test_invoice_review' and a.outcome='test_review_only') then raise exception 'Approve invoice in order first';end if;
 if link.document_id is null or exists(select 1 from gewerkora_billing.test_documents c where c.original_id=link.document_id and c.kind='cancellation') then raise exception 'Active test invoice required';end if;
 select gross_cents into strict amount from gewerkora_billing.test_documents where id=link.document_id;
 select coalesce(sum(cents),0),coalesce(max(id),0) into paid,rev from gewerkora_erp.payment_entries where document_id=link.document_id;
 if rev is distinct from (p_data->>'expected')::bigint then raise exception 'Payment history changed' using errcode='40001';end if;
 dt:=(p_data->>'date')::date;req:=(p_data->>'request_key')::uuid;note:=btrim(p_data->>'note');
 if dt is null or dt>today or req is null or paid+(p_data->>'cents')::bigint not between 0 and amount then raise exception 'Invalid test payment';end if;
 insert into gewerkora_erp.payment_entries(document_id,actor_id,request_key,cents,effective_on,note) values(link.document_id,auth.uid(),req,(p_data->>'cents')::bigint,dt,note);
 elsif p_action='collection' then
 if not exists(select 1 from gewerkora_admin_security.approval_events a where a.target_id=link.document_id and a.kind='test_invoice_review' and a.outcome='test_review_only') then raise exception 'Approve invoice in order first';end if;
 if link.document_id is null or exists(select 1 from gewerkora_billing.test_documents c where c.original_id=link.document_id and c.kind='cancellation') then raise exception 'Active test invoice required';end if;
 select coalesce(max(id),0) into rev from gewerkora_erp.collection_events where document_id=link.document_id;
 if rev is distinct from (p_data->>'expected')::bigint then raise exception 'Collection history changed' using errcode='40001';end if;
 dt:=(p_data->>'date')::date;if dt is null or dt>today then raise exception 'Invalid date';end if;
 insert into gewerkora_erp.collection_events(document_id,actor_id,state,effective_on,note) values(link.document_id,auth.uid(),p_data->>'state',dt,btrim(p_data->>'note'));
 elsif p_action='entry' then
 dt:=(p_data->>'date')::date;
 if dt is null or dt>today+3650 then raise exception 'Invalid entry date';end if;
 insert into gewerkora_erp.case_entries(job_id,actor_id,kind,title,note,event_on) values(p_job,auth.uid(),p_data->>'kind',btrim(p_data->>'title'),btrim(p_data->>'note'),dt);
 else raise exception 'Unsupported action';end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;
