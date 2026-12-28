-- OPTIONAL STAGING CRON: not enabled, not run automatically, not a migration.
-- Requires pg_cron, pg_net, Vault and reviewed access to net.http_request_queue.
-- Before executing manually: place staging URL, publishable key and a dedicated
-- random worker secret in Vault with the names below. Set the same worker secret
-- in GW_V2_IMPORT_SECRET on the staging Edge Function. No real secrets in Git.
-- Enable the cron only after the staging TED source and function have been tested.
-- pg_net temporarily stores headers in the request queue: protect DB roles,
-- revoke unnecessary access and rotate the narrowly scoped worker secret.
-- Reference: https://supabase.com/docs/guides/functions/schedule-functions

select cron.schedule('gw-v2-ted-staging','*/30 * * * *',$job$
 select net.http_post(
   url:=rtrim((select decrypted_secret from vault.decrypted_secrets where name='gw_v2_staging_url'),'/')||'/functions/v1/gw-v2/import-ted',
   headers:=jsonb_build_object(
     'Content-Type','application/json',
     'apikey',(select decrypted_secret from vault.decrypted_secrets where name='gw_v2_staging_publishable_key'),
     'x-gw-import-secret',(select decrypted_secret from vault.decrypted_secrets where name='gw_v2_import_secret')
   ),
   body:='{}'::jsonb,
   timeout_milliseconds:=110000
 )
 where exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled)
 and exists(select 1 from gewerkora_v2.sources where name='TED' and enabled and allow_display and not allow_commission);
$job$);

-- Stop: select cron.unschedule('gw-v2-ted-staging');
-- Observe cron.job_run_details, net responses and gewerkora_v2.import_runs.
-- Success of cron's HTTP enqueue is NOT evidence that the actual import worked.
