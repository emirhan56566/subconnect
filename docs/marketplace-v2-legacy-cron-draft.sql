-- OPTIONAL STAGING CRON: do not run against production.
-- Requires the staging schema, server extension, legacy bridge, pg_cron,
-- and an isolated copy of the old sc_requests table containing synthetic data only.
-- gw_v2_sync_legacy itself enforces staging_enabled and is_test=true.
select cron.schedule('gw-v2-legacy-staging','*/5 * * * *',
 $job$select public.gw_v2_sync_legacy()
 where exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled);$job$);
-- Stop: select cron.unschedule('gw-v2-legacy-staging');
-- Observe cron.job_run_details, legacy_links and the review queue.
-- Production requires separate mapping, privacy/retention review, backup,
-- status reconciliation and authorization; this script never copies real customer records.
