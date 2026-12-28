-- Explicit archive linking, cancellation safeguards, and separate real inquiry planning totals.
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
 select l.document_id,d.document_number,l.due_on,d.gross_cents::text as gross_cents,d.net_cents::text as net_cents,d.vat_cents::text as vat_cents,d.issue_date,exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') cancelled into i from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id where l.job_id=p_job;
 select coalesce(sum(cents),0),coalesce(max(id),0) into paid,rev from gewerkora_erp.payment_entries where document_id=i.document_id;
 select to_jsonb(x) into col from (select state,note,effective_on,id::text revision from gewerkora_erp.collection_events where document_id=i.document_id order by id desc limit 1)x;
 return jsonb_build_object('locked',false,'test_only',true,'job_id',p_job,'reference',(select gewerkora_erp.ref_code(kind,serial) from gewerkora_erp.references where kind='case' and entity_id=p_job),'plan',case when p.revision is not null then to_jsonb(p) else null end,'invoice',case when i.document_id is not null then to_jsonb(i) else null end,'paid_cents',paid::text,'available_documents',case when i.document_id is null and p.revision is not null and p.payer_side='supplier' and not gewerkora_erp.is_pilot_case(p_job) then (select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (select d.id,d.document_number,d.issue_date,d.gross_cents::text gross_cents from gewerkora_billing.test_documents d where d.kind in ('invoice','replacement') and d.gross_cents=p.gross_cents::bigint and not exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') and not exists(select 1 from gewerkora_erp.case_invoices l where l.document_id=d.id) and exists(select 1 from gewerkora_billing.test_artifacts a where a.document_id=d.id and a.format='pdf_preview') order by d.created_at desc limit 100)x) else '[]'::jsonb end,'payment_revision',rev::text,'open_cents',case when i.document_id is not null and not i.cancelled then (i.gross_cents::bigint-paid)::text else null end,'collection',col,
 'payments',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select id,cents::text,effective_on,note,recorded_at from gewerkora_erp.payment_entries where document_id=i.document_id order by id desc limit 20)x),
 'entries',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select id,kind,title,note,event_on,recorded_at from gewerkora_erp.case_entries where job_id=p_job order by id desc limit 50)x));
end $function$;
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
 select gewerkora_erp.ref_code(kind,serial) into strict code from gewerkora_erp.references where kind='case' and entity_id=p_job;
 doc:=gewerkora_billing.make_test_document('erp-case-'||p_job::text,'invoice',v_plan.gross_cents,null,null,null);
 insert into gewerkora_erp.case_invoices(job_id,plan_id,document_id,actor_id,due_on) values(p_job,v_plan.id,doc.id,auth.uid(),dt);
 insert into gewerkora_billing.test_artifacts(document_id,format,content) values(doc.id,'pdf_preview',gewerkora_erp.test_pdf(doc.document_number,code,doc.issue_date,dt,doc.gross_cents,doc.net_cents,doc.vat_cents));
 elsif p_action='link_test_invoice' then
 if p_data->'explicit_test' is distinct from 'true'::jsonb or v_plan.id is null or v_plan.id is distinct from (p_data->>'expected')::bigint or link.document_id is not null or v_plan.payer_side<>'supplier' or gewerkora_erp.is_pilot_case(p_job) then raise exception 'Explicit current test plan required';end if;
 select * into strict doc from gewerkora_billing.test_documents where id=(p_data->>'document_id')::uuid for update;
 dt:=(p_data->>'due_on')::date;
 if doc.kind not in ('invoice','replacement') or doc.gross_cents<>v_plan.gross_cents or dt is null or dt<doc.issue_date or dt>today+365 or exists(select 1 from gewerkora_billing.test_documents c where c.original_id=doc.id and c.kind='cancellation') or exists(select 1 from gewerkora_erp.case_invoices l where l.document_id=doc.id) or not exists(select 1 from gewerkora_billing.test_artifacts a where a.document_id=doc.id and a.format='pdf_preview') then raise exception 'Invoice not eligible for link';end if;
 insert into gewerkora_erp.case_invoices(job_id,plan_id,document_id,actor_id,due_on) values(p_job,v_plan.id,doc.id,auth.uid(),dt);
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),'erp.case.existing_test_invoice_link',p_job);
 elsif p_action='payment' then
 if link.document_id is null or exists(select 1 from gewerkora_billing.test_documents c where c.original_id=link.document_id and c.kind='cancellation') then raise exception 'Active test invoice required';end if;
 select gross_cents into strict amount from gewerkora_billing.test_documents where id=link.document_id;
 select coalesce(sum(cents),0),coalesce(max(id),0) into paid,rev from gewerkora_erp.payment_entries where document_id=link.document_id;
 if rev is distinct from (p_data->>'expected')::bigint then raise exception 'Payment history changed' using errcode='40001';end if;
 dt:=(p_data->>'date')::date;req:=(p_data->>'request_key')::uuid;note:=btrim(p_data->>'note');
 if dt is null or dt>today or req is null or paid+(p_data->>'cents')::bigint not between 0 and amount then raise exception 'Invalid test payment';end if;
 insert into gewerkora_erp.payment_entries(document_id,actor_id,request_key,cents,effective_on,note) values(link.document_id,auth.uid(),req,(p_data->>'cents')::bigint,dt,note);
 elsif p_action='collection' then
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
CREATE OR REPLACE FUNCTION gewerkora_erp.case_journal_proposals(p_job uuid)
 RETURNS TABLE(source_key text, document_id uuid, document_number text, booked_on date, description text, debit text, credit text, cents bigint, posted boolean)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
with doc as (
 select d.* from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id
 where l.job_id=p_job and d.kind in ('invoice','replacement') and not exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation')
), proposed as (
 select 'invoice:'||d.id||':net' source_key,d.id document_id,d.document_number,d.issue_date booked_on,'Test-Vermittlungserlös'::text description,'receivable'::text debit,'income'::text credit,d.net_cents cents from doc d where d.net_cents>0
 union all select 'invoice:'||d.id||':vat',d.id,d.document_number,d.issue_date,'Test-Ausgangssteuer','receivable','tax_test',d.vat_cents from doc d where d.vat_cents>0
 union all select 'payment:'||p.id::text,d.id,d.document_number,p.effective_on,'Testzahlung / Zahlungskorrektur',case when p.cents>0 then 'cash_test' else 'receivable' end,case when p.cents>0 then 'receivable' else 'cash_test' end,abs(p.cents)::bigint from doc d join gewerkora_erp.payment_entries p on p.document_id=d.id
)
select x.*,exists(select 1 from gewerkora_erp.journal_document_links l where l.source_key=x.source_key) from proposed x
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
 'invoiced_net_cents',coalesce(sum(net_cents) filter(where commission_state in ('invoiced','partial','paid')),0)::text,
 'invoiced_gross_cents',coalesce(sum(gross_cents) filter(where commission_state in ('invoiced','partial','paid')),0)::text,
 'paid_gross_cents',coalesce(sum(paid_cents) filter(where commission_state in ('invoiced','partial','paid')),0)::text,
 'open_gross_cents',coalesce(sum(open_cents),0)::text,
 'closed_missing',count(*) filter(where commission_state='missing'),
 'legacy_count',count(*) filter(where legacy_cents is not null),'conflicts',count(*) filter(where conflict),
 'total',count(*),
 'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.title,x.job_id),'[]'::jsonb) from (select job_id,title,stage,job_status,plan_gross_cents::text plan_gross_cents,legacy_cents::text legacy_cents,legacy_status,document_id,document_number,net_cents::text net_cents,gross_cents::text gross_cents,paid_cents::text paid_cents,open_cents::text open_cents,commission_state,mail_state,conflict,pilot from rows order by title,job_id limit 200)x),
 'unlinked_documents',(select coalesce(jsonb_agg(to_jsonb(x) order by x.document_number),'[]'::jsonb) from (select d.document_number,d.kind,d.gross_cents::text gross_cents,exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') cancelled from gewerkora_billing.test_documents d where d.kind in ('invoice','replacement') and not exists(select 1 from gewerkora_erp.case_invoices l where l.document_id=d.id) order by d.created_at desc limit 100)x))
 from rows);
end $function$;