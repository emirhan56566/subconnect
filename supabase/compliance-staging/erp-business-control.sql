-- Business control figures and recorded test feedback; no tax accounting or real financial decisions.
create table gewerkora_erp.case_feedback(
 id bigint generated always as identity primary key,job_id uuid not null references gewerkora_v2.jobs(id),
 actor_id uuid not null references auth.users(id),kind text not null check(kind in ('customer','supplier')),
 rating int not null check(rating between 1 and 5),note text not null check(length(btrim(note)) between 3 and 1000),
 created_at timestamptz not null default now()
);
create index case_feedback_lookup on gewerkora_erp.case_feedback(job_id,kind,id desc);
alter table gewerkora_erp.case_feedback enable row level security;
revoke all on gewerkora_erp.case_feedback from public,anon,authenticated,service_role;
revoke all on sequence gewerkora_erp.case_feedback_id_seq from public,anon,authenticated,service_role;
create trigger immutable_case_feedback before update or delete on gewerkora_erp.case_feedback for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_erp.business_metrics() returns jsonb language sql stable security invoker set search_path=pg_catalog as $gw$
with cases as(select j.id,j.status,j.kind,j.created_at,coalesce(w.stage,'new') stage from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id where j.kind in ('request','sos','direct')),
feedback as(select distinct on (f.job_id,f.kind) f.job_id,f.kind,f.rating from gewerkora_erp.case_feedback f order by f.job_id,f.kind,f.id desc),
today as(select (now() at time zone 'Europe/Berlin')::date d),
invoices as(select l.job_id,d.gross_cents,d.net_cents,d.vat_cents,l.due_on,coalesce((select sum(p.cents) from gewerkora_erp.payment_entries p where p.document_id=d.id),0) paid from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id),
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
$gw$;
create function gewerkora_erp.business_read(p_job uuid default null) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); v jsonb;
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 if p_job is null then v:=gewerkora_erp.business_metrics();
 else
 if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Case not found' using errcode='42501';end if;
 v:=jsonb_build_object('feedback',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select id::text id,kind,rating,note,created_at from gewerkora_erp.case_feedback where job_id=p_job order by case_feedback.id desc limit 50)x));
 end if;
 return jsonb_build_object('locked',false,'test_only',true,'data',v);
end $gw$;
create function gewerkora_erp.feedback_write(p_job uuid,p_kind text,p_rating int,p_note text,p_expected bigint,p_test boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); v bigint;
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or p_kind not in ('customer','supplier') then raise exception 'Test-only guard';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case not found';end if;
 select coalesce(max(id),0) into v from gewerkora_erp.case_feedback where job_id=p_job and kind=p_kind;
 if v is distinct from p_expected then raise exception 'Feedback changed' using errcode='40001';end if;
 insert into gewerkora_erp.case_feedback(job_id,actor_id,kind,rating,note) values(p_job,auth.uid(),p_kind,p_rating,btrim(p_note));
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.business_metrics(),gewerkora_erp.business_read(uuid),gewerkora_erp.feedback_write(uuid,text,int,text,bigint,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.business_read(uuid),gewerkora_erp.feedback_write(uuid,text,int,text,bigint,boolean) to authenticated;
create function public.gw_erp_business_read(p_job uuid default null) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.business_read(p_job) $gw$;
create function public.gw_erp_feedback_write(p_job uuid,p_kind text,p_rating int,p_note text,p_expected bigint,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.feedback_write(p_job,p_kind,p_rating,p_note,p_expected,p_test) $gw$;
revoke all on function public.gw_erp_business_read(uuid),public.gw_erp_feedback_write(uuid,text,int,text,bigint,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_business_read(uuid),public.gw_erp_feedback_write(uuid,text,int,text,bigint,boolean) to authenticated;
