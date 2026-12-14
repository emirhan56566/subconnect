-- Isolated simulation accounting. No actual legal fee claim, payment, invoice issuance or automatic email.
create table gewerkora_erp.fee_plans(
 id bigint generated always as identity primary key,
 job_id uuid not null references gewerkora_v2.jobs(id),
 actor_id uuid not null references auth.users(id),
 payer_side text not null check(payer_side in ('buyer','supplier')),
 gross_cents bigint not null check(gross_cents between 1 and 100000000),
 scope text not null check(length(btrim(scope)) between 3 and 1000),
 success_condition text not null check(length(btrim(success_condition)) between 3 and 1000),
 due_condition text not null check(length(btrim(due_condition)) between 3 and 1000),
 created_at timestamptz not null default now()
);
create index erp_fee_job on gewerkora_erp.fee_plans(job_id,id desc);
create table gewerkora_erp.case_invoices(
 job_id uuid primary key references gewerkora_v2.jobs(id),
 plan_id bigint not null unique references gewerkora_erp.fee_plans(id),
 document_id uuid not null unique references gewerkora_billing.test_documents(id),
 actor_id uuid not null references auth.users(id),
 due_on date not null, created_at timestamptz not null default now()
);
create table gewerkora_erp.payment_entries(
 id bigint generated always as identity primary key,
 document_id uuid not null references gewerkora_erp.case_invoices(document_id),
 actor_id uuid not null references auth.users(id),
 request_key uuid not null unique,
 cents bigint not null check(cents between -100000000 and 100000000 and cents<>0),
 effective_on date not null,
 note text not null check(length(btrim(note)) between 3 and 1000),
 recorded_at timestamptz not null default now()
);
create index erp_payment_doc on gewerkora_erp.payment_entries(document_id,id desc);
create table gewerkora_erp.collection_events(
 id bigint generated always as identity primary key,
 document_id uuid not null references gewerkora_erp.case_invoices(document_id),
 actor_id uuid not null references auth.users(id),
 state text not null check(state in ('none','reminder_1','reminder_2','disputed','collection','resolved')),
 effective_on date not null,
 note text not null check(length(btrim(note)) between 3 and 1000),
 recorded_at timestamptz not null default now()
);
create table gewerkora_erp.case_entries(
 id bigint generated always as identity primary key,
 job_id uuid not null references gewerkora_v2.jobs(id),
 actor_id uuid not null references auth.users(id),
 kind text not null check(kind in ('mediation','document_ref','phone','email_note','meeting','appointment')),
 title text not null check(length(btrim(title)) between 3 and 160),
 note text not null check(length(btrim(note)) between 3 and 2000),
 event_on date not null,
 recorded_at timestamptz not null default now()
);
create index erp_entries_job on gewerkora_erp.case_entries(job_id,id desc);
do $gw$ declare t text;begin
 foreach t in array array['fee_plans','case_invoices','payment_entries','collection_events','case_entries'] loop
 execute format('alter table gewerkora_erp.%I enable row level security',t);
 execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated,service_role',t);
 execute format('create trigger immutable_erp_history before update or delete on gewerkora_erp.%I for each row execute function gewerkora_admin_security.reject_mutation()',t);
 end loop;
end $gw$;
revoke all on all sequences in schema gewerkora_erp from public,anon,authenticated,service_role;
-- Small ASCII PDF renderer exclusively for synthetic values; no user-supplied text enters PDF syntax.
create function gewerkora_erp.test_pdf(p_number text,p_case text,p_issue date,p_due date,p_gross bigint,p_net bigint,p_vat bigint) returns bytea language plpgsql immutable security invoker set search_path=pg_catalog as $gw$
declare stream text; body text:='%PDF-1.4'||chr(10); objs text[]; offs int[]:=array[]::int[]; i int; xref int; gross text; net text; vat text;
begin
 if p_number !~ '^GW-TEST-[0-9]{4}-[0-9]{6}$' or p_case !~ '^GW-V-[0-9]{6,19}$' or p_gross<=0 or p_net<0 or p_vat<0 or p_gross<>p_net+p_vat then raise exception 'Invalid synthetic PDF fields';end if;
 gross:=to_char(p_gross::numeric/100,'FM999999990.00');net:=to_char(p_net::numeric/100,'FM999999990.00');vat:=to_char(p_vat::numeric/100,'FM999999990.00');
 stream:='0.08 0.14 0.20 rg 0 716 595 126 re f'||chr(10)||
 'BT /F2 30 Tf 1 1 1 rg 42 785 Td (GEWERKORA) Tj ET'||chr(10)||
 'BT /F1 12 Tf 1 1 1 rg 42 760 Td (Persoenliche Fachbetriebsvermittlung) Tj ET'||chr(10)||
 'BT /F1 10 Tf 1 1 1 rg 42 740 Td (Bau | Handwerk | Gewerbe) Tj ET'||chr(10)||
 '0.94 0.90 0.81 rg 42 676 511 28 re f'||chr(10)||
 'BT /F2 11 Tf 0.08 0.14 0.20 rg 54 685 Td (TESTBELEG - KEINE GUELTIGE RECHNUNG) Tj ET'||chr(10)||
 'BT /F2 24 Tf 42 642 Td (Musterrechnung) Tj ET'||chr(10)||
 'BT /F1 12 Tf 42 615 Td ('||p_number||') Tj ET'||chr(10)||
 'BT /F1 11 Tf 42 592 Td (Testvorgang: '||p_case||') Tj ET'||chr(10)||
 'BT /F1 11 Tf 42 574 Td (Belegdatum: '||to_char(p_issue,'YYYY-MM-DD')||' | Testfaelligkeit: '||to_char(p_due,'YYYY-MM-DD')||') Tj ET'||chr(10)||
 'BT /F2 10 Tf 42 532 Td (Rechnungssteller - fiktiv) Tj ET'||chr(10)||
 'BT /F1 11 Tf 42 514 Td (Gewerkora Musterbetrieb) Tj ET'||chr(10)||
 'BT /F1 11 Tf 42 496 Td (Musterweg 1, 12345 Musterstadt) Tj ET'||chr(10)||
 'BT /F2 10 Tf 306 532 Td (Empfaenger - fiktiv) Tj ET'||chr(10)||
 'BT /F1 11 Tf 306 514 Td (Muster-Fachbetrieb GmbH) Tj ET'||chr(10)||
 'BT /F1 11 Tf 306 496 Td (Beispielweg 2, 12345 Musterstadt) Tj ET'||chr(10)||
 '0.08 0.14 0.20 rg 42 421 511 28 re f'||chr(10)||
 'BT /F2 11 Tf 1 1 1 rg 54 431 Td (Leistung) Tj ET'||chr(10)||
 'BT /F2 11 Tf 405 431 Td (Betrag EUR) Tj ET'||chr(10)||
 'BT /F1 11 Tf 0.08 0.14 0.20 rg 54 397 Td (Fiktive Vermittlungsleistung) Tj ET'||chr(10)||
 'BT /F1 11 Tf 405 397 Td ('||net||') Tj ET'||chr(10)||
 'BT /F1 11 Tf 306 351 Td (Netto) Tj ET'||chr(10)||
 'BT /F1 11 Tf 405 351 Td ('||net||') Tj ET'||chr(10)||
 'BT /F1 11 Tf 306 330 Td (USt. 19 %) Tj ET'||chr(10)||
 'BT /F1 11 Tf 405 330 Td ('||vat||') Tj ET'||chr(10)||
 '0.91 0.94 0.96 rg 42 279 511 36 re f'||chr(10)||
 'BT /F2 13 Tf 0.08 0.14 0.20 rg 54 292 Td (Gesamtbetrag inkl. USt.) Tj ET'||chr(10)||
 'BT /F2 13 Tf 405 292 Td ('||gross||' EUR) Tj ET'||chr(10)||
 'BT /F2 11 Tf 42 244 Td (Kein Zahlungsanspruch. Keine Zahlung ausloesen.) Tj ET'||chr(10)||
 'BT /F1 10 Tf 42 223 Td (Nur interne technische Simulation. Keine Kundenrechnung.) Tj ET'||chr(10)||
 'BT /F2 12 Tf 42 82 Td (GEWERKORA | Rechnungswesen) Tj ET'||chr(10)||
 'BT /F1 10 Tf 42 65 Td (rechnung@gewerkora.com | gewerkora.com) Tj ET'||chr(10);
 objs:=array['<< /Type /Catalog /Pages 2 0 R >>','<< /Type /Pages /Kids [3 0 R] /Count 1 >>','<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R /F2 5 0 R >> >> /Contents 6 0 R >>','<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>','<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>','<< /Length '||octet_length(stream)||' >>'||chr(10)||'stream'||chr(10)||stream||'endstream'];
 for i in 1..array_length(objs,1) loop offs:=array_append(offs,octet_length(body));body:=body||i||' 0 obj'||chr(10)||objs[i]||chr(10)||'endobj'||chr(10);end loop;
 xref:=octet_length(body);body:=body||'xref'||chr(10)||'0 7'||chr(10)||'0000000000 65535 f '||chr(10);
 foreach i in array offs loop body:=body||lpad(i::text,10,'0')||' 00000 n '||chr(10);end loop;
 return convert_to(body||'trailer'||chr(10)||'<< /Size 7 /Root 1 0 R >>'||chr(10)||'startxref'||chr(10)||xref||chr(10)||'%%EOF'||chr(10),'UTF8');
end $gw$;
create function gewerkora_erp.case_data(p_job uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); i record; p record; paid bigint; rev bigint; col jsonb;
begin
 if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Unknown case' using errcode='42501';end if;
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 select f.id::text revision,f.payer_side,f.gross_cents::text,f.scope,f.success_condition,f.due_condition,f.created_at into p from gewerkora_erp.fee_plans f where job_id=p_job order by id desc limit 1;
 select l.document_id,d.document_number,l.due_on,d.gross_cents::text as gross_cents,d.net_cents::text as net_cents,d.vat_cents::text as vat_cents,d.issue_date into i from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id where l.job_id=p_job;
 select coalesce(sum(cents),0),coalesce(max(id),0) into paid,rev from gewerkora_erp.payment_entries where document_id=i.document_id;
 select to_jsonb(x) into col from (select state,note,effective_on,id::text revision from gewerkora_erp.collection_events where document_id=i.document_id order by id desc limit 1)x;
 return jsonb_build_object('locked',false,'test_only',true,'job_id',p_job,'reference',(select gewerkora_erp.ref_code(kind,serial) from gewerkora_erp.references where kind='case' and entity_id=p_job),'plan',case when p.revision is not null then to_jsonb(p) else null end,'invoice',case when i.document_id is not null then to_jsonb(i) else null end,'paid_cents',paid::text,'payment_revision',rev::text,'open_cents',case when i.document_id is not null then (i.gross_cents::bigint-paid)::text else null end,'collection',col,
 'payments',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select id,cents::text,effective_on,note,recorded_at from gewerkora_erp.payment_entries where document_id=i.document_id order by id desc limit 20)x),
 'entries',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select id,kind,title,note,event_on,recorded_at from gewerkora_erp.case_entries where job_id=p_job order by id desc limit 50)x));
end $gw$;
create function gewerkora_erp.write_case(p_job uuid,p_action text,p_data jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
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
create function gewerkora_erp.overview() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 return jsonb_build_object('locked',false,'test_only',true,
 'counts',jsonb_build_object('cases',(select count(*) from gewerkora_v2.jobs where kind in ('request','sos','direct')),'customers',(select count(*) from gewerkora_v2.customer_profiles),'companies',(select count(*) from gewerkora_v2.companies),'active_staff',(select count(*) from gewerkora_v2.staff_members where active),'plans',(select count(distinct job_id) from gewerkora_erp.fee_plans),'invoices',(select count(*) from gewerkora_erp.case_invoices)),
 'finance',(with v as(select d.gross_cents,coalesce((select sum(cents) from gewerkora_erp.payment_entries where document_id=d.id),0) paid,l.due_on from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id) select jsonb_build_object('gross_cents',coalesce(sum(gross_cents),0)::text,'paid_cents',coalesce(sum(paid),0)::text,'open_cents',coalesce(sum(gross_cents-paid),0)::text,'overdue_cents',coalesce(sum(gross_cents-paid) filter(where due_on<today),0)::text) from v),
 'calendar',(select coalesce(jsonb_agg(to_jsonb(x) order by x.due_on,x.title),'[]'::jsonb) from (
 select * from (select t.job_id,t.title,t.due_on,'task'::text kind from gewerkora_v2.case_tasks t where t.done_at is null and t.due_on is not null
 union all select w.job_id,coalesce(nullif(w.next_action,''),'Wiedervorlage'),w.followup_on,'followup' from gewerkora_v2.case_work w where w.stage<>'done' and w.followup_on is not null
 union all select e.job_id,e.title,e.event_on,'appointment' from gewerkora_erp.case_entries e where e.kind='appointment' and e.event_on>=today
 union all select l.job_id,'Testrechnung faellig',l.due_on,'invoice_due' from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id where d.gross_cents>coalesce((select sum(cents) from gewerkora_erp.payment_entries where document_id=d.id),0)) all_rows order by due_on,title limit 200)x));
end $gw$;
revoke all on function gewerkora_erp.test_pdf(text,text,date,date,bigint,bigint,bigint),gewerkora_erp.case_data(uuid),gewerkora_erp.write_case(uuid,text,jsonb),gewerkora_erp.overview() from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.case_data(uuid),gewerkora_erp.write_case(uuid,text,jsonb),gewerkora_erp.overview() to authenticated;
create function public.gw_erp_case_data(p_job uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.case_data(p_job) $gw$;
create function public.gw_erp_write_case(p_job uuid,p_action text,p_data jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.write_case(p_job,p_action,p_data) $gw$;
create function public.gw_erp_overview() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.overview() $gw$;
revoke all on function public.gw_erp_case_data(uuid),public.gw_erp_write_case(uuid,text,jsonb),public.gw_erp_overview() from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_case_data(uuid),public.gw_erp_write_case(uuid,text,jsonb),public.gw_erp_overview() to authenticated;
