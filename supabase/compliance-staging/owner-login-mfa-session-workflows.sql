-- Login MFA remains mandatory; normal test writes use the existing bounded owner lease.
CREATE OR REPLACE FUNCTION gewerkora_admin_security.case_contact_add(p_job uuid, p_name text, p_company text, p_address text, p_phone text, p_email text, p_note text, p_expected bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); v bigint; n bigint;
begin
 perform gewerkora_admin_security.require_lease();
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Unknown mediation case' using errcode='42501';end if;
 select max(id) into v from gewerkora_admin_security.case_contact_history where job_id=p_job;
 if coalesce(v,0) is distinct from p_expected then raise exception 'Contact annotation changed; refresh' using errcode='40001';end if;
 if p_email is not null and btrim(p_email)<>'' and btrim(p_email)!~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' then raise exception 'Invalid internal email';end if;
 insert into gewerkora_admin_security.case_contact_history(job_id,actor_id,name,company,address,phone,email,note) values(p_job,auth.uid(),btrim(coalesce(p_name,'')),btrim(coalesce(p_company,'')),btrim(coalesce(p_address,'')),btrim(coalesce(p_phone,'')),btrim(coalesce(p_email,'')),btrim(p_note)) returning id into n;
 return jsonb_build_object('recorded',true,'revision',n::text,'verified_identity_changed',false,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_admin_security.confirm_approval(p_intent uuid, p_hash text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); i gewerkora_admin_security.approval_intents%rowtype; cur jsonb; out_kind text; last_totp numeric;
begin
 perform gewerkora_admin_security.require_lease();
 select * into strict i from gewerkora_admin_security.approval_intents where id=p_intent for update;
 if i.actor_id is distinct from auth.uid() or i.session_id is distinct from sid or i.expires_at<=now() or i.payload_hash is distinct from p_hash then raise exception 'Invalid approval intent' using errcode='42501';end if;

 if exists(select 1 from gewerkora_admin_security.approval_events where intent_id=i.id) then raise exception 'Approval already consumed' using errcode='23505';end if;
 if i.kind in ('quality_clear','quality_suspend') then
 perform 1 from gewerkora_quality.scopes where id=i.target_id for update;
 perform 1 from gewerkora_v2.companies where id=(select company_id from gewerkora_quality.scopes where id=i.target_id) for update;
 end if;
 cur:=gewerkora_admin_security.approval_payload(i.kind,i.target_id,i.payload->>'reason');
 if cur is distinct from i.payload then raise exception 'Approval payload changed' using errcode='42501';end if;
 if i.kind='test_invoice_review' then out_kind:='test_review_only';
 else perform gewerkora_quality.decide(auth.uid(),i.target_id,case when i.kind='quality_clear' then 'cleared' else 'suspended' end,i.payload->>'reason');out_kind:='staging_quality_decision';end if;
 insert into gewerkora_admin_security.approval_events(intent_id,actor_id,kind,target_id,payload_hash,outcome) values(i.id,auth.uid(),i.kind,i.target_id,i.payload_hash,out_kind);
 return jsonb_build_object('accepted',true,'outcome',out_kind,'invoice_sent',false,'production_eligible',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_admin_security.invoice_mail_consume(p_preview uuid, p_hash text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); p gewerkora_admin_security.invoice_mail_previews%rowtype; a uuid; last_totp numeric; bytes bytea;
begin
 perform gewerkora_admin_security.require_lease();
 select * into strict p from gewerkora_admin_security.invoice_mail_previews where id=p_preview for update;
 if p.actor_id is distinct from auth.uid() or p.session_id is distinct from sid or p.expires_at<=now() or p.payload_hash is distinct from p_hash then raise exception 'Invalid mail preview' using errcode='42501';end if;

 if gewerkora_admin_security.invoice_mail_payload(p.document_id) is distinct from p.payload then raise exception 'Mail preview changed' using errcode='42501';end if;
 select content into strict bytes from gewerkora_billing.test_artifacts where document_id=p.document_id and format='pdf_preview';
 if encode(sha256(bytes),'hex') is distinct from p.payload->>'pdf_sha256' then raise exception 'Attachment changed' using errcode='42501';end if;
 insert into gewerkora_admin_security.invoice_mail_attempts(preview_id,document_id,actor_id) values(p.id,p.document_id,auth.uid()) returning id into a;
 return jsonb_build_object('attempt_id',a,'payload',p.payload,'pdf_base64',replace(encode(bytes,'base64'),chr(10),''));
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_admin_security.invoice_status_add(p_document uuid, p_status text, p_date date, p_note text, p_expected bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); prev text; rev bigint; new_id bigint;
begin
 perform gewerkora_admin_security.require_lease();
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only gate closed' using errcode='42501';end if;
 perform 1 from gewerkora_billing.test_documents where id=p_document and document_number ~ '^GW-TEST-[0-9]{4}-[0-9]{6}$' for update;
 if not found then raise exception 'Test document required' using errcode='42501';end if;
 if p_date is null or p_date>(now() at time zone 'Europe/Berlin')::date or p_note is null or length(btrim(p_note)) not between 3 and 1000 or p_status is null or p_status not in ('draft','open','sent','delivered','part_paid','paid','reminder_1','reminder_2','collection','disputed','cancelled') then raise exception 'Invalid manual status';end if;
 select id,status into rev,prev from gewerkora_admin_security.invoice_status_history where document_id=p_document order by id desc limit 1;
 if coalesce(rev,0) is distinct from p_expected then raise exception 'Status changed; refresh first' using errcode='40001';end if;
 insert into gewerkora_admin_security.invoice_status_history(document_id,actor_id,previous_status,status,effective_date,note) values(p_document,auth.uid(),coalesce(prev,'draft'),p_status,p_date,btrim(p_note)) returning id into new_id;
 return jsonb_build_object('recorded',true,'test_only',true,'status',p_status,'revision',new_id::text,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.ai_test_claim(p_task text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); v uuid;
begin
 perform gewerkora_admin_security.require_lease();
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or p_task not in ('needs','matching','offers','email','document','report','risk','workflow') then raise exception 'Test-only guard';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-ai-test-quota',0));
 if (select count(*) from gewerkora_erp.ai_test_attempts where created_at>now()-interval '24 hours')>=10 then raise exception 'Daily test quota reached';end if;
 insert into gewerkora_erp.ai_test_attempts(actor_id,task) values(auth.uid(),p_task) returning id into v;
 return v;
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.automation_write(p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); v gewerkora_erp.automation_rules%rowtype;
begin
 perform gewerkora_admin_security.require_lease();
 if p_data->'explicit_test' is distinct from 'true'::jsonb or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>2000 then raise exception 'Explicit test approval required';end if;
 if p_action='run' then return gewerkora_erp.automation_tick('manual');end if;
 if p_action='configure_all' then
  if jsonb_typeof(p_data->'enabled') is distinct from 'boolean' or jsonb_typeof(p_data->'expected') is distinct from 'object' then raise exception 'Invalid batch';end if;
  perform pg_advisory_xact_lock(hashtextextended('gw-automation-tick',0));
  if (select count(*) from jsonb_object_keys(p_data->'expected')) <> (select count(*) from gewerkora_erp.automation_rules) then raise exception 'Rules changed' using errcode='40001';end if;
  for v in select * from gewerkora_erp.automation_rules order by rule_key for update loop
   if p_data->'expected'->>v.rule_key is distinct from v.revision::text then raise exception 'Rule changed' using errcode='40001';end if;
   if v.enabled is distinct from (p_data->>'enabled')::boolean then
    update gewerkora_erp.automation_rules set enabled=(p_data->>'enabled')::boolean,revision=revision+1,changed_at=now(),changed_by=auth.uid() where rule_key=v.rule_key;
    insert into gewerkora_erp.automation_config_events(rule_key,actor_id,enabled,revision) values(v.rule_key,auth.uid(),(p_data->>'enabled')::boolean,v.revision+1);
   end if;
  end loop;
  return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
 end if;
 if p_action<>'configure' or jsonb_typeof(p_data->'enabled') is distinct from 'boolean' then raise exception 'Invalid action';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-automation-tick',0));
 select * into strict v from gewerkora_erp.automation_rules where rule_key=p_data->>'rule_key' for update;
 if v.revision is distinct from (p_data->>'expected')::bigint then raise exception 'Rule changed' using errcode='40001';end if;
 update gewerkora_erp.automation_rules set enabled=(p_data->>'enabled')::boolean,revision=revision+1,changed_at=now(),changed_by=auth.uid() where rule_key=v.rule_key;
 insert into gewerkora_erp.automation_config_events(rule_key,actor_id,enabled,revision) values(v.rule_key,auth.uid(),(p_data->>'enabled')::boolean,v.revision+1);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.case_cost_write(p_job uuid, p_expected bigint, p_hourly bigint, p_direct bigint, p_overhead bigint, p_test boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled) then raise exception 'Test-only guard';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case not found';end if;
 if coalesce((select max(id) from gewerkora_erp.case_cost_versions where job_id=p_job),0) is distinct from p_expected then raise exception 'Record changed' using errcode='40001';end if;
 insert into gewerkora_erp.case_cost_versions(job_id,actor_id,hourly_cents,direct_cents,overhead_cents) values(p_job,auth.uid(),p_hourly,p_direct,p_overhead);
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),'erp.controlling.case_cost',p_job);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.feedback_write(p_job uuid, p_kind text, p_rating integer, p_note text, p_expected bigint, p_test boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); v bigint;
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or p_kind not in ('customer','supplier') then raise exception 'Test-only guard';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case not found';end if;
 select coalesce(max(id),0) into v from gewerkora_erp.case_feedback where job_id=p_job and kind=p_kind;
 if v is distinct from p_expected then raise exception 'Feedback changed' using errcode='40001';end if;
 insert into gewerkora_erp.case_feedback(job_id,actor_id,kind,rating,note) values(p_job,auth.uid(),p_kind,p_rating,btrim(p_note));
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.finance_planning_write(p_mode text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); today date:=(now() at time zone 'Europe/Berlin')::date; dt date; due date; amount bigint; paid bigint; rev bigint; target uuid; key uuid; b gewerkora_erp.incoming_bills%rowtype;
begin
 perform gewerkora_admin_security.require_lease();
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or p_data->'explicit_test' is distinct from 'true'::jsonb or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Test-only guard';end if;
 if p_mode='incoming_bill' then
 dt:=(p_data->>'issue_on')::date;due:=(p_data->>'due_on')::date;
 if dt is null or dt>today or due is null or due>today+730 then raise exception 'Invalid test dates';end if;
 insert into gewerkora_erp.incoming_bills(actor_id,supplier,invoice_ref,issue_on,due_on,gross_cents,tax_cents,note) values(auth.uid(),btrim(p_data->>'supplier'),btrim(p_data->>'invoice_ref'),dt,due,(p_data->>'gross_cents')::bigint,(p_data->>'tax_cents')::bigint,btrim(p_data->>'note')) returning id into target;
 elsif p_mode='bill_payment' then
 target:=(p_data->>'bill_id')::uuid;key:=(p_data->>'request_key')::uuid;dt:=(p_data->>'date')::date;amount:=(p_data->>'amount_cents')::bigint;
 select * into strict b from gewerkora_erp.incoming_bills where id=target for update;
 select coalesce(sum(amount_cents),0),coalesce(max(id),0) into paid,rev from gewerkora_erp.incoming_bill_events where bill_id=target;
 if rev is distinct from (p_data->>'expected')::bigint or dt is null or dt>today or dt<b.issue_on or amount is null or paid+amount not between 0 and b.gross_cents or key is null then raise exception 'Invalid test payment or stale version';end if;
 insert into gewerkora_erp.incoming_bill_events(bill_id,actor_id,amount_cents,effective_on,note,request_key) values(target,auth.uid(),amount,dt,btrim(p_data->>'note'),key);
 elsif p_mode='budget' then
 dt:=(p_data->>'period')::date;
 if dt is null or extract(day from dt)<>1 or dt<date_trunc('month',today::timestamp)-interval '12 months' or dt>date_trunc('month',today::timestamp)+interval '24 months' then raise exception 'Invalid period';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-budget:'||dt::text,0));
 select coalesce(max(id),0) into rev from gewerkora_erp.budget_versions where period=dt;
 if rev is distinct from (p_data->>'expected')::bigint then raise exception 'Budget changed; refresh' using errcode='40001';end if;
 insert into gewerkora_erp.budget_versions(actor_id,period,planned_income,planned_expense,opening_cash,note) values(auth.uid(),dt,(p_data->>'planned_income')::bigint,(p_data->>'planned_expense')::bigint,(p_data->>'opening_cash')::bigint,btrim(p_data->>'note'));
 else raise exception 'Unknown finance action';end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.hr_write(p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a uuid:=auth.uid(); own boolean:=false; sid uuid; target uuid; staff uuid; dept uuid; dt date; enddate date; today date:=(now() at time zone 'Europe/Berlin')::date; startm int; endm int; rev bigint; state text; kind text;
begin
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 or p_data->'explicit_test' is distinct from 'true'::jsonb then raise exception 'Test-only guard';end if;
 own:=exists(select 1 from gewerkora_v2.owner_identity where singleton and user_id=a);
 if own then sid:=gewerkora_admin_security.require_lease();perform gewerkora_admin_security.require_lease();
 else a:=gewerkora_erp.staff_actor();if p_action not in ('request','withdraw') then raise exception 'Owner action' using errcode='42501';end if;end if;
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only gate';end if;
 if p_action='department' and own then
 insert into gewerkora_erp.departments(name,actor_id) values(btrim(p_data->>'name'),a) returning id into target;
 elsif p_action='staff_org' and own then
 staff:=(p_data->>'staff_id')::uuid;dept:=nullif(p_data->>'department_id','')::uuid;
 perform 1 from gewerkora_v2.staff_members where user_id=staff and active for update;if not found then raise exception 'Active staff required';end if;
 select revision into rev from gewerkora_erp.staff_org where staff_id=staff;
 if coalesce(rev,0) is distinct from (p_data->>'expected')::bigint then raise exception 'Staff record changed' using errcode='40001';end if;
 insert into gewerkora_erp.staff_org(staff_id,department_id,function_label,weekly_minutes,actor_id) values(staff,dept,btrim(p_data->>'function_label'),(p_data->>'weekly_minutes')::int,a)
 on conflict(staff_id) do update set department_id=excluded.department_id,function_label=excluded.function_label,weekly_minutes=excluded.weekly_minutes,actor_id=excluded.actor_id,revision=gewerkora_erp.staff_org.revision+1,updated_at=now();
 elsif p_action='shift' and own then
 staff:=(p_data->>'staff_id')::uuid;dt:=(p_data->>'date')::date;startm:=(p_data->>'start_min')::int;endm:=(p_data->>'end_min')::int;
 perform 1 from gewerkora_v2.staff_members where user_id=staff and active for update;if not found then raise exception 'Active staff required';end if;
 if dt is null or dt<today or dt>today+365 or startm is null or endm is null or startm<0 or endm>1440 or endm<=startm then raise exception 'Invalid shift';end if;
 if exists(select 1 from gewerkora_erp.staff_shifts s where staff_id=staff and shift_on=dt and s.start_min<endm and s.end_min>startm and not exists(select 1 from gewerkora_erp.shift_cancellations c where c.shift_id=s.id)) then raise exception 'Overlapping shift';end if;
 if exists(select 1 from gewerkora_erp.hr_requests r join lateral(select d.state from gewerkora_erp.hr_decisions d where d.request_id=r.id order by d.id desc limit 1)x on true where r.staff_id=staff and r.kind in ('leave','absence') and dt between r.start_on and r.end_on and x.state='approved') then raise exception 'Approved absence';end if;
 insert into gewerkora_erp.staff_shifts(staff_id,shift_on,start_min,end_min,label,actor_id) values(staff,dt,startm,endm,btrim(p_data->>'label'),a) returning id into target;
 elsif p_action='cancel_shift' and own then
 target:=(p_data->>'shift_id')::uuid;
 insert into gewerkora_erp.shift_cancellations(shift_id,actor_id,note) values(target,a,btrim(p_data->>'note'));
 elsif p_action='request' and not own then
 dt:=(p_data->>'start_on')::date;enddate:=(p_data->>'end_on')::date;kind:=p_data->>'kind';
 if dt is null or enddate is null or dt<today-90 or enddate>today+365 or enddate<dt or (kind='expense' and dt>today) or (kind='leave' and dt<today) then raise exception 'Invalid dates';end if;
 -- Absence records intentionally do not accept medical details.
 insert into gewerkora_erp.hr_requests(staff_id,kind,start_on,end_on,amount_cents,description) values(a,kind,dt,enddate,case when kind='expense' then (p_data->>'amount_cents')::bigint else 0 end,case when kind='expense' then btrim(p_data->>'description') else 'Interner Abwesenheitsantrag' end) returning id into target;
 elsif p_action in ('decision','withdraw') then
 target:=(p_data->>'request_id')::uuid;
 select r.staff_id,r.kind into staff,kind from gewerkora_erp.hr_requests r where r.id=target;
 if staff is null or not own and staff<>a then raise exception 'Request unavailable' using errcode='42501';end if;
 perform 1 from gewerkora_v2.staff_members where user_id=staff for update;
 perform 1 from gewerkora_erp.hr_requests where id=target for update;
 select d.id,d.state into rev,state from gewerkora_erp.hr_decisions d where d.request_id=target order by d.id desc limit 1;
 if coalesce(rev,0) is distinct from (p_data->>'expected')::bigint or coalesce(state,'pending')<>'pending' then raise exception 'Request already resolved';end if;
 state:=case when p_action='withdraw' and not own then 'withdrawn' when p_action='decision' and own and p_data->>'state' in ('approved','rejected') then p_data->>'state' else null end;
 if state is null then raise exception 'Invalid decision';end if;
 if state='approved' and kind in ('leave','absence') and exists(select 1 from gewerkora_erp.hr_requests r join gewerkora_erp.staff_shifts s on s.staff_id=r.staff_id and s.shift_on between r.start_on and r.end_on where r.id=target and not exists(select 1 from gewerkora_erp.shift_cancellations c where c.shift_id=s.id)) then raise exception 'Cancel overlapping shifts first';end if;
 insert into gewerkora_erp.hr_decisions(request_id,actor_id,state,note) values(target,a,state,btrim(p_data->>'note'));
 else raise exception 'Unsupported HR action' using errcode='42501';end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.journal_document_link(p_journal bigint, p_direction text, p_document uuid, p_test boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or p_direction is null or p_direction not in ('outgoing','incoming') then raise exception 'Test-only guard';end if;
 if not exists(select 1 from gewerkora_erp.lab_journal where id=p_journal) then raise exception 'Unknown journal entry';end if;
 if p_direction='outgoing' and not exists(select 1 from gewerkora_billing.test_documents where id=p_document) then raise exception 'Unknown test document';end if;
 if p_direction='incoming' and not exists(select 1 from gewerkora_erp.incoming_bills where id=p_document) then raise exception 'Unknown test bill';end if;
 insert into gewerkora_erp.journal_document_links(journal_id,actor_id,document_id,bill_id) values(p_journal,auth.uid(),case when p_direction='outgoing' then p_document end,case when p_direction='incoming' then p_document end);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.lab_journal_write(p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); v gewerkora_erp.lab_journal%rowtype; key uuid; dt date; orig bigint; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 perform gewerkora_admin_security.require_lease();
 if p_data->'explicit_test' is distinct from 'true'::jsonb or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>4000 or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only guard';end if;
 key:=(p_data->>'request_key')::uuid;dt:=(p_data->>'date')::date;orig:=nullif(p_data->>'reversal_of','')::bigint;
 if dt is null or dt>today or key is null then raise exception 'Invalid date or key';end if;
 if orig is not null then
 select * into strict v from gewerkora_erp.lab_journal where id=orig for update;
 if v.reversal_of is not null or dt<v.booked_on or exists(select 1 from gewerkora_erp.lab_journal where reversal_of=orig) then raise exception 'Invalid reversal';end if;
 insert into gewerkora_erp.lab_journal(actor_id,booked_on,reference,description,debit,credit,cents,reversal_of,request_key) values(auth.uid(),dt,v.reference,btrim(p_data->>'description'),v.credit,v.debit,v.cents,orig,key);
 else
 insert into gewerkora_erp.lab_journal(actor_id,booked_on,reference,description,debit,credit,cents,request_key) values(auth.uid(),dt,btrim(p_data->>'reference'),btrim(p_data->>'description'),p_data->>'debit',p_data->>'credit',(p_data->>'cents')::bigint,key);
 end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.management_write(p_kind text, p_id uuid, p_expected bigint, p_label text, p_data jsonb, p_test boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); old gewerkora_erp.management_records%rowtype; target uuid:=coalesce(p_id,gen_random_uuid()); v jsonb; dt date; enddt date; tar gewerkora_erp.management_records%rowtype; st text; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>12000 then raise exception 'Test-only guard';end if;
 if p_kind not in ('campaign','membership_tariff','membership','organisation','mail_template','incident','workflow','studio_field','marketing_consent','campaign_metric','membership_charge') then raise exception 'Unsupported module';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-management:'||p_kind,0));
 select * into old from gewerkora_erp.management_records where record_id=target order by id desc limit 1;
 if coalesce(old.id,0) is distinct from p_expected or (p_id is not null and old.id is null) or (old.id is not null and old.kind<>p_kind) then raise exception 'Record changed' using errcode='40001';end if;
 if old.id is null and (select count(*) from gewerkora_erp.management_latest(p_kind))>=(case when p_kind='studio_field' then 30 else 100 end) then raise exception 'Module record limit';end if;
 if p_kind='campaign' then
 st:=p_data->>'state';dt:=(p_data->>'start_on')::date;enddt:=(p_data->>'end_on')::date;
 if st is null or st not in ('draft','planned','completed','cancelled') or p_data->>'channel' is null or p_data->>'channel' not in ('newsletter','website','social','reactivation') or dt is null or enddt is null or enddt<dt or (p_data->>'budget_cents') is null or (p_data->>'budget_cents')::bigint not between 0 and 100000000 or nullif(btrim(p_data->>'goal'),'') is null or length(p_data->>'goal')>2000 then raise exception 'Invalid campaign';end if;
 v:=jsonb_build_object('state',st,'channel',p_data->>'channel','start_on',dt,'end_on',enddt,'budget_cents',(p_data->>'budget_cents')::bigint::text,'goal',p_data->>'goal');
 elsif p_kind='membership_tariff' then
 if p_data->>'audience' is null or p_data->>'audience' not in ('customer','supplier','both') or p_data->>'interval' is null or p_data->>'interval' not in ('month','year') or (p_data->>'gross_cents') is null or (p_data->>'gross_cents')::bigint not between 0 and 100000000 or nullif(btrim(p_data->>'scope'),'') is null or length(p_data->>'scope')>2000 or jsonb_typeof(p_data->'active') is distinct from 'boolean' then raise exception 'Invalid test tariff';end if;
 v:=jsonb_build_object('audience',p_data->>'audience','interval',p_data->>'interval','gross_cents',(p_data->>'gross_cents')::bigint::text,'scope',p_data->>'scope','active',p_data->'active');
 elsif p_kind='membership' then
 st:=p_data->>'state';dt:=(p_data->>'start_on')::date;enddt:=nullif(p_data->>'end_on','')::date;
 if p_label is null or p_label !~ '^TEST-[A-Za-z0-9_-]{1,60}$' or st is null or st not in ('draft','test_active','cancelled','ended') or dt is null or (enddt is not null and enddt<dt) or (st in ('cancelled','ended') and enddt is null) then raise exception 'Invalid fictional membership';end if;
 if old.id is null then
 select * into strict tar from gewerkora_erp.management_latest('membership_tariff') where record_id=(p_data->>'tariff_id')::uuid and data->>'active'='true';
 if st<>'draft' then raise exception 'Create draft first';end if;
 v:=jsonb_build_object('tariff_id',tar.record_id,'tariff_revision',tar.id::text,'tariff_label',tar.label,'tariff_snapshot',tar.data,'state',st,'start_on',dt,'end_on',enddt);
 else
 if p_label<>old.label or dt is distinct from (old.data->>'start_on')::date or (p_data->>'tariff_id')::uuid is distinct from (old.data->>'tariff_id')::uuid or not ((old.data->>'state'='draft' and st in ('draft','test_active','cancelled')) or (old.data->>'state'='test_active' and st in ('test_active','cancelled','ended')) or (old.data->>'state'=st and st in ('cancelled','ended') and enddt is not distinct from (old.data->>'end_on')::date)) then raise exception 'Invalid membership transition';end if;
 v:=old.data||jsonb_build_object('state',st,'end_on',enddt);
 end if;
 elsif p_kind='organisation' then
 if p_label is null or p_label !~ '^TEST-' or p_data->>'country' is null or p_data->>'country' not in ('DE','AT','FR','OTHER') or nullif(btrim(p_data->>'note'),'') is null or length(p_data->>'note')>1000 then raise exception 'Fictional organisation required';end if;
 v:=jsonb_build_object('country',p_data->>'country','note',p_data->>'note');
 elsif p_kind='mail_template' then
 if p_data->>'category' is null or p_data->>'category' not in ('intake','followup','support','newsletter','reactivation') or nullif(btrim(p_data->>'subject'),'') is null or length(p_data->>'subject')>180 or (p_data->>'subject')~'[[:cntrl:]]' or nullif(btrim(p_data->>'body'),'') is null or length(p_data->>'body')>5000 then raise exception 'Invalid template';end if;
 v:=jsonb_build_object('category',p_data->>'category','subject',p_data->>'subject','body',p_data->>'body');
 elsif p_kind='incident' then
 if p_data->>'state' is null or p_data->>'state' not in ('open','review','resolved') or p_data->>'severity' is null or p_data->>'severity' not in ('low','medium','high','critical') or nullif(btrim(p_data->>'note'),'') is null or length(p_data->>'note')>2000 then raise exception 'Invalid incident';end if;
 v:=jsonb_build_object('state',p_data->>'state','severity',p_data->>'severity','note',p_data->>'note');
 elsif p_kind='workflow' then
 if p_data->>'trigger' is null or p_data->>'trigger' not in ('new_case','urgent','followup','support') or nullif(btrim(p_data->>'step1'),'') is null or length(p_data->>'step1')>160 or nullif(btrim(p_data->>'step2'),'') is null or length(p_data->>'step2')>160 or nullif(btrim(p_data->>'step3'),'') is null or length(p_data->>'step3')>160 then raise exception 'Invalid workflow';end if;
 v:=jsonb_build_object('trigger',p_data->>'trigger','step1',p_data->>'step1','step2',p_data->>'step2','step3',p_data->>'step3');
 elsif p_kind='marketing_consent' then
 if p_label is null or p_label !~ '^TEST-[A-Za-z0-9_-]{1,60}$' or p_data->>'state' is null or p_data->>'state' not in ('granted','withdrawn') or nullif(btrim(p_data->>'evidence'),'') is null or length(p_data->>'evidence')>1000 or (old.id is null and p_data->>'state'<>'granted') or (old.id is not null and old.label<>p_label) then raise exception 'Invalid fictional consent';end if;
 if exists(select 1 from gewerkora_erp.management_latest('marketing_consent') m where m.label=p_label and m.record_id<>target) then raise exception 'Consent already exists';end if;
 v:=jsonb_build_object('state',p_data->>'state','evidence',p_data->>'evidence','recorded_at',now(),'scope','newsletter_test');
 elsif p_kind='campaign_metric' then
 select * into strict tar from gewerkora_erp.management_latest('campaign') where record_id=(p_data->>'campaign_id')::uuid;
 if p_data->>'accepted' is null or p_data->>'opened' is null or p_data->>'clicked' is null or p_data->>'withdrawn' is null or (p_data->>'accepted')::bigint not between 0 and 1000000 or (p_data->>'opened')::bigint not between 0 and (p_data->>'accepted')::bigint or (p_data->>'clicked')::bigint not between 0 and (p_data->>'accepted')::bigint or (p_data->>'withdrawn')::bigint not between 0 and (p_data->>'accepted')::bigint then raise exception 'Invalid synthetic metrics';end if;
 if old.id is not null and old.data->>'campaign_id' is distinct from p_data->>'campaign_id' then raise exception 'Campaign immutable';end if;
 if exists(select 1 from gewerkora_erp.management_latest('campaign_metric') m where m.data->>'campaign_id'=p_data->>'campaign_id' and m.record_id<>target) then raise exception 'Metrics already exist';end if;
 v:=jsonb_build_object('campaign_id',tar.record_id,'campaign_label',tar.label,'accepted',(p_data->>'accepted')::bigint,'opened',(p_data->>'opened')::bigint,'clicked',(p_data->>'clicked')::bigint,'withdrawn',(p_data->>'withdrawn')::bigint);
 elsif p_kind='membership_charge' then
 if old.id is not null or p_data->>'period_index' is null or (p_data->>'period_index')::int not between 0 and 120 then raise exception 'Invalid test billing period';end if;
 select * into strict tar from gewerkora_erp.management_latest('membership') where record_id=(p_data->>'membership_id')::uuid and data->>'state'='test_active';
 dt:=((tar.data->>'start_on')::date+make_interval(months=>(p_data->>'period_index')::int*(case when tar.data->'tariff_snapshot'->>'interval'='year' then 12 else 1 end)))::date;
 if nullif(tar.data->>'end_on','')::date is not null and dt>nullif(tar.data->>'end_on','')::date then raise exception 'Period after membership end';end if;
 if exists(select 1 from gewerkora_erp.management_latest('membership_charge') m where m.data->>'membership_id'=p_data->>'membership_id' and (m.data->>'period_index')::int=(p_data->>'period_index')::int) then raise exception 'Period already recorded';end if;
 v:=jsonb_build_object('membership_id',tar.record_id,'membership_label',tar.label,'membership_revision',tar.id::text,'period_index',(p_data->>'period_index')::int,'due_on',dt,'gross_cents',tar.data->'tariff_snapshot'->>'gross_cents','state','test_forecast');
 elsif p_kind='studio_field' then
 if p_data->>'type' is null or p_data->>'type' not in ('text','number','date','boolean') or jsonb_typeof(p_data->'active') is distinct from 'boolean' or (old.id is not null and old.data->>'type' is distinct from p_data->>'type') then raise exception 'Invalid field definition';end if;
 if coalesce(nullif(p_data->>'section',''),'overview') not in ('overview','project','finance','internal') or coalesce(nullif(p_data->>'position','')::int,50) not between 0 and 100 or length(coalesce(p_data->>'help',''))>160 then raise exception 'Invalid field layout';end if;
 v:=jsonb_build_object('type',p_data->>'type','active',p_data->'active','section',coalesce(nullif(p_data->>'section',''),'overview'),'position',coalesce(nullif(p_data->>'position','')::int,50),'help',coalesce(p_data->>'help',''));
 end if;
 insert into gewerkora_erp.management_records(record_id,kind,actor_id,label,data) values(target,p_kind,auth.uid(),btrim(p_label),v);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'id',target);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.owner_module_write(p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); j uuid; prev uuid; target uuid; dt date; note text; b bytea; v bigint; k uuid; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 perform gewerkora_admin_security.require_lease();
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>2700000 then raise exception 'Test-only guard or invalid data';end if;
 if p_action='document' then
 if p_data->'explicit_test' is distinct from 'true'::jsonb then raise exception 'Explicit fictional test upload required';end if;
 j:=(p_data->>'job_id')::uuid;prev:=nullif(p_data->>'previous_id','')::uuid;
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case required' using errcode='42501';end if;
 if prev is not null and not exists(select 1 from gewerkora_erp.documents d where id=prev and job_id=j and not exists(select 1 from gewerkora_erp.documents n where n.previous_id=d.id)) then raise exception 'Invalid document version';end if;
 if length(coalesce(p_data->>'base64','')) not between 8 and 2666672 then raise exception 'PDF size limit';end if;
 b:=decode(p_data->>'base64','base64');
 if encode(sha256(b),'hex') is distinct from p_data->>'sha256' then raise exception 'File changed';end if;
 insert into gewerkora_erp.documents(job_id,actor_id,previous_id,title,filename,category,content) values(j,auth.uid(),prev,btrim(p_data->>'title'),p_data->>'filename',p_data->>'category',b) returning id into target;
 elsif p_action='expense' then
 dt:=(p_data->>'date')::date;if dt is null or dt>today then raise exception 'Invalid expense date';end if;
 insert into gewerkora_erp.expenses(actor_id,category,title,gross_cents,expense_on,note) values(auth.uid(),p_data->>'category',btrim(p_data->>'title'),(p_data->>'gross_cents')::bigint,dt,btrim(p_data->>'note')) returning id into target;
 elsif p_action='support_open' then
 j:=(p_data->>'job_id')::uuid;
 if not exists(select 1 from gewerkora_v2.jobs where id=j and kind in ('request','sos','direct')) then raise exception 'Case required' using errcode='42501';end if;
 insert into gewerkora_erp.support_tickets(job_id,actor_id,title,body,priority) values(j,auth.uid(),btrim(p_data->>'title'),btrim(p_data->>'body'),p_data->>'priority') returning id into target;
 elsif p_action='support_state' then
 target:=(p_data->>'ticket_id')::uuid;
 perform 1 from gewerkora_erp.support_tickets where id=target for update;
 if not found then raise exception 'Ticket not found';end if;
 select coalesce(max(id),0) into v from gewerkora_erp.support_events where ticket_id=target;
 if v is distinct from (p_data->>'expected')::bigint then raise exception 'Ticket changed' using errcode='40001';end if;
 insert into gewerkora_erp.support_events(ticket_id,actor_id,state,note) values(target,auth.uid(),p_data->>'state',btrim(p_data->>'note'));
 elsif p_action='knowledge' then
 prev:=nullif(p_data->>'previous_id','')::uuid;
 if prev is null then k:=gen_random_uuid();else
 select page_key into strict k from gewerkora_erp.knowledge_pages where id=prev for update;
 if exists(select 1 from gewerkora_erp.knowledge_pages where previous_id=prev) then raise exception 'Page changed' using errcode='40001';end if;end if;
 insert into gewerkora_erp.knowledge_pages(actor_id,page_key,previous_id,title,body) values(auth.uid(),k,prev,btrim(p_data->>'title'),btrim(p_data->>'body')) returning id into target;
 else raise exception 'Unsupported module action';end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'id',target);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.studio_write(p_job uuid, p_field uuid, p_field_revision bigint, p_expected bigint, p_value text, p_test boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); f gewerkora_erp.management_records%rowtype; rev bigint;
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or p_value is null or length(p_value)>500 then raise exception 'Test-only guard';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-management:studio_field',0));
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case not found';end if;
 select * into strict f from gewerkora_erp.management_latest('studio_field') where record_id=p_field and data->>'active'='true';
 if f.id is distinct from p_field_revision then raise exception 'Field changed' using errcode='40001';end if;
 select coalesce(max(id),0) into rev from gewerkora_erp.studio_values where job_id=p_job and field_id=p_field;
 if rev is distinct from p_expected then raise exception 'Value changed' using errcode='40001';end if;
 if p_value<>'' then
 if f.data->>'type'='number' and p_value !~ '^-?[0-9]{1,12}([.][0-9]{1,6})?$' then raise exception 'Invalid number';end if;
 if f.data->>'type'='date' then if p_value !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'Invalid date';end if;perform p_value::date;end if;
 if f.data->>'type'='boolean' and p_value not in ('true','false') then raise exception 'Invalid boolean';end if;
 end if;
 insert into gewerkora_erp.studio_values(job_id,field_id,field_revision,actor_id,value) values(p_job,p_field,f.id,auth.uid(),p_value);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.tenant_workspace_write(p_action text, p_tenant uuid, p_data jsonb, p_test boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); a uuid:=auth.uid(); existing gewerkora_erp.tenant_entries%rowtype; k uuid;
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Test-only guard';end if;
 if not exists(select 1 from gewerkora_erp.management_latest('organisation') where record_id=p_tenant and label like 'TEST-%') then raise exception 'Unknown test company';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-tenant-session:'||sid::text,0));
 if p_action='switch' then
 insert into gewerkora_erp.tenant_registry(tenant_id,owner_id) values(p_tenant,a) on conflict(tenant_id) do nothing;
 if not exists(select 1 from gewerkora_erp.tenant_registry where tenant_id=p_tenant and owner_id=a) then raise exception 'Company unavailable' using errcode='42501';end if;
 insert into gewerkora_erp.tenant_session_context(session_id,actor_id,tenant_id) values(sid,a,p_tenant)
 on conflict(session_id) do update set tenant_id=excluded.tenant_id,updated_at=now() where tenant_session_context.actor_id=a;
 if not found then raise exception 'Session mismatch' using errcode='42501';end if;
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(a,'erp.tenant.switch',p_tenant);
 elsif p_action='add' then
 if not exists(select 1 from gewerkora_erp.tenant_session_context c join gewerkora_erp.tenant_registry t on t.tenant_id=c.tenant_id where c.session_id=sid and c.actor_id=a and c.tenant_id=p_tenant and t.owner_id=a) then raise exception 'Selected company mismatch' using errcode='42501';end if;
 k:=(p_data->>'request_key')::uuid;
 if k is null or p_data->>'kind' is null or p_data->>'kind' not in ('note','task','planning') or nullif(btrim(p_data->>'title'),'') is null or nullif(btrim(p_data->>'body'),'') is null then raise exception 'Invalid entry';end if;
 select * into existing from gewerkora_erp.tenant_entries where request_key=k;
 if found then
 if existing.tenant_id<>p_tenant or existing.actor_id<>a or existing.kind is distinct from p_data->>'kind' or existing.title is distinct from btrim(p_data->>'title') or existing.body is distinct from btrim(p_data->>'body') then raise exception 'Key conflict';end if;
 else
 if (select count(*) from gewerkora_erp.tenant_entries where tenant_id=p_tenant)>=1000 then raise exception 'Workspace test limit';end if;
 insert into gewerkora_erp.tenant_entries(tenant_id,actor_id,kind,title,body,request_key) values(p_tenant,a,p_data->>'kind',btrim(p_data->>'title'),btrim(p_data->>'body'),k);
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(a,'erp.tenant.entry',p_tenant);
 end if;
 else raise exception 'Unknown action';end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.workflow_apply(p_job uuid, p_template uuid, p_revision bigint, p_test boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); v gewerkora_erp.management_records%rowtype; t uuid; ids uuid[]:=array[]::uuid[]; n int; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only guard';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-management:workflow',0));
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') and status not in ('rejected','expired','released') for update;
 if not found then raise exception 'Active case required';end if;
 select * into strict v from gewerkora_erp.management_latest('workflow') where record_id=p_template;
 if v.id is distinct from p_revision or exists(select 1 from gewerkora_erp.workflow_runs where job_id=p_job and workflow_revision=p_revision) then raise exception 'Already applied or changed';end if;
 if (select count(*) from gewerkora_erp.workflow_runs where created_at>now()-interval '24 hours')>=10 then raise exception 'Daily workflow limit';end if;
 for n in 1..3 loop
 insert into gewerkora_v2.case_tasks(job_id,title,due_on,created_by) values(p_job,'[Workflow '||n||'] '||(v.data->>('step'||n)),today+(n-1),auth.uid()) returning id into t;
 ids:=array_append(ids,t);
 end loop;
 insert into gewerkora_erp.workflow_runs(job_id,workflow_id,workflow_revision,actor_id,task_ids) values(p_job,p_template,p_revision,auth.uid(),ids);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false,'created',3);
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.workspace_write(p_mode text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); j uuid; target uuid; c uuid; w jsonb; after_w jsonb; stage text; priority text; next_action text; followup date; person gewerkora_erp.company_people%rowtype; settings jsonb; v_label text; n bigint;
begin
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Invalid data';end if;
 if p_mode in ('phase','work_autosave') then
 j:=(p_data->>'job_id')::uuid;
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case not found' using errcode='42501';end if;
 perform 1 from gewerkora_v2.case_work where job_id=j for update;
 w:=gewerkora_erp.work_snapshot(j);
 if w is distinct from p_data->'expected' then raise exception 'Work state changed; refresh' using errcode='40001';end if;
 stage:=case when p_mode='phase' then p_data->>'stage' else w->>'stage' end;
 priority:=w->>'priority';
 next_action:=case when p_mode='work_autosave' then p_data->>'next_action' else w->>'next_action' end;
 followup:=case when p_mode='work_autosave' then nullif(p_data->>'followup_on','')::date else (w->>'followup_on')::date end;
 if stage is null or stage not in ('new','clarify','research','contact','offer_review','followup','done') or next_action is null or length(next_action)>300 then raise exception 'Invalid internal state';end if;
 if p_mode='phase' and stage='done' and exists(select 1 from gewerkora_v2.case_tasks where job_id=j and done_at is null) then raise exception 'Open tasks remain';end if;
 if stage is distinct from w->>'stage' or next_action is distinct from w->>'next_action' or followup is distinct from (w->>'followup_on')::date then
 insert into gewerkora_v2.case_work(job_id,stage,priority,next_action,followup_on,updated_by) values(j,stage,priority,next_action,followup,auth.uid())
 on conflict(job_id) do update set stage=excluded.stage,priority=excluded.priority,next_action=excluded.next_action,followup_on=excluded.followup_on,updated_at=clock_timestamp(),updated_by=excluded.updated_by
 where gewerkora_v2.case_work.updated_at is not distinct from (w->>'revision')::timestamptz;
 if not found then raise exception 'Concurrent update' using errcode='40001';end if;
 after_w:=gewerkora_erp.work_snapshot(j);
 insert into gewerkora_erp.workspace_events(actor_id,entity_id,action,before_data,after_data) values(auth.uid(),j,p_mode,w,after_w);
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),'erp.'||p_mode,j);
 else after_w:=w;end if;
 return jsonb_build_object('recorded',true,'external_action',false,'work',after_w);
 elsif p_mode='saved_view' then
 v_label:=btrim(p_data->>'label');settings:=p_data->'settings';
 if settings is null or settings->>'filter' is null or settings->>'view' is null or settings->>'sort' is null or settings->>'filter' not in ('all','red','yellow','green','grey','new','sos','due','active','done') or settings->>'view' not in ('list','kanban','table') or settings->>'sort' not in ('priority','title','date','region','stage') or length(coalesce(settings->>'query',''))>100 or jsonb_typeof(settings->'columns') is distinct from 'array' or jsonb_array_length(settings->'columns') not between 1 and 6 or exists(select 1 from jsonb_array_elements_text(settings->'columns') x where x not in ('ref','title','region','stage','traffic','date')) then raise exception 'Invalid view';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-views:'||auth.uid()::text,0));
 if (select count(*) from gewerkora_erp.saved_views where actor_id=auth.uid())>=50 and not exists(select 1 from gewerkora_erp.saved_views where actor_id=auth.uid() and saved_views.label=v_label) then raise exception 'Saved view limit';end if;
 insert into gewerkora_erp.saved_views(actor_id,label,settings) values(auth.uid(),v_label,settings) on conflict(actor_id,label) do update set settings=excluded.settings returning id into target;
 insert into gewerkora_erp.workspace_events(actor_id,entity_id,action,after_data) values(auth.uid(),target,'saved_view',jsonb_build_object('label',v_label));
 elsif p_mode='delete_view' then
 target:=(p_data->>'id')::uuid;
 delete from gewerkora_erp.saved_views where id=target and actor_id=auth.uid();
 if not found then raise exception 'View not found' using errcode='42501';end if;
 insert into gewerkora_erp.workspace_events(actor_id,entity_id,action) values(auth.uid(),target,'delete_view');
 elsif p_mode='company_person' then
 perform gewerkora_admin_security.require_lease();
 c:=(p_data->>'company_id')::uuid;target:=nullif(p_data->>'id','')::uuid;
 if not exists(select 1 from gewerkora_v2.companies where id=c) then raise exception 'Company not found' using errcode='42501';end if;
 if length(coalesce(p_data->>'email',''))>0 and p_data->>'email' !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' then raise exception 'Invalid email';end if;
 if target is null then
 insert into gewerkora_erp.company_people(company_id,actor_id,name,role_label,email,phone,active) values(c,auth.uid(),btrim(p_data->>'name'),coalesce(p_data->>'role_label',''),coalesce(p_data->>'email',''),coalesce(p_data->>'phone',''),coalesce((p_data->>'active')::boolean,true)) returning id into target;
 else
 select * into strict person from gewerkora_erp.company_people where id=target and company_id=c for update;
 if person.revision is distinct from (p_data->>'expected')::bigint then raise exception 'Contact changed' using errcode='40001';end if;
 update gewerkora_erp.company_people set name=btrim(p_data->>'name'),role_label=coalesce(p_data->>'role_label',''),email=coalesce(p_data->>'email',''),phone=coalesce(p_data->>'phone',''),active=coalesce((p_data->>'active')::boolean,true),revision=revision+1,updated_at=now(),actor_id=auth.uid() where id=target;
 end if;
 insert into gewerkora_erp.workspace_events(actor_id,entity_id,action,after_data) values(auth.uid(),c,'company_person',jsonb_build_object('contact_id',target));
 elsif p_mode='opportunity' then
 j:=(p_data->>'job_id')::uuid;
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case not found' using errcode='42501';end if;
 select coalesce(max(id),0) into n from gewerkora_erp.opportunities where job_id=j;
 if n is distinct from (p_data->>'expected')::bigint then raise exception 'Opportunity changed' using errcode='40001';end if;
 insert into gewerkora_erp.opportunities(job_id,actor_id,probability,reason) values(j,auth.uid(),(p_data->>'probability')::int,btrim(p_data->>'reason'));
 insert into gewerkora_erp.workspace_events(actor_id,entity_id,action,after_data) values(auth.uid(),j,'opportunity',jsonb_build_object('probability',(p_data->>'probability')::int));
 else raise exception 'Unknown workspace write';end if;
 return jsonb_build_object('recorded',true,'external_action',false,'id',target);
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
end $function$;
CREATE OR REPLACE FUNCTION gewerkora_admin_security.confirm_test(p_request uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid; m jsonb; v_id uuid;
begin
 sid:=gewerkora_admin_security.require_lease();
 m:=gewerkora_admin_security.mfa_state(sid);
 if p_request is null then raise exception 'Test request required';end if;
 insert into gewerkora_admin_security.test_confirmations(request_key,actor_id,action) values(p_request,auth.uid(),'test_confirmation_only') on conflict(request_key) do nothing returning id into v_id;
 if v_id is null then raise exception 'Test confirmation already used' using errcode='23505';end if;
 return jsonb_build_object('accepted',true,'mode','synthetic_only','real_action',false);
end $function$;
create function gewerkora_admin_security.touch_session() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
begin
 perform gewerkora_admin_security.require_lease();
 return jsonb_build_object('unlocked',true);
end $gw$;
revoke all on function gewerkora_admin_security.touch_session() from public,anon,authenticated,service_role;
grant execute on function gewerkora_admin_security.touch_session() to authenticated;
create function public.gw_owner_session_touch() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.touch_session() $gw$;
revoke all on function public.gw_owner_session_touch() from public,anon,authenticated,service_role;
grant execute on function public.gw_owner_session_touch() to authenticated;
