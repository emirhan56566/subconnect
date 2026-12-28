-- Owner-only infrastructure monitoring. No external send, quota changes, or secrets.
create table gewerkora_erp.capacity_provider_readings(
 metric text primary key check(metric in ('resend_day','resend_month','render_bandwidth','supabase_egress','supabase_cached_egress','supabase_edge','supabase_mau')),
 used numeric(20,3) not null check(used>=0 and used<=1000000000000),
 measured_at timestamptz not null default now(), actor_id uuid not null references auth.users(id)
);
create table gewerkora_erp.capacity_history(
 measured_at timestamptz primary key, snapshot jsonb not null
);
alter table gewerkora_erp.capacity_provider_readings enable row level security;
alter table gewerkora_erp.capacity_history enable row level security;
revoke all on gewerkora_erp.capacity_provider_readings,gewerkora_erp.capacity_history from public,anon,authenticated,service_role;

create function gewerkora_erp.capacity_collect() returns jsonb language sql stable security definer set search_path=pg_catalog as $gw$
 with readings as (
 select metric,used,measured_at from gewerkora_erp.capacity_provider_readings
 where case when metric='resend_day' then measured_at>=date_trunc('day',now(),'UTC') else measured_at>=date_trunc('month',now(),'UTC') end
 ), mail as (
 select count(*) filter(where state='accepted' and finished_at>=date_trunc('day',now(),'UTC')) accepted_day,
 count(*) filter(where state='accepted' and finished_at>=date_trunc('month',now(),'UTC')) accepted_month,
 count(*) filter(where state='pending') pending,
 count(*) filter(where state='sending') sending,
 count(*) filter(where state='failed' and queued_at>now()-interval '24 hours') failed_24h,
 count(*) filter(where state='unknown' and queued_at>now()-interval '24 hours') unknown_24h,
 count(*) filter(where state='sending' and attempted_at<now()-interval '15 minutes' or state='pending' and queued_at<now()-interval '15 minutes') stale,
 count(*) filter(where state='accepted') accepted_total
 from gewerkora_erp.receipt_mail_archive
 ), counts as (
 select (select count(*) from gewerkora_erp.pilot_intake_log where created_at>now()-interval '24 hours') intake_24h,
 (select count(*) from gewerkora_erp.pilot_intake_log where created_at>=date_trunc('month',now(),'Europe/Berlin')) intake_month,
 (select count(*) from gewerkora_erp.pilot_intake_log) intake_total,
 (select count(*) from gewerkora_erp.case_numbers where kind='order') orders_total,
 (select count(*) from gewerkora_v2.jobs where kind in ('request','sos','direct') and status='pending') pending_cases
 )
 select jsonb_build_object('measured_at',now(),'internal_only',true,'database_bytes',pg_database_size(current_database()),
 'archive_relation_bytes',pg_total_relation_size('gewerkora_erp.case_file_archive'::regclass),
 'archive_files',(select count(*) from gewerkora_erp.case_file_archive),
 'storage_objects',(select count(*) from storage.objects),
 'storage_known_bytes',(select coalesce(sum(case when metadata->>'size' ~ '^[0-9]{1,15}$' then (metadata->>'size')::bigint else 0 end),0) from storage.objects),
 'storage_unknown_objects',(select count(*) from storage.objects where not coalesce(metadata->>'size' ~ '^[0-9]{1,15}$',false)),
 'mail',to_jsonb(mail),'counts',to_jsonb(counts),
 'receipt_enabled',(select enabled from gewerkora_erp.receipt_mail_settings where singleton),
 'intake_enabled',coalesce((select enabled from gewerkora_erp.pilot_intake_releases order by id desc limit 1),false),
 'provider_readings',(select coalesce(jsonb_object_agg(metric,jsonb_build_object('used',used,'measured_at',measured_at)),'{}'::jsonb) from readings),
 'sources',(select coalesce(jsonb_agg(to_jsonb(x) order by x.source),'[]'::jsonb) from
 (select source,count(*) filter(where created_at>now()-interval '24 hours') runs_24h,max(created_at) last_run,
 (array_agg(outcome order by created_at desc,id desc))[1] last_outcome from gewerkora_v2.international_runs group by source)x),
 'research_runs_24h',(select count(*) from gewerkora_v2.research_runs where created_at>now()-interval '24 hours'),
 'active_cron',(select count(*) from cron.job where active),
 'cron_failures_24h',(select count(*) from cron.job_run_details where status='failed' and start_time>now()-interval '24 hours'))
 from mail cross join counts
$gw$;
create function gewerkora_erp.capacity_capture() returns void language plpgsql security definer set search_path=pg_catalog as $gw$
declare s jsonb;
begin
 s:=gewerkora_erp.capacity_collect();
 insert into gewerkora_erp.capacity_history(measured_at,snapshot) values(date_trunc('hour',now()),s) on conflict(measured_at) do update set snapshot=excluded.snapshot;
 delete from gewerkora_erp.capacity_history where measured_at<now()-interval '31 days';
end $gw$;
create function gewerkora_erp.capacity_owner_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); s jsonb;
begin
 s:=gewerkora_erp.capacity_collect();
 return s||jsonb_build_object('history',(select coalesce(jsonb_agg(to_jsonb(x) order by x.measured_at),'[]'::jsonb) from
 (select distinct on ((measured_at at time zone 'Europe/Berlin')::date) measured_at,
 snapshot->'database_bytes' database_bytes,snapshot#>'{counts,intake_24h}' intake_24h,snapshot#>'{mail,accepted_day}' accepted_day
 from gewerkora_erp.capacity_history order by (measured_at at time zone 'Europe/Berlin')::date desc,measured_at desc limit 14)x),
 'queue',(select coalesce(jsonb_agg(to_jsonb(q) order by q.queued_at desc),'[]'::jsonb) from
 (select job_id,inquiry_number,state,queued_at,attempted_at,finished_at,provider_http,error_code from gewerkora_erp.receipt_mail_archive
 where state in ('pending','sending','failed','unknown') order by queued_at desc limit 50)q),
 'capture_active',exists(select 1 from cron.job where jobname='gw-erp-capacity-hourly' and active));
end $gw$;
create function gewerkora_erp.capacity_owner_record(p_metric text,p_used numeric) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 if p_metric not in ('resend_day','resend_month','render_bandwidth','supabase_egress','supabase_cached_egress','supabase_edge','supabase_mau') or p_used is null or p_used<0 or p_used>1000000000000 or p_used::text='NaN' then raise exception 'Invalid reading';end if;
 if p_metric in ('resend_day','resend_month','supabase_edge','supabase_mau') and p_used<>trunc(p_used) then raise exception 'Count must be integer';end if;
 insert into gewerkora_erp.capacity_provider_readings(metric,used,actor_id) values(p_metric,p_used,auth.uid())
 on conflict(metric) do update set used=excluded.used,measured_at=now(),actor_id=excluded.actor_id;
 return jsonb_build_object('recorded',true,'internal_only',true);
end $gw$;
revoke all on function gewerkora_erp.capacity_collect(),gewerkora_erp.capacity_capture(),gewerkora_erp.capacity_owner_read(),gewerkora_erp.capacity_owner_record(text,numeric) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.capacity_owner_read(),gewerkora_erp.capacity_owner_record(text,numeric) to authenticated;
create function public.gw_erp_capacity_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.capacity_owner_read() $gw$;
create function public.gw_erp_capacity_record(p_metric text,p_used numeric) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.capacity_owner_record(p_metric,p_used) $gw$;
revoke all on function public.gw_erp_capacity_read(),public.gw_erp_capacity_record(text,numeric) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_capacity_read(),public.gw_erp_capacity_record(text,numeric) to authenticated;
select cron.schedule('gw-erp-capacity-hourly','17 * * * *','select gewerkora_erp.capacity_capture()');
select gewerkora_erp.capacity_capture();
