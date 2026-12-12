create table gewerkora_v2.bkms_attempts(
 id bigint generated always as identity primary key,
 export_day date not null, created_at timestamptz not null default now(),status integer,imported integer,skipped integer,files integer,malformed integer,outcome text not null
);
alter table gewerkora_v2.bkms_attempts enable row level security;
revoke all on gewerkora_v2.bkms_attempts from public,anon,authenticated;
create function gewerkora_v2.run_cloud_bkms(p_day date) returns void
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare response extensions.http_response; payload jsonb; s text;
begin
 if p_day<current_date-90 or p_day>current_date or not exists(select 1 from settings where singleton and staging_enabled) or not exists(select 1 from sources where name='BKMS' and enabled and allow_display and not allow_commission) then return;end if;
 perform pg_advisory_xact_lock(hashtextextended('gw_bkms_import',0));
 select decrypted_secret into s from vault.decrypted_secrets where name='gw_v2_cloud_worker_secret';
 if s is null then raise exception 'Missing staging worker configuration';end if;
 perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS','55000');
 select * into response from extensions.http(('POST','https://oyyvkppkqtermfzqbbeb.supabase.co/functions/v1/gw-v2/import-bkms?day='||p_day::text,array[extensions.http_header('x-gw-import-secret',s)],'application/json','{}')::extensions.http_request);
 if response.status=200 then
 payload:=response.content::jsonb;
 insert into bkms_attempts(export_day,status,imported,skipped,files,malformed,outcome) values(p_day,response.status,(payload->>'imported')::int,(payload->>'skipped')::int,(payload->>'files')::int,(payload->>'malformed')::int,'ok');
 else insert into bkms_attempts(export_day,status,outcome) values(p_day,response.status,'http_error');end if;
exception when others then
 insert into bkms_attempts(export_day,outcome) values(p_day,'worker_error:'||sqlstate);
end $$;
revoke all on function gewerkora_v2.run_cloud_bkms(date) from public,anon,authenticated,service_role;
