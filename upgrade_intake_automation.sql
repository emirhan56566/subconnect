create or replace function public.sc_prepare_intake() returns trigger language plpgsql security definer set search_path='' as $$
declare e text; c uuid;
begin
 if new.follow_up is null then new.follow_up := (new.created_at at time zone 'Europe/Berlin')::date + case when new.kind='sos' then 0 else 1 end; end if;
 if new.is_test then return new; end if;
 e:=lower(trim(coalesce(new.payload->>'email','')));
 if e !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' then return new; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(e,862319));
 select id into c from public.sc_customers where lower(trim(email))=e;
 if c is null then
 insert into public.sc_customers(name,email,phone,notes) values(new.payload->>'name',e,coalesce(new.payload->>'phone',''),'Automatisch aus Anfrage angelegt; Kontaktdaten noch nicht verifiziert.') on conflict do nothing returning id into c;
 if c is null then select id into c from public.sc_customers where lower(trim(email))=e; end if;
 end if;
 new.customer_id:=c;
 return new;
end $$;
revoke all on function public.sc_prepare_intake() from public,anon,authenticated;
create trigger sc_prepare_intake before insert on public.sc_requests for each row execute function public.sc_prepare_intake();
create or replace function public.sc_link_customer(p_id uuid,p_customer uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsführung'; end if;
 if not exists(select 1 from public.sc_customers where id=p_customer) then raise exception 'Kunde fehlt'; end if;
 update public.sc_requests set customer_id=p_customer where id=p_id and not is_test;
 if not found then raise exception 'Geschäftsvorgang fehlt oder Testanfrage'; end if;
 insert into public.sc_audit(request_id,actor,action) values(p_id,auth.uid(),'Kundenakte zugeordnet');
end $$;
CREATE OR REPLACE FUNCTION public.sc_executive_metrics()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d date:=(now() at time zone 'Europe/Berlin')::date; result jsonb;
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 select jsonb_build_object(
 'requests',(select count(*) from public.sc_requests where not is_test),
 'new',(select count(*) from public.sc_requests where not is_test and status='Neu'),
 'qualified',(select count(*) from public.sc_progress p where exists(select 1 from public.sc_requests r where r.id=p.request_id and not r.is_test) and code='qualify' and done),
 'fee_agreed',(select count(*) from public.sc_progress p where exists(select 1 from public.sc_requests r where r.id=p.request_id and not r.is_test) and code='fee' and done),
 'handover',(select count(*) from public.sc_progress p where exists(select 1 from public.sc_requests r where r.id=p.request_id and not r.is_test) and code='handover' and done),
 'contract',(select count(*) from public.sc_progress p where exists(select 1 from public.sc_requests r where r.id=p.request_id and not r.is_test) and code='contract' and done),
 'claim_count',(select count(*) from public.sc_progress p where exists(select 1 from public.sc_requests r where r.id=p.request_id and not r.is_test) and code='claim' and done),
 'claim_net',(select coalesce(sum(r.commission),0) from public.sc_requests r where not r.is_test and exists(select 1 from public.sc_progress p where p.request_id=r.id and p.code='claim' and p.done)),
 'commission_recorded',(select coalesce(sum(commission),0) from public.sc_requests where not is_test),
 'pending_approvals',(select count(*) from public.sc_approvals where state='pending'),
 'overdue_tasks',(select count(*) from public.sc_tasks t where exists(select 1 from public.sc_requests r where r.id=t.request_id and not r.is_test) and not done and due<d),
 'overdue_cases',(select count(*) from public.sc_requests where not is_test and follow_up<d and status not in ('Abgeschlossen','Abgelehnt')),
 'overdue_calendar',(select count(*) from public.sc_calendar_items where not done and due<d and category<>'Persönlich'),
 'unconfirmed_deadlines',(select count(*) from public.sc_calendar_items where not confirmed and not done and category<>'Persönlich'),
 'overdue_records',(select count(*) from public.sc_business_records where due<d and status not in ('done','cancelled')),
 'overdue_processes',(select count(*) from public.sc_process_runs where due<d and completed_at is null),
 'snapshot',(select to_jsonb(f) - 'created_by' from public.sc_finance_snapshot f order by as_of desc,created_at desc,id desc limit 1)
 ) into result; return result;
end $function$
;
