create table gewerkora_erp.marketing_versions(
 rev bigint primary key, snapshot jsonb not null, saved_at timestamptz default now(), actor uuid default auth.uid()
);
create table gewerkora_erp.marketing_sources(
 job uuid primary key references gewerkora_v2.jobs(id) on delete cascade, ad uuid not null, captured_at timestamptz default now()
);
alter table gewerkora_erp.marketing_versions enable row level security;
alter table gewerkora_erp.marketing_sources enable row level security;
revoke all on gewerkora_erp.marketing_versions,gewerkora_erp.marketing_sources from public,anon,authenticated;
insert into gewerkora_erp.marketing_versions(rev,snapshot) values(0,'{}');
create function public.gw_marketing_board(p_rev bigint default null,p_state jsonb default null)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare sid uuid:=gewerkora_admin_security.owner_session(); v gewerkora_erp.marketing_versions;
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then raise exception 'Locked'; end if;
 if p_state is not null then
  perform gewerkora_admin_security.require_fresh();
  perform gewerkora_admin_security.require_lease();
  perform pg_advisory_xact_lock(64182024);
  if p_rev is distinct from (select max(rev) from gewerkora_erp.marketing_versions) then raise exception 'Revision conflict'; end if;
  if length(p_state::text)>1500000 or jsonb_typeof(p_state->'ads') is distinct from 'array' or jsonb_typeof(p_state->'channels') is distinct from 'array' or jsonb_typeof(p_state->'leads') is distinct from 'array' then raise exception 'Invalid board'; end if;
  insert into gewerkora_erp.marketing_versions(rev,snapshot) values(p_rev+1,p_state);
 end if;
 select * into v from gewerkora_erp.marketing_versions order by rev desc limit 1;
 return jsonb_build_object('rev',v.rev,'state',v.snapshot,'cases',coalesce((
 select jsonb_agg(to_jsonb(x) order by x.created desc) from (
 select j.id,j.region,j.sector,j.created_at created,max(n.code) filter(where n.kind='inquiry') inquiry,max(n.code) filter(where n.kind='order') ord,s.ad
 from gewerkora_erp.case_numbers n join gewerkora_v2.jobs j on j.id=n.job_id
 left join gewerkora_erp.marketing_sources s on s.job=j.id
 where j.kind in ('request','direct','sos') group by j.id,s.ad) x),'[]'));
end $$;
revoke all on function public.gw_marketing_board(bigint,jsonb) from public,anon;
grant execute on function public.gw_marketing_board(bigint,jsonb) to authenticated;
create function public.gw_marketing_source(p_job uuid,p_ad uuid,p_code text)
returns void language sql security definer set search_path=pg_catalog as $$
 insert into gewerkora_erp.marketing_sources(job,ad)
 select job_id,p_ad from gewerkora_erp.pilot_intake_log
 where job_id=p_job and created_at>now()-interval '10 minutes' and length(p_code)=64 and code_hash=sha256(convert_to(p_code,'UTF8'))
 and exists(select from jsonb_array_elements((select snapshot->'ads' from gewerkora_erp.marketing_versions order by rev desc limit 1)) a where a->>'id'=p_ad::text and a->>'status'='Online')
 on conflict do nothing
$$;
revoke all on function public.gw_marketing_source(uuid,uuid,text) from public;
grant execute on function public.gw_marketing_source(uuid,uuid,text) to anon,authenticated;
