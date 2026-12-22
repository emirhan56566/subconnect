create or replace function gewerkora_erp.automation_signals() returns table(rule_key text,job_id uuid,entity_key uuid,task_title text,severity int) language sql stable security invoker set search_path=pg_catalog as $gw$
with cases as (
 select j.id,j.kind,j.status,coalesce(w.stage,'new') stage,coalesce(w.priority,case when j.kind='sos' then 'urgent' else 'normal' end) priority,w.followup_on
 from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id where j.kind in ('request','sos','direct')
), active_cases as(select * from cases where status in ('pending','open','selection','approved','contracted','paid','disputed') and stage<>'done'),
today as(select (now() at time zone 'Europe/Berlin')::date d)
select 'urgent',c.id,c.id,'[AUTO] Dringenden Vorgang intern prüfen',1 from active_cases c where c.kind='sos' or c.priority='urgent' or c.status='disputed'
union all select 'research',c.id,c.id,'[AUTO] Fachbetriebsrecherche vorbereiten',3 from active_cases c where c.status in ('pending','open') and c.stage in ('new','clarify','research') and not exists(select 1 from gewerkora_v2.case_candidates x where x.job_id=c.id) and not exists(select 1 from gewerkora_v2.case_tasks t where t.job_id=c.id and t.done_at is null)
union all select 'followup',c.id,c.id,'[AUTO] Fällige Wiedervorlage intern prüfen',2 from active_cases c,today where c.followup_on<=today.d
union all select 'invoice_due',l.job_id,l.document_id,'[AUTO] Überfällige Testforderung intern prüfen',2 from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id cross join today where l.due_on<today.d and d.gross_cents>coalesce((select sum(p.cents) from gewerkora_erp.payment_entries p where p.document_id=d.id),0)
union all select 'support',t.job_id,t.id,'[AUTO] Dringenden Supportfall intern prüfen',1 from gewerkora_erp.support_tickets t join cases c on c.id=t.job_id where t.priority='urgent' and coalesce((select e.state from gewerkora_erp.support_events e where e.ticket_id=t.id order by e.id desc limit 1),'open')<>'resolved'
$gw$;
create or replace function gewerkora_erp.business_read(p_job uuid default null) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); v jsonb;
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 if p_job is null then v:=gewerkora_erp.business_metrics();
 else
 if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Case not found' using errcode='42501';end if;
 v:=jsonb_build_object('feedback',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id::bigint desc),'[]'::jsonb) from (select id::text id,kind,rating,note,created_at from gewerkora_erp.case_feedback where job_id=p_job order by case_feedback.id desc limit 50)x));
 end if;
 return jsonb_build_object('locked',false,'test_only',true,'data',v);
end $gw$;
