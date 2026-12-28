create table gewerkora_v2.saved_searches(
 id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,
 name text not null check(length(btrim(name)) between 1 and 80),filters jsonb not null,enabled boolean not null default true,
 created_at timestamptz not null default now()
);
create table gewerkora_v2.tender_alerts(
 id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,
 job_id uuid not null references gewerkora_v2.jobs(id) on delete cascade,created_at timestamptz not null default now(),read_at timestamptz,
 unique(user_id,job_id)
);
alter table gewerkora_v2.saved_searches enable row level security;
alter table gewerkora_v2.tender_alerts enable row level security;
revoke all on gewerkora_v2.saved_searches,gewerkora_v2.tender_alerts from public,anon,authenticated;
grant select,insert,delete on gewerkora_v2.saved_searches to service_role;
grant select on gewerkora_v2.tender_alerts to service_role;
grant update(read_at) on gewerkora_v2.tender_alerts to service_role;
grant insert,update(valid_until,origin) on gewerkora_v2.basic_entitlements to service_role;
create index gw_alert_user on gewerkora_v2.tender_alerts(user_id,created_at desc);
create function gewerkora_v2.generate_tender_alerts() returns integer
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare n int;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then return 0;end if;
 insert into tender_alerts(user_id,job_id)
 select distinct a.user_id,j.id from saved_searches a join jobs j on j.kind='information' and j.status='open' and j.deadline>now() and j.published_at>=a.created_at join sources s on s.id=j.source_id
 where a.enabled and basic_active(a.user_id) and s.enabled and s.allow_display and not s.allow_commission and catalog_matches(j,a.filters)
 limit 1000 on conflict(user_id,job_id) do nothing;
 get diagnostics n=row_count;return n;
end $$;
revoke all on function gewerkora_v2.generate_tender_alerts() from public,anon,authenticated,service_role;
create function public.gw_v32_account(p_actor uuid,p_action text,p_data jsonb) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare result jsonb; target uuid; days int; f jsonb; own boolean; eid uuid;
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 select exists(select 1 from owner_identity where user_id=p_actor) into own;
 if p_action='account' then return jsonb_build_object('basic',basic_active(p_actor),'owner',own,'valid_until',(select valid_until from basic_entitlements where user_id=p_actor),'origin',(select origin from basic_entitlements where user_id=p_actor));end if;
 if p_action='subscribers' then
 perform require_owner(p_actor);
 select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from (select t.user_id,u.email,e.valid_until,e.origin,case when e.valid_until>now() then 'basic' when e.user_id is not null then 'expired' else 'free' end as plan from cloud_testers t join auth.users u on u.id=t.user_id left join basic_entitlements e on e.user_id=t.user_id order by t.created_at desc limit 200)x;return result;
 end if;
 if p_action in ('grant_test_basic','revoke_test_basic') then
 perform require_owner(p_actor); target:=(p_data->>'user_id')::uuid;
 if not exists(select 1 from cloud_testers where user_id=target) then raise exception 'Unknown tester';end if;
 if exists(select 1 from basic_entitlements where user_id=target and origin='verified_billing') then raise exception 'Billing entitlement protected';end if;
 if p_action='grant_test_basic' then
 days:=(p_data->>'days')::int;if days is null or days not between 1 and 90 then raise exception 'Invalid test period';end if;
 insert into basic_entitlements(user_id,valid_until,origin) values(target,now()+make_interval(days=>days),'staging_test') on conflict(user_id) do update set valid_until=excluded.valid_until,origin='staging_test' where basic_entitlements.origin='staging_test';
 else update basic_entitlements set valid_until=now() where user_id=target and origin='staging_test';end if;
 insert into audit_log(actor,action,entity_id) values(p_actor,'basic.'||p_action,target);return '{"ok":true}';
 end if;
 if p_action='delete_search' then delete from saved_searches where id=(p_data->>'id')::uuid and user_id=p_actor;return '{"ok":true}';end if;
 if not basic_active(p_actor) then raise exception 'Basic required';end if;
 if p_action='searches' then select coalesce(jsonb_agg(to_jsonb(x)-'user_id'),'[]') into result from (select * from saved_searches where user_id=p_actor order by created_at desc limit 20)x;return result;end if;
 if p_action='save_search' then
 f:=p_data->'filters';if not coalesce(valid_filters(f),false) then raise exception 'Invalid filters';end if;
 if not exists(select 1 from jsonb_each_text(f) x where x.key in ('sector','query','cpv','country','city','radius') and coalesce(x.value,'')<>'') then raise exception 'At least one filter';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw_search:'||p_actor,0));
 if (select count(*) from saved_searches where user_id=p_actor)>=20 then raise exception 'Search limit';end if;
 insert into saved_searches(user_id,name,filters) values(p_actor,left(p_data->>'name',80),f) returning id into eid;return jsonb_build_object('id',eid);
 end if;
 if p_action='tender_alerts' then
 select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from (select a.id,a.created_at,a.read_at,j.title,j.region,j.deadline,j.source_url,s.name as source from tender_alerts a join jobs j on j.id=a.job_id join sources s on s.id=j.source_id where a.user_id=p_actor and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission order by a.created_at desc limit 100)x;return result;
 end if;
 if p_action='read_tender_alert' then update tender_alerts set read_at=now() where id=(p_data->>'id')::uuid and user_id=p_actor;return '{"ok":true}';end if;
 raise exception 'Unknown action';
end $$;
revoke all on function public.gw_v32_account(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.gw_v32_account(uuid,text,jsonb) to service_role;
