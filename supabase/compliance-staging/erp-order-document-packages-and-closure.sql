create function gewerkora_erp.order_doc_batch(p_job uuid,p_kinds text[],p_confirm boolean) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); k text; result jsonb:='[]'::jsonb;
begin
 if p_confirm is distinct from true or p_kinds is null or cardinality(p_kinds) not between 1 and 17 or exists(select 1 from unnest(p_kinds) x where x is null) or cardinality(p_kinds)<>(select count(distinct x) from unnest(p_kinds) x) then raise exception 'Invalid document selection';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job for update;
 if not found or gewerkora_erp.case_number_info(p_job)->>'order_number' is null then raise exception 'Order required';end if;
 foreach k in array p_kinds loop
  result:=result||jsonb_build_array(gewerkora_erp.order_doc_record(p_job,gen_random_uuid(),0,'generate',jsonb_build_object('kind',k),auth.uid(),sid));
 end loop;
 return jsonb_build_object('recorded',true,'draft_only',true,'external_action',false,'documents',result);
end $gw$;
revoke all on function gewerkora_erp.order_doc_batch(uuid,text[],boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.order_doc_batch(uuid,text[],boolean) to authenticated;
create function public.gw_erp_order_doc_batch(p_job uuid,p_kinds text[],p_confirm boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.order_doc_batch(p_job,p_kinds,p_confirm) $gw$;
revoke all on function public.gw_erp_order_doc_batch(uuid,text[],boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_order_doc_batch(uuid,text[],boolean) to authenticated;

-- Internal closing review is separate from case_work's operational phase.
create table gewerkora_erp.order_closure_reviews(
 id bigint generated always as identity primary key,
 job_id uuid not null references gewerkora_v2.jobs(id),
 actor_id uuid not null references auth.users(id),
 snapshot jsonb not null, created_at timestamptz not null default now()
);
create index gw_order_closure_latest on gewerkora_erp.order_closure_reviews(job_id,id desc);
alter table gewerkora_erp.order_closure_reviews enable row level security;
revoke all on gewerkora_erp.order_closure_reviews from public,anon,authenticated,service_role;
create trigger gw_order_closure_immutable before update or delete on gewerkora_erp.order_closure_reviews for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_erp.order_close_snapshot(p_job uuid) returns jsonb language sql stable set search_path=pg_catalog as $gw$
with docs as (select distinct on(document_id) id,state from gewerkora_erp.order_doc_versions where job_id=p_job order by document_id,id desc),
inv as (select d.id,d.gross_cents,d.net_cents,l.plan_id,exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') cancelled,coalesce((select sum(p.cents)::bigint from gewerkora_erp.payment_entries p where p.document_id=d.id),0) paid from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id where l.job_id=p_job)
select jsonb_build_object('order_number',gewerkora_erp.case_number_info(p_job)->>'order_number',
 'stage',coalesce((select stage from gewerkora_v2.case_work where job_id=p_job),'new'),
 'open_tasks',(select count(*) from gewerkora_v2.case_tasks where job_id=p_job and done_at is null),
 'task_revision',(select coalesce(max(greatest(created_at,done_at))::text,'') from gewerkora_v2.case_tasks where job_id=p_job),
 'drafts',(select count(*) from docs where state='draft'),'documents',(select count(*) from docs),
 'document_revision',(select coalesce(max(id),0)::text from docs),
 'fee_revision',(select coalesce(max(id),0)::text from gewerkora_erp.fee_plans where job_id=p_job),
 'invoice',(select to_jsonb(i) from inv i),
 'payment_revision',(select coalesce(max(p.id),0)::text from gewerkora_erp.payment_entries p join inv i on i.id=p.document_id),
 'case_updated_at',(select updated_at from gewerkora_v2.case_work where job_id=p_job),
 'status',(select status from gewerkora_v2.jobs where id=p_job),'pilot',gewerkora_erp.is_pilot_case(p_job))
$gw$;
revoke all on function gewerkora_erp.order_close_snapshot(uuid) from public,anon,authenticated,service_role;
create function gewerkora_erp.order_close_ready(p_snapshot jsonb) returns boolean language sql immutable set search_path=pg_catalog as $gw$
select coalesce(p_snapshot->>'order_number' is not null and p_snapshot->>'stage'='done' and (p_snapshot->>'open_tasks')::bigint=0 and (p_snapshot->>'drafts')::bigint=0 and (p_snapshot->>'documents')::bigint>0 and p_snapshot->>'status' not in ('rejected','expired','disputed') and (p_snapshot->'invoice'='null'::jsonb or ((p_snapshot->'invoice'->>'cancelled')::boolean=false and (p_snapshot->'invoice'->>'gross_cents')::bigint=(p_snapshot->'invoice'->>'paid')::bigint)),false)
$gw$;
revoke all on function gewerkora_erp.order_close_ready(jsonb) from public,anon,authenticated,service_role;
create function gewerkora_erp.order_closure(p_job uuid,p_action text,p_confirm boolean default false) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); s jsonb; last jsonb; ready boolean;
begin
 if p_action not in ('read','confirm') then raise exception 'Invalid action';end if;
 if p_action='confirm' then perform 1 from gewerkora_v2.jobs where id=p_job for update;end if;
 s:=gewerkora_erp.order_close_snapshot(p_job);
 if s->>'order_number' is null then raise exception 'Order required';end if;
 ready:=gewerkora_erp.order_close_ready(s);
 select snapshot into last from gewerkora_erp.order_closure_reviews where job_id=p_job order by id desc limit 1;
 if p_action='confirm' then
  if not ready or p_confirm is distinct from true then raise exception 'Closing checklist incomplete';end if;
  if last is distinct from s then insert into gewerkora_erp.order_closure_reviews(job_id,actor_id,snapshot) values(p_job,auth.uid(),s);end if;
  last:=s;
 end if;
 return jsonb_build_object('internal_only',true,'ready',ready,'confirmed',ready and last is not distinct from s,'snapshot',s,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.order_closure(uuid,text,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.order_closure(uuid,text,boolean) to authenticated;
create function public.gw_erp_order_closure(p_job uuid,p_action text,p_confirm boolean default false) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.order_closure(p_job,p_action,p_confirm) $gw$;
revoke all on function public.gw_erp_order_closure(uuid,text,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_order_closure(uuid,text,boolean) to authenticated;