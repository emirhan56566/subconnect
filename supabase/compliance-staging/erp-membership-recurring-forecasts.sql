-- Recurring internal membership billing forecasts; no actual invoices or charges.
create function gewerkora_erp.membership_due_periods() returns table(membership_id uuid,membership_revision bigint,membership_label text,period_index int,due_on date,gross_cents text)
language sql stable set search_path=pg_catalog as $gw$
select m.record_id,m.id,m.label,g.n,((m.data->>'start_on')::date+make_interval(months=>g.n*(case when m.data->'tariff_snapshot'->>'interval'='year' then 12 else 1 end)))::date,m.data->'tariff_snapshot'->>'gross_cents'
from gewerkora_erp.management_latest('membership') m cross join generate_series(0,120) g(n)
where m.data->>'state'='test_active'
and ((m.data->>'start_on')::date+make_interval(months=>g.n*(case when m.data->'tariff_snapshot'->>'interval'='year' then 12 else 1 end)))::date <= least((now() at time zone 'Europe/Berlin')::date,coalesce(nullif(m.data->>'end_on','')::date,'infinity'::date))
and not exists(select 1 from gewerkora_erp.management_latest('membership_charge') c where c.data->>'membership_id'=m.record_id::text and c.data->>'period_index'=g.n::text)
$gw$;
revoke all on function gewerkora_erp.membership_due_periods() from public,anon,authenticated,service_role;
create table gewerkora_erp.membership_auto_config(
 singleton boolean primary key default true check(singleton),enabled boolean not null default false,revision bigint not null default 0,
 actor_id uuid references auth.users(id),changed_at timestamptz not null default now()
);
insert into gewerkora_erp.membership_auto_config(singleton) values(true);
alter table gewerkora_erp.membership_auto_config enable row level security;
revoke all on gewerkora_erp.membership_auto_config from public,anon,authenticated,service_role;
create function gewerkora_erp.membership_auto_tick(p_kind text) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare a uuid; item record; n int:=0; remaining int; cfg gewerkora_erp.membership_auto_config%rowtype;
begin
 if p_kind not in ('manual','scheduled') then raise exception 'Invalid run';end if;
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled) or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then return jsonb_build_object('blocked',true,'created',0);end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-management:membership',0));
 perform pg_advisory_xact_lock(hashtextextended('gw-management:membership_charge',0));
 select * into strict cfg from gewerkora_erp.membership_auto_config where singleton;
 if p_kind='scheduled' and not cfg.enabled then return jsonb_build_object('blocked',false,'created',0,'test_only',true,'external_action',false);end if;
 select user_id into strict a from gewerkora_v2.owner_identity where singleton;
 if not exists(select 1 from auth.users u where u.id=a and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until<=now())) then return jsonb_build_object('blocked',true,'created',0);end if;
 select greatest(0,100-count(*))::int into remaining from gewerkora_erp.management_latest('membership_charge');
 for item in select * from gewerkora_erp.membership_due_periods() order by due_on,membership_id,period_index limit least(remaining,20) loop
  insert into gewerkora_erp.management_records(record_id,kind,actor_id,label,data) values(gen_random_uuid(),'membership_charge',a,left(item.membership_label||' · Periode '||item.period_index,160),jsonb_build_object('membership_id',item.membership_id,'membership_label',item.membership_label,'membership_revision',item.membership_revision::text,'period_index',item.period_index,'due_on',item.due_on,'gross_cents',item.gross_cents,'state','test_forecast'));
  insert into gewerkora_v2.audit_log(actor,action,entity_id) values(a,'erp.membership.forecast',item.membership_id);
  n:=n+1;
 end loop;
 return jsonb_build_object('blocked',false,'created',n,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.membership_auto_tick(text) from public,anon,authenticated,service_role;
create function gewerkora_erp.membership_auto_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); cfg gewerkora_erp.membership_auto_config%rowtype;
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 select * into strict cfg from gewerkora_erp.membership_auto_config where singleton;
 return jsonb_build_object('locked',false,'test_only',true,'enabled',cfg.enabled,'revision',cfg.revision::text,
 'due_count',(select count(*) from gewerkora_erp.membership_due_periods()),
 'due_cents',(select coalesce(sum(gross_cents::bigint),0)::text from gewerkora_erp.membership_due_periods()),
 'periods',(select coalesce(jsonb_agg(to_jsonb(x) order by x.due_on,x.membership_id,x.period_index),'[]'::jsonb) from (select * from gewerkora_erp.membership_due_periods() order by due_on,membership_id,period_index limit 30)x),
 'forecast_count',(select count(*) from gewerkora_erp.management_latest('membership_charge')));
end $gw$;
create function gewerkora_erp.membership_auto_write(p_action text,p_expected bigint,p_enabled boolean,p_test boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only guard';end if;
 if p_action='run' then return gewerkora_erp.membership_auto_tick('manual');end if;
 if p_action is distinct from 'configure' or p_enabled is null then raise exception 'Invalid action';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-management:membership_charge',0));
 update gewerkora_erp.membership_auto_config set enabled=p_enabled,revision=revision+1,changed_at=now(),actor_id=auth.uid() where singleton and revision=p_expected;
 if not found then raise exception 'Configuration changed' using errcode='40001';end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.membership_auto_read(),gewerkora_erp.membership_auto_write(text,bigint,boolean,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.membership_auto_read(),gewerkora_erp.membership_auto_write(text,bigint,boolean,boolean) to authenticated;
create function public.gw_erp_membership_auto_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.membership_auto_read() $gw$;
create function public.gw_erp_membership_auto_write(p_action text,p_expected bigint,p_enabled boolean,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.membership_auto_write(p_action,p_expected,p_enabled,p_test) $gw$;
revoke all on function public.gw_erp_membership_auto_read(),public.gw_erp_membership_auto_write(text,bigint,boolean,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_membership_auto_read(),public.gw_erp_membership_auto_write(text,bigint,boolean,boolean) to authenticated;
select cron.schedule('gw-erp-membership-forecast','10 5 * * *',$cron$select gewerkora_erp.membership_auto_tick('scheduled');$cron$);
