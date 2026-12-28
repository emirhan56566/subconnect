-- Fixed synthetic AI tasks only. No company data or free-form queries leave the database.
create table gewerkora_erp.ai_test_attempts(
 id uuid primary key default gen_random_uuid(),actor_id uuid not null references auth.users(id),
 task text not null check(task in ('needs','matching','offers','email','document','report','risk','workflow')),
 created_at timestamptz not null default now()
);
alter table gewerkora_erp.ai_test_attempts enable row level security;
revoke all on gewerkora_erp.ai_test_attempts from public,anon,authenticated,service_role;
create trigger immutable_ai_test_attempts before update or delete on gewerkora_erp.ai_test_attempts for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_erp.ai_test_claim(p_task text) returns uuid language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); v uuid;
begin
 perform gewerkora_admin_security.require_lease();
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or p_task not in ('needs','matching','offers','email','document','report','risk','workflow') then raise exception 'Test-only guard';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-ai-test-quota',0));
 if (select count(*) from gewerkora_erp.ai_test_attempts where created_at>now()-interval '24 hours')>=10 then raise exception 'Daily test quota reached';end if;
 insert into gewerkora_erp.ai_test_attempts(actor_id,task) values(auth.uid(),p_task) returning id into v;
 return v;
end $gw$;
revoke all on function gewerkora_erp.ai_test_claim(text) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.ai_test_claim(text) to authenticated;
create function public.gw_erp_ai_test_claim(p_task text) returns uuid language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.ai_test_claim(p_task) $gw$;
revoke all on function public.gw_erp_ai_test_claim(text) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_ai_test_claim(text) to authenticated;
