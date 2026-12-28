create or replace function gewerkora_v2.reconcile_open_catalog() returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare e integer; d integer;
begin
 update jobs set status='expired' where kind='information' and status='open' and deadline<=now();
 get diagnostics e=row_count;
 -- A known newer version still supersedes an older one after it expires.
 with ranked as (
 select j.id,row_number() over(partition by notice_uuid order by notice_version desc nulls last,(j.status='open') desc,(s.name='TED') desc,j.published_at desc nulls last,j.id) rn
 from jobs j join sources s on s.id=j.source_id where j.kind='information' and j.status in ('open','pending','expired') and j.notice_uuid is not null and s.enabled and s.allow_display)
 update jobs j set status='expired' from ranked r where j.id=r.id and r.rn>1 and j.status='open';
 get diagnostics d=row_count;
 return jsonb_build_object('expired',e,'duplicate_versions_hidden',d);
end $$;
revoke all on function gewerkora_v2.reconcile_open_catalog() from public,anon,authenticated,service_role;
