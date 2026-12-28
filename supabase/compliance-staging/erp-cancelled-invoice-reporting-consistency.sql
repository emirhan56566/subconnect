-- Cancelled test invoices must not inflate active revenue, cost margin or reminders.
CREATE OR REPLACE FUNCTION gewerkora_erp.business_metrics()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
with cases as(select j.id,j.status,j.kind,j.created_at,coalesce(w.stage,'new') stage from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id where j.kind in ('request','sos','direct')),
feedback as(select distinct on (f.job_id,f.kind) f.job_id,f.kind,f.rating from gewerkora_erp.case_feedback f order by f.job_id,f.kind,f.id desc),
today as(select (now() at time zone 'Europe/Berlin')::date d),
invoices as(select l.job_id,d.gross_cents,d.net_cents,d.vat_cents,l.due_on,coalesce((select sum(p.cents) from gewerkora_erp.payment_entries p where p.document_id=d.id),0) paid from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id where not exists(select 1 from gewerkora_billing.test_documents cxl where cxl.original_id=d.id and cxl.kind='cancellation')),
bills as(select b.gross_cents-coalesce((select sum(e.amount_cents) from gewerkora_erp.incoming_bill_events e where e.bill_id=b.id),0) open_cents from gewerkora_erp.incoming_bills b)
select jsonb_build_object(
 'cases',(select count(*) from cases),
 'active',(select count(*) from cases where status not in ('rejected','expired','released') and stage<>'done'),
 'confirmed',(select count(*) from cases c join gewerkora_v2.awards a on a.job_id=c.id where a.buyer_confirmed_at is not null and a.supplier_confirmed_at is not null),
 'released',(select count(*) from cases c join gewerkora_v2.awards a on a.job_id=c.id where a.released_at is not null),
 'open_tasks',(select count(*) from gewerkora_v2.case_tasks where done_at is null),
 'due_tasks',(select count(*) from gewerkora_v2.case_tasks cross join today where done_at is null and due_on<=today.d),
 'risk_counts',(select coalesce(jsonb_object_agg(rule_key,n),'{}'::jsonb) from (select rule_key,count(*) n from gewerkora_erp.automation_signals() group by rule_key)x),
 'finance',(select jsonb_build_object('gross',coalesce(sum(gross_cents),0)::text,'net',coalesce(sum(net_cents),0)::text,'tax',coalesce(sum(vat_cents),0)::text,'paid',coalesce(sum(paid),0)::text,'open',coalesce(sum(gross_cents-paid),0)::text,'overdue',coalesce(sum(gross_cents-paid) filter(where due_on<today.d),0)::text,'expense_register_gross',(select coalesce(sum(gross_cents),0)::text from gewerkora_erp.expenses),'incoming_open',(select coalesce(sum(open_cents),0)::text from bills)) from invoices cross join today),
 'feedback',(select jsonb_build_object('customer_count',count(*) filter(where kind='customer'),'customer_average',round(avg(rating) filter(where kind='customer'),2),'supplier_count',count(*) filter(where kind='supplier'),'supplier_average',round(avg(rating) filter(where kind='supplier'),2)) from feedback),
 'case_rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.title,x.id),'[]'::jsonb) from (select c.id,j.title,c.stage,c.status,i.gross_cents::text gross_cents,i.net_cents::text net_cents,i.paid::text paid_cents,coalesce((select sum(t.minutes) from gewerkora_erp.staff_time t join gewerkora_v2.case_tasks k on k.id=t.task_id where k.job_id=c.id),0) minutes,(select f.rating from feedback f where f.job_id=c.id and f.kind='customer') customer_rating,(select f.rating from feedback f where f.job_id=c.id and f.kind='supplier') supplier_rating from cases c join gewerkora_v2.jobs j on j.id=c.id left join invoices i on i.job_id=c.id order by c.created_at desc,c.id limit 100)x),
 'staff_rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.display_name),'[]'::jsonb) from (select s.user_id id,s.display_name,(select count(*) from gewerkora_v2.staff_assignments a where a.assignee=s.user_id and a.state in ('assigned','in_progress','returned')) open_assignments,(select count(*) from gewerkora_v2.staff_assignments a where a.assignee=s.user_id and a.state='submitted') review_assignments,(select coalesce(sum(t.minutes),0) from gewerkora_erp.staff_time t cross join today where t.actor_id=s.user_id and t.work_on between today.d-29 and today.d) recorded_minutes_30d,(select coalesce(sum(h.end_min-h.start_min),0) from gewerkora_erp.staff_shifts h cross join today where h.staff_id=s.user_id and h.shift_on between today.d and today.d+6 and not exists(select 1 from gewerkora_erp.shift_cancellations x where x.shift_id=h.id)) planned_minutes_7d from gewerkora_v2.staff_members s where s.active order by s.display_name limit 100)x)
)
$function$;
CREATE OR REPLACE FUNCTION gewerkora_erp.case_cost_read()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.owner_session(); out_data jsonb;
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.job_id),'[]'::jsonb) into out_data from (
 select j.id job_id,coalesce(c.id,0)::text revision,c.hourly_cents::text,c.direct_cents::text,c.overhead_cents::text,
 t.minutes,
 case when c.id is not null then round(t.minutes*c.hourly_cents::numeric/60)::text end labor_cents,
 case when c.id is not null then (round(t.minutes*c.hourly_cents::numeric/60)+c.direct_cents+c.overhead_cents)::text end total_cost_cents,
 d.net_cents::text revenue_net_cents,
 case when c.id is not null and d.id is not null then (d.net_cents-round(t.minutes*c.hourly_cents::numeric/60)-c.direct_cents-c.overhead_cents)::text end margin_cents
 from (select id,created_at from gewerkora_v2.jobs where kind in ('request','sos','direct') order by created_at desc,id limit 100) j
 left join lateral(select * from gewerkora_erp.case_cost_versions z where z.job_id=j.id order by z.id desc limit 1)c on true
 cross join lateral(select coalesce(sum(s.minutes),0) minutes from gewerkora_erp.staff_time s join gewerkora_v2.case_tasks k on k.id=s.task_id where k.job_id=j.id)t
 left join gewerkora_erp.case_invoices l on l.job_id=j.id left join gewerkora_billing.test_documents d on d.id=l.document_id and not exists(select 1 from gewerkora_billing.test_documents cxl where cxl.original_id=d.id and cxl.kind='cancellation')
 )x;
 return jsonb_build_object('test_only',true,'locked',false,'rows',out_data);
end $function$;
CREATE OR REPLACE FUNCTION gewerkora_erp.automation_signals()
 RETURNS TABLE(rule_key text, job_id uuid, entity_key uuid, task_title text, severity integer)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
with cases as (
 select j.id,j.kind,j.status,coalesce(w.stage,'new') stage,coalesce(w.priority,case when j.kind='sos' then 'urgent' else 'normal' end) priority,w.followup_on
 from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id where j.kind in ('request','sos','direct')
), active_cases as(select * from cases where status in ('pending','open','selection','approved','contracted','paid','disputed') and stage<>'done'),
today as(select (now() at time zone 'Europe/Berlin')::date d)
select 'urgent',c.id,c.id,'[AUTO] Dringenden Vorgang intern prüfen',1 from active_cases c where c.kind='sos' or c.priority='urgent' or c.status='disputed'
union all select 'research',c.id,c.id,'[AUTO] Fachbetriebsrecherche vorbereiten',3 from active_cases c where c.status in ('pending','open') and c.stage in ('new','clarify','research') and not exists(select 1 from gewerkora_v2.case_candidates x where x.job_id=c.id) and not exists(select 1 from gewerkora_v2.case_tasks t where t.job_id=c.id and t.done_at is null)
union all select 'followup',c.id,c.id,'[AUTO] Fällige Wiedervorlage intern prüfen',2 from active_cases c,today where c.followup_on<=today.d
union all select 'invoice_due',l.job_id,l.document_id,'[AUTO] Überfällige Testforderung intern prüfen',2 from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id cross join today where not exists(select 1 from gewerkora_billing.test_documents cxl where cxl.original_id=d.id and cxl.kind='cancellation') and l.due_on<today.d and d.gross_cents>coalesce((select sum(p.cents) from gewerkora_erp.payment_entries p where p.document_id=d.id),0)
union all select 'support',t.job_id,t.id,'[AUTO] Dringenden Supportfall intern prüfen',1 from gewerkora_erp.support_tickets t join cases c on c.id=t.job_id where t.priority='urgent' and coalesce((select e.state from gewerkora_erp.support_events e where e.ticket_id=t.id order by e.id desc limit 1),'open')<>'resolved'
$function$;