create or replace function gewerkora_erp.write_case(p_job uuid,p_action text,p_data jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); v_plan gewerkora_erp.fee_plans%rowtype; link gewerkora_erp.case_invoices%rowtype; doc gewerkora_billing.test_documents%rowtype; code text; amount bigint; paid bigint; rev bigint; dt date; today date:=(now() at time zone 'Europe/Berlin')::date; note text; req uuid;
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
 elsif p_action='payment' then
 if link.document_id is null then raise exception 'Test invoice required';end if;
 select gross_cents into strict amount from gewerkora_billing.test_documents where id=link.document_id;
 select coalesce(sum(cents),0),coalesce(max(id),0) into paid,rev from gewerkora_erp.payment_entries where document_id=link.document_id;
 if rev is distinct from (p_data->>'expected')::bigint then raise exception 'Payment history changed' using errcode='40001';end if;
 dt:=(p_data->>'date')::date;req:=(p_data->>'request_key')::uuid;note:=btrim(p_data->>'note');
 if dt is null or dt>today or req is null or paid+(p_data->>'cents')::bigint not between 0 and amount then raise exception 'Invalid test payment';end if;
 insert into gewerkora_erp.payment_entries(document_id,actor_id,request_key,cents,effective_on,note) values(link.document_id,auth.uid(),req,(p_data->>'cents')::bigint,dt,note);
 elsif p_action='collection' then
 if link.document_id is null then raise exception 'Test invoice required';end if;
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
end $gw$;
