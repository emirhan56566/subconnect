create function public.gw_v34_owner_premium(p_actor uuid) returns jsonb language plpgsql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
 perform require_owner(p_actor);
 return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select j.id,j.kind,j.title,j.sector,j.region,j.public_description,j.budget_cents,j.fee_bps,j.status,j.deadline,l.legacy_id,(l.legacy_id is not null and l.reviewed_at is null) as legacy_review_required from jobs j left join legacy_links l on l.job_id=j.id where j.kind in ('direct','request','sos') order by (j.status in ('pending','selection')) desc,j.created_at desc limit 200)x);
end $$;
revoke all on function public.gw_v34_owner_premium(uuid) from public,anon,authenticated;
grant execute on function public.gw_v34_owner_premium(uuid) to service_role;
grant select on gewerkora_v2.cloud_import_attempts,gewerkora_v2.bkms_attempts to service_role;
create function public.gw_v34_source_runs(p_actor uuid) returns jsonb language plpgsql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
 perform require_owner(p_actor);
 return (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]') from (
 select * from (select 'TED'::text as source,created_at,outcome,imported from cloud_import_attempts union all select 'BKMS',created_at,outcome,imported from bkms_attempts union all select source,created_at,outcome,imported from international_runs) r order by created_at desc limit 40)x);
end $$;
revoke all on function public.gw_v34_source_runs(uuid) from public,anon,authenticated;
grant execute on function public.gw_v34_source_runs(uuid) to service_role;
