create or replace function gewerkora_v2.generate_tender_alerts() returns integer
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare n int;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then return 0;end if;
 insert into tender_alerts(user_id,job_id)
 select distinct a.user_id,j.id from saved_searches a join jobs j on j.kind='information' and j.status='open' and j.deadline>now() and j.published_at>=a.created_at join sources s on s.id=j.source_id
 where a.enabled and basic_active(a.user_id) and s.enabled and s.allow_display and not s.allow_commission and catalog_matches(j,a.filters) and not exists(select 1 from tender_alerts old where old.user_id=a.user_id and old.job_id=j.id)
 order by a.user_id,j.id limit 1000 on conflict(user_id,job_id) do nothing;
 get diagnostics n=row_count;return n;
end $$;
revoke all on function gewerkora_v2.generate_tender_alerts() from public,anon,authenticated,service_role;
