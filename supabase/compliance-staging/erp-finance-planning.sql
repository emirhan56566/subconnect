-- Financial planning and incoming-invoice register; not a legal accounting ledger.
-- Deliberately no bank integration, automated matching, payment initiation or invoice dispatch.
create table gewerkora_erp.incoming_bills(
 id uuid primary key default gen_random_uuid(),actor_id uuid not null references auth.users(id),
 supplier text not null check(length(btrim(supplier)) between 1 and 160),
 invoice_ref text not null check(length(btrim(invoice_ref)) between 1 and 100),
 issue_on date not null,due_on date not null check(due_on>=issue_on),
 gross_cents bigint not null check(gross_cents between 1 and 100000000),
 tax_cents bigint not null check(tax_cents between 0 and gross_cents),
 note text not null check(length(btrim(note)) between 3 and 1000),
 created_at timestamptz not null default now(),unique(supplier,invoice_ref)
);
create table gewerkora_erp.incoming_bill_events(
 id bigint generated always as identity primary key,bill_id uuid not null references gewerkora_erp.incoming_bills(id),
 actor_id uuid not null references auth.users(id),
 amount_cents bigint not null check(amount_cents between -100000000 and 100000000 and amount_cents<>0),
 effective_on date not null,note text not null check(length(btrim(note)) between 3 and 1000),
 request_key uuid not null unique,created_at timestamptz not null default now()
);
create index incoming_bill_events_lookup on gewerkora_erp.incoming_bill_events(bill_id,id desc);
create table gewerkora_erp.budget_versions(
 id bigint generated always as identity primary key,actor_id uuid not null references auth.users(id),
 period date not null check(extract(day from period)=1),
 planned_income bigint not null check(planned_income between 0 and 10000000000),
 planned_expense bigint not null check(planned_expense between 0 and 10000000000),
 opening_cash bigint not null check(opening_cash between -10000000000 and 10000000000),
 note text not null check(length(btrim(note)) between 3 and 1000),created_at timestamptz not null default now()
);
create index budget_versions_lookup on gewerkora_erp.budget_versions(period,id desc);
do $gw$ declare t text;begin
 foreach t in array array['incoming_bills','incoming_bill_events','budget_versions'] loop
 execute format('alter table gewerkora_erp.%I enable row level security',t);
 execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated,service_role',t);
 execute format('create trigger immutable_finance_history before update or delete on gewerkora_erp.%I for each row execute function gewerkora_admin_security.reject_mutation()',t);
 end loop;
end $gw$;
revoke all on all sequences in schema gewerkora_erp from public,anon,authenticated,service_role;
create function gewerkora_erp.finance_planning_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 return jsonb_build_object('locked',false,'test_only',true,
 'bills',(select coalesce(jsonb_agg(to_jsonb(x) order by x.due_on,x.id),'[]'::jsonb) from (select b.id,b.supplier,b.invoice_ref,b.issue_on,b.due_on,b.gross_cents::text gross_cents,b.tax_cents::text tax_cents,(b.gross_cents-b.tax_cents)::text net_cents,b.note,coalesce(e.paid,0)::text paid_cents,(b.gross_cents-coalesce(e.paid,0))::text open_cents,coalesce(e.rev,0)::text revision from gewerkora_erp.incoming_bills b left join lateral(select sum(amount_cents) paid,max(id) rev from gewerkora_erp.incoming_bill_events where bill_id=b.id)e on true order by b.due_on,b.id limit 100)x),
 'totals',(with x as(select b.gross_cents,b.due_on,coalesce((select sum(amount_cents) from gewerkora_erp.incoming_bill_events where bill_id=b.id),0) paid from gewerkora_erp.incoming_bills b)select jsonb_build_object('gross',coalesce(sum(gross_cents),0)::text,'paid',coalesce(sum(paid),0)::text,'open',coalesce(sum(gross_cents-paid),0)::text,'overdue',coalesce(sum(gross_cents-paid) filter(where due_on<today),0)::text) from x),
 'budget',(select coalesce(jsonb_agg(to_jsonb(x) order by x.period),'[]'::jsonb) from(select distinct on (period) period,id::text revision,planned_income::text planned_income,planned_expense::text planned_expense,opening_cash::text opening_cash,(opening_cash+planned_income-planned_expense)::text projected_cash,note from gewerkora_erp.budget_versions order by period,id desc limit 60)x),
 'events',(select coalesce(jsonb_agg(to_jsonb(x) order by x.effective_on desc,x.created_at desc),'[]'::jsonb) from(select b.supplier,b.invoice_ref,e.amount_cents::text amount_cents,e.effective_on,e.note,e.created_at from gewerkora_erp.incoming_bill_events e join gewerkora_erp.incoming_bills b on b.id=e.bill_id order by e.effective_on desc,e.created_at desc limit 100)x));
end $gw$;
create function gewerkora_erp.finance_planning_write(p_mode text,p_data jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); today date:=(now() at time zone 'Europe/Berlin')::date; dt date; due date; amount bigint; paid bigint; rev bigint; target uuid; key uuid; b gewerkora_erp.incoming_bills%rowtype;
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
end $gw$;
revoke all on function gewerkora_erp.finance_planning_read(),gewerkora_erp.finance_planning_write(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.finance_planning_read(),gewerkora_erp.finance_planning_write(text,jsonb) to authenticated;
create function public.gw_erp_finance_planning_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.finance_planning_read() $gw$;
create function public.gw_erp_finance_planning_write(p_mode text,p_data jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.finance_planning_write(p_mode,p_data) $gw$;
revoke all on function public.gw_erp_finance_planning_read(),public.gw_erp_finance_planning_write(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_finance_planning_read(),public.gw_erp_finance_planning_write(text,jsonb) to authenticated;
