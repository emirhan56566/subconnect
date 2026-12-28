-- Case-level test controlling. No statutory accounts or payment actions.
create table gewerkora_erp.case_cost_versions(
 id bigint generated always as identity primary key,
 job_id uuid not null references gewerkora_v2.jobs(id),
 actor_id uuid not null references auth.users(id),
 hourly_cents bigint not null check(hourly_cents between 0 and 1000000),
 direct_cents bigint not null check(direct_cents between 0 and 100000000),
 overhead_cents bigint not null check(overhead_cents between 0 and 100000000),
 created_at timestamptz not null default now()
);
create index case_cost_versions_job_idx on gewerkora_erp.case_cost_versions(job_id,id desc);
alter table gewerkora_erp.case_cost_versions enable row level security;
revoke all on gewerkora_erp.case_cost_versions from public,anon,authenticated,service_role;
create trigger immutable_case_cost_versions before update or delete on gewerkora_erp.case_cost_versions for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_erp.case_cost_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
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
 left join gewerkora_erp.case_invoices l on l.job_id=j.id left join gewerkora_billing.test_documents d on d.id=l.document_id
 )x;
 return jsonb_build_object('test_only',true,'locked',false,'rows',out_data);
end $gw$;
create function gewerkora_erp.case_cost_write(p_job uuid,p_expected bigint,p_hourly bigint,p_direct bigint,p_overhead bigint,p_test boolean) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh();
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled) then raise exception 'Test-only guard';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case not found';end if;
 if coalesce((select max(id) from gewerkora_erp.case_cost_versions where job_id=p_job),0) is distinct from p_expected then raise exception 'Record changed' using errcode='40001';end if;
 insert into gewerkora_erp.case_cost_versions(job_id,actor_id,hourly_cents,direct_cents,overhead_cents) values(p_job,auth.uid(),p_hourly,p_direct,p_overhead);
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),'erp.controlling.case_cost',p_job);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.case_cost_read(),gewerkora_erp.case_cost_write(uuid,bigint,bigint,bigint,bigint,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.case_cost_read(),gewerkora_erp.case_cost_write(uuid,bigint,bigint,bigint,bigint,boolean) to authenticated;
create function public.gw_erp_case_cost_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.case_cost_read() $gw$;
create function public.gw_erp_case_cost_write(p_job uuid,p_expected bigint,p_hourly bigint,p_direct bigint,p_overhead bigint,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.case_cost_write(p_job,p_expected,p_hourly,p_direct,p_overhead,p_test) $gw$;
revoke all on function public.gw_erp_case_cost_read(),public.gw_erp_case_cost_write(uuid,bigint,bigint,bigint,bigint,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_case_cost_read(),public.gw_erp_case_cost_write(uuid,bigint,bigint,bigint,bigint,boolean) to authenticated;
