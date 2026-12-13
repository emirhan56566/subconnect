-- Balanced synthetic journal, NOT SKR03/SKR04, DATEV or statutory accounts.
create table gewerkora_erp.lab_journal(
 id bigint generated always as identity primary key, actor_id uuid not null references auth.users(id),
 booked_on date not null, reference text not null check(length(btrim(reference)) between 3 and 100),
 description text not null check(length(btrim(description)) between 3 and 500),
 debit text not null check(debit in ('cash_test','receivable','payable','income','expense','tax_test','equity_test')),
 credit text not null check(credit in ('cash_test','receivable','payable','income','expense','tax_test','equity_test')),
 cents bigint not null check(cents between 1 and 10000000000),
 reversal_of bigint unique references gewerkora_erp.lab_journal(id), request_key uuid not null unique,
 created_at timestamptz not null default now(),check(debit<>credit)
);
alter table gewerkora_erp.lab_journal enable row level security;
revoke all on gewerkora_erp.lab_journal from public,anon,authenticated,service_role;
revoke all on sequence gewerkora_erp.lab_journal_id_seq from public,anon,authenticated,service_role;
create trigger immutable_lab_journal before update or delete on gewerkora_erp.lab_journal for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_erp.lab_journal_metrics() returns jsonb language sql stable security invoker set search_path=pg_catalog as $gw$
select jsonb_build_object('count',(select count(*) from gewerkora_erp.lab_journal),'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.seq desc),'[]'::jsonb) from (select j.id seq,j.id::text revision,j.booked_on,j.reference,j.description,j.debit,j.credit,j.cents::text cents,j.reversal_of::text reversal_of,exists(select 1 from gewerkora_erp.lab_journal r where r.reversal_of=j.id) reversed from gewerkora_erp.lab_journal j order by j.id desc limit 200)x),
 'balances',(select coalesce(jsonb_agg(to_jsonb(x) order by x.account),'[]'::jsonb) from(select account,sum(d)::text debit,sum(c)::text credit,(sum(d)-sum(c))::text balance from(select debit account,cents d,0::bigint c from gewerkora_erp.lab_journal union all select credit,0,cents from gewerkora_erp.lab_journal)y group by account)x))
$gw$;
create function gewerkora_erp.lab_journal_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session();
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 return jsonb_build_object('locked',false,'test_only',true,'data',gewerkora_erp.lab_journal_metrics());
end $gw$;
create function gewerkora_erp.lab_journal_write(p_data jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); v gewerkora_erp.lab_journal%rowtype; key uuid; dt date; orig bigint; today date:=(now() at time zone 'Europe/Berlin')::date;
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
end $gw$;
revoke all on function gewerkora_erp.lab_journal_metrics(),gewerkora_erp.lab_journal_read(),gewerkora_erp.lab_journal_write(jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.lab_journal_read(),gewerkora_erp.lab_journal_write(jsonb) to authenticated;
create function public.gw_erp_lab_journal_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.lab_journal_read() $gw$;
create function public.gw_erp_lab_journal_write(p_data jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.lab_journal_write(p_data) $gw$;
revoke all on function public.gw_erp_lab_journal_read(),public.gw_erp_lab_journal_write(jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_lab_journal_read(),public.gw_erp_lab_journal_write(jsonb) to authenticated;
-- Manual activation of versioned three-step internal task templates. No external actions.
create table gewerkora_erp.workflow_runs(
 id uuid primary key default gen_random_uuid(),job_id uuid not null references gewerkora_v2.jobs(id),
 workflow_id uuid not null,workflow_revision bigint not null references gewerkora_erp.management_records(id),
 actor_id uuid not null references auth.users(id),task_ids uuid[] not null check(cardinality(task_ids)=3),
 created_at timestamptz not null default now(),unique(job_id,workflow_revision)
);
alter table gewerkora_erp.workflow_runs enable row level security;
revoke all on gewerkora_erp.workflow_runs from public,anon,authenticated,service_role;
create trigger immutable_workflow_runs before update or delete on gewerkora_erp.workflow_runs for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_erp.workflow_apply(p_job uuid,p_template uuid,p_revision bigint,p_test boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); v gewerkora_erp.management_records%rowtype; t uuid; ids uuid[]:=array[]::uuid[]; n int; today date:=(now() at time zone 'Europe/Berlin')::date;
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
end $gw$;
revoke all on function gewerkora_erp.workflow_apply(uuid,uuid,bigint,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.workflow_apply(uuid,uuid,bigint,boolean) to authenticated;
create function public.gw_erp_workflow_apply(p_job uuid,p_template uuid,p_revision bigint,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.workflow_apply(p_job,p_template,p_revision,p_test) $gw$;
revoke all on function public.gw_erp_workflow_apply(uuid,uuid,bigint,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_workflow_apply(uuid,uuid,bigint,boolean) to authenticated;
