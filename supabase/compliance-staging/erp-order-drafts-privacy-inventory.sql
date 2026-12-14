CREATE OR REPLACE FUNCTION gewerkora_privacy.case_inventory(p_job uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
select jsonb_build_object(
 'case_exists',exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')),
 'contact',(select count(*) from gewerkora_v2.request_contacts where job_id=p_job)+(select count(*) from gewerkora_admin_security.case_contact_history where job_id=p_job),
 'messages',(select count(*) from gewerkora_v2.customer_messages where job_id=p_job)+(select count(*) from gewerkora_v2.messages where job_id=p_job)+(select count(*) from gewerkora_v2.case_notes where job_id=p_job),
 'tasks',(select count(*) from gewerkora_v2.case_tasks where job_id=p_job),
 'documents',(select count(*) from gewerkora_erp.documents where job_id=p_job)+(select count(*) from gewerkora_erp.order_doc_versions where job_id=p_job),
 'finance',(select count(*) from gewerkora_erp.fee_plans where job_id=p_job)+(select count(*) from gewerkora_erp.case_invoices where job_id=p_job)+(select count(*) from gewerkora_billing.fee_drafts where job_id=p_job)+(select count(*) from gewerkora_v2.commissions where job_id=p_job),
 'offers_awards',(select count(*) from gewerkora_v2.offers where job_id=p_job)+(select count(*) from gewerkora_v2.awards where job_id=p_job),
 'mail',(select count(*) from gewerkora_mail.outbox where job_id=p_job),
 'support',(select count(*) from gewerkora_erp.support_tickets where job_id=p_job),
 'codes',(select count(*) from gewerkora_v2.guest_test_codes where job_id=p_job)+(select count(*) from gewerkora_erp.pilot_intake_log where job_id=p_job)+(select count(*) from gewerkora_erp.public_test_intake_log where job_id=p_job),
 'audit',(select count(*) from gewerkora_v2.audit_log where entity_id=p_job)+(select count(*) from gewerkora_erp.workspace_events where entity_id=p_job)+(select count(*) from gewerkora_admin_security.approval_intents where target_id=p_job)+(select count(*) from gewerkora_admin_security.approval_events where target_id=p_job),
 'external_review_required',true,'complete_inventory',false)
$function$;
CREATE OR REPLACE FUNCTION gewerkora_privacy.retention_candidates()
 RETURNS TABLE(subject_kind text, subject_id uuid, label text, detail text, last_activity timestamp with time zone, policy_due_on date, revision bigint, review_state text, reason_code text, next_review_on date, due boolean, can_erase boolean, blocker text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
with latest as (select distinct on(a.subject_kind,a.subject_id) a.* from gewerkora_privacy.retention_actions a order by a.subject_kind,a.subject_id,a.id desc),
cases as (
 select 'case'::text k,j.id,j.title label,coalesce(w.stage,'new')||' / '||j.status detail,
 greatest(j.created_at,w.updated_at,
 (select max(n.created_at) from gewerkora_v2.case_notes n where n.job_id=j.id),
 (select max(n.created_at) from gewerkora_v2.customer_messages n where n.job_id=j.id),
 (select max(n.created_at) from gewerkora_v2.messages n where n.job_id=j.id),
 (select max(greatest(n.created_at,n.done_at)) from gewerkora_v2.case_tasks n where n.job_id=j.id),
 (select max(n.recorded_at) from gewerkora_admin_security.case_contact_history n where n.job_id=j.id),
 (select max(n.recorded_at) from gewerkora_erp.case_entries n where n.job_id=j.id),
 (select max(n.created_at) from gewerkora_erp.order_doc_versions n where n.job_id=j.id),
 (select max(n.created_at) from gewerkora_erp.order_closure_reviews n where n.job_id=j.id),
 (select max(n.created_at) from gewerkora_v2.audit_log n where n.entity_id=j.id)) activity,
 (w.stage='done' or j.status in ('rejected','expired')) and not exists(select 1 from gewerkora_v2.case_tasks t where t.job_id=j.id and t.done_at is null) closed
 from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id where j.kind in ('request','sos','direct')
),
base as (
 select k,id,label,detail,activity,case when closed then ((activity at time zone 'Europe/Berlin')::date+interval '6 months')::date end due_on,false erasable,
 case when not coalesce(closed,false) then 'active_case' else 'linked_case_manual' end blocker from cases
 union all select 'contact',c.id,c.name||' · '||c.email,c.status,c.closed_at,
 case when c.status='done' and c.closed_at is not null then ((c.closed_at at time zone 'Europe/Berlin')::date+interval '6 months')::date end,
 c.status='done' and c.closed_at is not null and c.sender is null,
 case when c.status<>'done' then 'active_contact' when c.sender is not null then 'account_contact_manual' when c.closed_at is null then 'missing_close_date' else null end
 from gewerkora_v2.contact_inbox c
 union all select 'code',g.id,'Status-/Gastcode',g.purpose,g.expires_at,
 ((g.expires_at at time zone 'Europe/Berlin')::date+30),
 g.used_at is null and g.job_id is null and not exists(select 1 from gewerkora_erp.pilot_intake_log l where l.code_hash=g.code_hash) and not exists(select 1 from gewerkora_erp.public_test_intake_log l where l.code_hash=g.code_hash),
 case when g.used_at is not null or g.job_id is not null or exists(select 1 from gewerkora_erp.pilot_intake_log l where l.code_hash=g.code_hash) or exists(select 1 from gewerkora_erp.public_test_intake_log l where l.code_hash=g.code_hash) then 'linked_code_manual' else null end
 from gewerkora_v2.guest_test_codes g where g.expires_at<=now() or exists(select 1 from latest a where a.subject_kind='code' and a.subject_id=g.id)
), dates as (
 select b.*,a.id rev,coalesce(a.state,'new') review_state,a.reason_code,a.next_review_on,
 (now() at time zone 'Europe/Berlin')::date today,
 case when a.state in ('hold','reviewed') then a.next_review_on else b.due_on end effective_due
 from base b left join latest a on a.subject_kind=b.k and a.subject_id=b.id
)
select k,id,label,detail,activity,due_on,coalesce(rev,0),review_state,reason_code,next_review_on,
 coalesce(effective_due<=today,false),coalesce(erasable and effective_due<=today and due_on<=today and (case when k='contact' then activity+interval '6 months'<=now() when k='code' then activity+interval '30 days'<=now() else false end) and review_state not in ('hold','erased'),false),
 case when review_state='hold' then 'hold' else blocker end
from dates
$function$;