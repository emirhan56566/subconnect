create or replace function gewerkora_v2.run_cloud_ted() returns void
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare response extensions.http_response; payload jsonb; s text; p integer;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) or not exists(select 1 from sources where name='TED' and enabled and allow_display and not allow_commission) then return;end if;
 select next_page into p from ted_cursor where singleton for update;
 select decrypted_secret into s from vault.decrypted_secrets where name='gw_v2_cloud_worker_secret';
 if s is null then raise exception 'Missing staging worker configuration';end if;
 perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS','25000');
 select * into response from extensions.http(('POST','https://oyyvkppkqtermfzqbbeb.supabase.co/functions/v1/gw-v2/import-ted?page='||p::text,array[extensions.http_header('x-gw-import-secret',s)],'application/json','{}')::extensions.http_request);
 if response.status=200 then
   payload:=response.content::jsonb;
   update ted_cursor set next_page=greatest(1,least(150,coalesce((payload->>'next_page')::int,1))) where singleton;
   insert into cloud_import_attempts(status,imported,skipped,outcome) values(response.status,(payload->>'imported')::int,(payload->>'skipped')::int,'ok');
 else insert into cloud_import_attempts(status,outcome) values(response.status,'http_error');end if;
exception when others then
 insert into cloud_import_attempts(outcome) values('worker_error:'||sqlstate);
end $$;
revoke all on function gewerkora_v2.run_cloud_ted() from public,anon,authenticated,service_role;
