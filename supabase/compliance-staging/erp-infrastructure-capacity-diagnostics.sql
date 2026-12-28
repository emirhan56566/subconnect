-- R18: owner-only backup evidence and recent receipt diagnostics. No sending or backup export.
create table gewerkora_erp.capacity_backup_evidence(
  kind text primary key check(kind in ('database','storage','restore_test')),
  completed_on date not null,
  recorded_at timestamptz not null default now(),
  actor_id uuid not null references auth.users(id)
);
alter table gewerkora_erp.capacity_backup_evidence enable row level security;
revoke all on gewerkora_erp.capacity_backup_evidence from public,anon,authenticated,service_role;

create function gewerkora_erp.capacity_owner_diagnostics() returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 return jsonb_build_object('internal_only',true,
 'measured_at',now(),
 'last_snapshot',(select max(measured_at) from gewerkora_erp.capacity_history),
 'backups',(select coalesce(jsonb_object_agg(kind,jsonb_build_object('completed_on',completed_on,'recorded_at',recorded_at)),'{}'::jsonb) from gewerkora_erp.capacity_backup_evidence),
 'accepted_receipts',(select coalesce(jsonb_agg(to_jsonb(x) order by x.finished_at desc),'[]'::jsonb) from
   (select job_id,inquiry_number,finished_at from gewerkora_erp.receipt_mail_archive where state='accepted' and provider_id is not null order by finished_at desc limit 10)x));
end $gw$;
create function gewerkora_erp.capacity_owner_backup_record(p_kind text,p_completed_on date) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 if p_kind is null or p_kind not in ('database','storage','restore_test') or p_completed_on is null or p_completed_on>(now() at time zone 'Europe/Berlin')::date or p_completed_on<date '2000-01-01' then raise exception 'Invalid backup evidence';end if;
 insert into gewerkora_erp.capacity_backup_evidence(kind,completed_on,actor_id) values(p_kind,p_completed_on,auth.uid())
 on conflict(kind) do update set completed_on=excluded.completed_on,recorded_at=now(),actor_id=excluded.actor_id;
 return jsonb_build_object('recorded',true,'internal_only',true);
end $gw$;
create function public.gw_erp_capacity_diagnostics() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.capacity_owner_diagnostics() $gw$;
create function public.gw_erp_capacity_backup_record(p_kind text,p_completed_on date) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.capacity_owner_backup_record(p_kind,p_completed_on) $gw$;
revoke all on function gewerkora_erp.capacity_owner_diagnostics(),gewerkora_erp.capacity_owner_backup_record(text,date),public.gw_erp_capacity_diagnostics(),public.gw_erp_capacity_backup_record(text,date) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.capacity_owner_diagnostics(),gewerkora_erp.capacity_owner_backup_record(text,date),public.gw_erp_capacity_diagnostics(),public.gw_erp_capacity_backup_record(text,date) to authenticated;
