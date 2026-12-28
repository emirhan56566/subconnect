create table gewerkora_v2.rge_certificates(
 source_id text primary key check(length(source_id) between 1 and 200),siret text not null check(siret~'^[0-9]{14}$'),firm_name text not null,postal_code text,city text,domain text not null,qualification text not null,issuer text not null,valid_from date not null,valid_until date not null,last_seen timestamptz not null default now(),check(valid_until>=valid_from)
);
create index rge_siret_idx on gewerkora_v2.rge_certificates(siret);
create table gewerkora_v2.rge_import_runs(id bigint generated always as identity primary key,keyword text not null,imported int not null, outcome text not null,created_at timestamptz default now());
create table gewerkora_v2.candidate_checks(
 candidate_id uuid primary key references gewerkora_v2.case_candidates(id) on delete cascade,
 qualification text not null default 'unknown' check(qualification in ('unknown','document_requested','reviewed','insufficient')),
 evidence text not null default '' check(length(evidence)<=1000),
 capacity text not null default 'unknown' check(capacity in ('unknown','requested','available','unavailable')),
 capacity_note text not null default '' check(length(capacity_note)<=1000),
 checked_at timestamptz not null default now(),checked_by uuid not null references auth.users(id)
);
create table gewerkora_v2.capacity_checks(
 id uuid primary key default gen_random_uuid(),job_id uuid not null references gewerkora_v2.jobs(id) on delete cascade,company_id uuid not null references gewerkora_v2.companies(id),
 brief text not null check(length(btrim(brief)) between 1 and 1000),
 status text not null default 'requested' check(status in ('requested','available','unavailable','clarify','closed')),
 response text not null default '' check(length(response)<=1000),
 created_at timestamptz not null default now(),responded_at timestamptz,unique(job_id,company_id)
);
alter table gewerkora_v2.rge_certificates enable row level security;
alter table gewerkora_v2.rge_import_runs enable row level security;
alter table gewerkora_v2.candidate_checks enable row level security;
alter table gewerkora_v2.capacity_checks enable row level security;
revoke all on gewerkora_v2.rge_certificates,gewerkora_v2.rge_import_runs,gewerkora_v2.candidate_checks,gewerkora_v2.capacity_checks from public,anon,authenticated;
grant select on gewerkora_v2.rge_certificates,gewerkora_v2.rge_import_runs to service_role;
grant select,insert,update on gewerkora_v2.candidate_checks,gewerkora_v2.capacity_checks to service_role;
create function gewerkora_v2.run_rge() returns jsonb language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2,extensions as $$
declare r extensions.http_response;x jsonb;k text;n int:=0;outcome text:='ok';i int;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then return '{"outcome":"disabled"}';end if;
 if not pg_try_advisory_xact_lock(hashtext('gw39_rge')) then return '{"outcome":"busy"}';end if;
 if exists(select 1 from rge_import_runs where created_at>now()-interval '30 minutes') then return '{"outcome":"cooldown"}';end if;
 select (count(*)%4)::int into i from rge_import_runs;
 k:=(array['photovolta','pompe','isolation','ventilation'])[i+1];
 begin
 r:=extensions.http_get('https://data.ademe.fr/data-fair/api/v1/datasets/liste-des-entreprises-rge-2/lines?size=100&q='||k||'&select=siret,nom_entreprise,commune,code_postal,domaine,nom_qualification,organisme,lien_date_debut,lien_date_fin,_id');
 if r.status<>200 or octet_length(r.content)>2000000 or jsonb_typeof(r.content::jsonb->'results') is distinct from 'array' then raise exception 'Invalid ADEME response';end if;
 for x in select value from jsonb_array_elements(r.content::jsonb->'results') limit 100 loop
  if x->>'siret'~'^[0-9]{14}$' and length(x->>'_id') between 1 and 200 and length(x->>'nom_entreprise') between 1 and 250 and x->>'nom_entreprise'~*'\m(SARL|SAS|SASU|EURL|SA|SNC)\M' and x->>'lien_date_debut'~'^[0-9]{4}-[0-9]{2}-[0-9]{2}$' and x->>'lien_date_fin'~'^[0-9]{4}-[0-9]{2}-[0-9]{2}$' and length(x->>'domaine')>0 and length(x->>'nom_qualification')>0 and length(x->>'organisme')>0 then
   if (x->>'lien_date_debut')::date<=current_date and (x->>'lien_date_fin')::date>=current_date then
    insert into rge_certificates(source_id,siret,firm_name,postal_code,city,domain,qualification,issuer,valid_from,valid_until) values(x->>'_id',x->>'siret',left(x->>'nom_entreprise',250),left(x->>'code_postal',10),left(x->>'commune',180),left(x->>'domaine',250),left(x->>'nom_qualification',300),left(x->>'organisme',120),(x->>'lien_date_debut')::date,(x->>'lien_date_fin')::date) on conflict(source_id) do update set siret=excluded.siret,firm_name=excluded.firm_name,postal_code=excluded.postal_code,city=excluded.city,domain=excluded.domain,qualification=excluded.qualification,issuer=excluded.issuer,valid_from=excluded.valid_from,valid_until=excluded.valid_until,last_seen=now();
    n:=n+1;
   end if;
  end if;
 end loop;
 exception when others then n:=0;outcome:=left(SQLERRM,180);end;
 insert into rge_import_runs(keyword,imported,outcome) values(k,n,outcome);
 return jsonb_build_object('keyword',k,'imported',n,'outcome',outcome);
end $$;
revoke all on function gewerkora_v2.run_rge() from public,anon,authenticated,service_role;
create function public.gw_v39_checks(p_actor uuid,p_action text,p_data jsonb default '{}') returns jsonb language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare j uuid;c uuid;cid uuid;rid uuid;q text;p int;v text;
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Test access required';end if;
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Invalid data';end if;
 if p_action in ('my_capacity','respond') then
 select id into cid from companies where user_id=p_actor and review_status='approved';
 if cid is null then raise exception 'Approved company required';end if;
 if p_action='my_capacity' then return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select id,brief,status,response,created_at,responded_at from capacity_checks where company_id=cid order by created_at desc limit 100)x);end if;
 rid:=(p_data->>'id')::uuid;v:=p_data->>'status';
 if v not in ('available','unavailable','clarify') or coalesce(length(btrim(p_data->>'response')),0) not between 1 and 1000 then raise exception 'Invalid response';end if;
 update capacity_checks set status=v,response=btrim(p_data->>'response'),responded_at=now() where id=rid and company_id=cid and status<>'closed';
 if not found then raise exception 'Request unavailable';end if;
 insert into audit_log(actor,action,entity_id) values(p_actor,'capacity.respond',rid);return '{"ok":true}';
 end if;
 perform require_owner(p_actor);
 if p_action='rge' then
 q:=lower(left(coalesce(p_data->>'query',''),100));p:=greatest(1,least(10000,coalesce((p_data->>'page')::int,1)));
 return (with m as(select * from rge_certificates where valid_from<=current_date and valid_until>=current_date and last_seen>now()-interval '30 days' and (q='' or position(q in lower(firm_name||' '||coalesce(city,'')||' '||coalesce(postal_code,'')||' '||domain||' '||qualification))>0)),rows as(select * from m order by firm_name,source_id limit 40 offset (p-1)*40) select jsonb_build_object('total',(select count(*) from m),'firms',(select count(distinct siret) from m),'page',p,'items',coalesce((select jsonb_agg(to_jsonb(x)) from rows x),'[]'),'runs',(select coalesce(jsonb_agg(to_jsonb(x)),'[]') from(select keyword,imported,outcome,created_at from rge_import_runs order by created_at desc limit 10)x)));
 end if;
 j:=nullif(p_data->>'job_id','')::uuid;
 if j is null or not exists(select 1 from jobs where id=j and kind in ('request','sos','direct')) then raise exception 'Case required';end if;
 if p_action='case' then return jsonb_build_object('checks',(select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select c.id candidate_id,c.name,k.qualification,k.evidence,k.capacity,k.capacity_note,k.checked_at from case_candidates c left join candidate_checks k on k.candidate_id=c.id where c.job_id=j order by c.created_at desc limit 100)x),'capacity',(select coalesce(jsonb_agg(to_jsonb(x)),'[]') from(select a.id,a.brief,a.status,a.response,a.responded_at,c.name from capacity_checks a join companies c on c.id=a.company_id where a.job_id=j order by a.created_at desc limit 100)x),'companies',(select coalesce(jsonb_agg(to_jsonb(x)),'[]') from(select c.id,c.name,c.region from companies c join jobs z on z.id=j and z.sector=c.sector where c.review_status='approved' and c.id is distinct from z.company_id and public.gw_v2_cloud_allowed(c.user_id) order by c.name limit 100)x));end if;
 if p_action='save_check' then
 c:=(p_data->>'candidate_id')::uuid;
 if not exists(select 1 from case_candidates where id=c and job_id=j) then raise exception 'Candidate not in case';end if;
 if p_data->>'qualification'='reviewed' and coalesce(length(btrim(p_data->>'evidence')),0)<5 then raise exception 'Evidence required';end if;
 if p_data->>'capacity' in ('available','unavailable') and coalesce(length(btrim(p_data->>'capacity_note')),0)<5 then raise exception 'Capacity evidence required';end if;
 insert into candidate_checks(candidate_id,qualification,evidence,capacity,capacity_note,checked_by) values(c,p_data->>'qualification',coalesce(p_data->>'evidence',''),p_data->>'capacity',coalesce(p_data->>'capacity_note',''),p_actor) on conflict(candidate_id) do update set qualification=excluded.qualification,evidence=excluded.evidence,capacity=excluded.capacity,capacity_note=excluded.capacity_note,checked_at=now(),checked_by=p_actor;
 elsif p_action='request_capacity' then
 cid:=(p_data->>'company_id')::uuid;
 if not exists(select 1 from companies c join jobs z on z.id=j and z.sector=c.sector where c.id=cid and c.review_status='approved' and c.id is distinct from z.company_id and public.gw_v2_cloud_allowed(c.user_id)) then raise exception 'Approved matching tester required';end if;
 insert into capacity_checks(job_id,company_id,brief) values(j,cid,btrim(p_data->>'brief')) on conflict(job_id,company_id) do nothing;
 elsif p_action='close_capacity' then
 rid:=(p_data->>'id')::uuid;update capacity_checks set status='closed' where id=rid and job_id=j;if not found then raise exception 'Not found';end if;
 else raise exception 'Unknown action';end if;
 insert into audit_log(actor,action,entity_id) values(p_actor,'checks.'||p_action,j);return '{"ok":true}';
end $$;
revoke all on function public.gw_v39_checks(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.gw_v39_checks(uuid,text,jsonb) to service_role;
