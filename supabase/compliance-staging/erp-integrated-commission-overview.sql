-- One authoritative read model for case-linked commission planning, invoices and payments.
create function gewerkora_erp.commission_rows()
returns table(job_id uuid,title text,stage text,job_status text,plan_gross_cents bigint,legacy_cents bigint,legacy_status text,document_id uuid,document_number text,net_cents bigint,gross_cents bigint,paid_cents bigint,open_cents bigint,commission_state text,mail_state text,conflict boolean)
language sql stable set search_path=pg_catalog as $gw$
with plans as (select distinct on(job_id) job_id,gross_cents from gewerkora_erp.fee_plans order by job_id,id desc),
docs as (select l.job_id,d.id,d.document_number,d.net_cents,d.gross_cents,exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') cancelled,
 coalesce((select sum(p.cents)::bigint from gewerkora_erp.payment_entries p where p.document_id=d.id),0) paid,
 (select e.event from gewerkora_admin_security.invoice_mail_attempts a join gewerkora_admin_security.invoice_mail_events e on e.attempt_id=a.id where a.document_id=d.id order by e.recorded_at desc,e.id desc limit 1) mail
 from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id),
legacy as (select job_id,sum(amount_cents)::bigint amount,case when bool_and(status='paid') then 'paid' when bool_and(status='unpaid') then 'unpaid' else 'review' end status from gewerkora_v2.commissions group by job_id)
select j.id,j.title,coalesce(w.stage,'new'),j.status,p.gross_cents,c.amount,c.status,d.id,d.document_number,d.net_cents,d.gross_cents,d.paid,
 case when d.id is not null and not d.cancelled then greatest(d.gross_cents-d.paid,0) end,
 case when d.cancelled then 'cancelled' when d.id is not null and d.paid=d.gross_cents then 'paid' when d.id is not null and d.paid>0 then 'partial' when d.id is not null then 'invoiced' when c.job_id is not null and p.job_id is not null then 'review' when c.job_id is not null then 'legacy' when p.job_id is not null and w.stage='done' then 'closed_planned' when p.job_id is not null then 'planned' else 'missing' end,
 coalesce(d.mail,'not_recorded'), c.job_id is not null and (p.job_id is not null or d.job_id is not null)
from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id left join plans p on p.job_id=j.id left join docs d on d.job_id=j.id left join legacy c on c.job_id=j.id
where j.kind in ('request','sos','direct') and (p.job_id is not null or d.job_id is not null or c.job_id is not null or w.stage='done')
$gw$;
revoke all on function gewerkora_erp.commission_rows() from public,anon,authenticated,service_role;
create function gewerkora_erp.commission_overview() returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 return (with rows as materialized (select * from gewerkora_erp.commission_rows())
 select jsonb_build_object('test_only',true,'verified_billing',false,
 'planned_gross_cents',coalesce(sum(plan_gross_cents) filter(where commission_state in ('planned','closed_planned')),0)::text,
 'invoiced_net_cents',coalesce(sum(net_cents) filter(where commission_state in ('invoiced','partial','paid')),0)::text,
 'invoiced_gross_cents',coalesce(sum(gross_cents) filter(where commission_state in ('invoiced','partial','paid')),0)::text,
 'paid_gross_cents',coalesce(sum(paid_cents) filter(where commission_state in ('invoiced','partial','paid')),0)::text,
 'open_gross_cents',coalesce(sum(open_cents),0)::text,
 'closed_missing',count(*) filter(where commission_state='missing'),
 'legacy_count',count(*) filter(where legacy_cents is not null),'conflicts',count(*) filter(where conflict),
 'total',count(*),
 'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.title,x.job_id),'[]'::jsonb) from (select job_id,title,stage,job_status,plan_gross_cents::text plan_gross_cents,legacy_cents::text legacy_cents,legacy_status,document_id,document_number,net_cents::text net_cents,gross_cents::text gross_cents,paid_cents::text paid_cents,open_cents::text open_cents,commission_state,mail_state,conflict from rows order by title,job_id limit 200)x),
 'unlinked_documents',(select coalesce(jsonb_agg(to_jsonb(x) order by x.document_number),'[]'::jsonb) from (select d.document_number,d.kind,d.gross_cents::text gross_cents,exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') cancelled from gewerkora_billing.test_documents d where d.kind in ('invoice','replacement') and not exists(select 1 from gewerkora_erp.case_invoices l where l.document_id=d.id) order by d.created_at desc limit 100)x))
 from rows);
end $gw$;
revoke all on function gewerkora_erp.commission_overview() from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.commission_overview() to authenticated;
create function public.gw_erp_commission_overview() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.commission_overview() $gw$;
revoke all on function public.gw_erp_commission_overview() from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_commission_overview() to authenticated;
