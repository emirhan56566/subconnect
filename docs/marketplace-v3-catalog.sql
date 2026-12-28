-- Staging only. Paid entitlements must later be issued by verified billing events.
create table gewerkora_v2.basic_entitlements(
 user_id uuid primary key references auth.users(id) on delete cascade,
 valid_until timestamptz not null,
 origin text not null check(origin in ('staging_test','verified_billing')),
 billing_ref text unique,
 check(origin<>'verified_billing' or billing_ref is not null)
);
alter table gewerkora_v2.basic_entitlements enable row level security;
revoke all on gewerkora_v2.basic_entitlements from public,anon,authenticated;
grant select on gewerkora_v2.basic_entitlements to service_role;
create table gewerkora_v2.catalog_settings(
 singleton boolean primary key default true check(singleton),
 basic_price_cents integer not null default 1990 check(basic_price_cents>0),
 free_count integer not null default 10 check(free_count between 1 and 100)
);
insert into gewerkora_v2.catalog_settings default values;
alter table gewerkora_v2.catalog_settings enable row level security;
revoke all on gewerkora_v2.catalog_settings from public,anon,authenticated;
grant select on gewerkora_v2.catalog_settings to service_role;
-- Old list/detail pathways must not reveal gated information notices.
create or replace function gewerkora_v2.public_jobs() returns table(id uuid,kind text,title text,sector text,region text,description text,budget_cents bigint,currency text,fee_bps integer,source_url text,deadline timestamptz)
language sql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
 select j.id,j.kind,j.title,j.sector,j.region,j.public_description,j.budget_cents,j.currency,j.fee_bps,null::text,j.deadline
 from jobs j where j.status='open' and j.kind in ('direct','request','sos') and (j.deadline is null or j.deadline>now())
 order by j.published_at desc nulls last,j.id
$$;
create function public.gw_v3_catalog(p_actor uuid default null,p_page integer default 1,p_query text default '',p_sector text default '') returns jsonb
language plpgsql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare paid boolean; total integer; free_n integer; price integer; rows jsonb; page_no integer;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 select free_count,basic_price_cents into free_n,price from catalog_settings where singleton;
 paid:=p_actor is not null and (exists(select 1 from owner_identity where user_id=p_actor)
 or exists(select 1 from basic_entitlements e where e.user_id=p_actor and e.valid_until>now()));
 page_no:=case when paid then greatest(1,least(coalesce(p_page,1),10000)) else 1 end;
 select count(*) into total from jobs j join sources s on s.id=j.source_id where j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission;
 with ranked as (
 select j.id,j.title,j.sector,j.region,j.public_description as description,j.deadline,j.source_url,s.name as source,
 row_number() over(order by j.published_at desc nulls last,j.id) as rn
 from jobs j join sources s on s.id=j.source_id where j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission
 ), allowed as (
 select id,title,sector,region,description,deadline,source_url,source,rn from ranked
 where (paid or rn<=free_n)
 and (coalesce(p_sector,'')='' or sector=p_sector)
 and (coalesce(p_query,'')='' or position(lower(left(p_query,100)) in lower(title||' '||region||' '||description))>0)
 order by rn limit case when paid then 50 else free_n end offset case when paid then (page_no-1)*50 else 0 end
 )
 select coalesce(jsonb_agg(to_jsonb(a)-'rn' order by a.rn),'[]') into rows from allowed a;
 return jsonb_build_object('items',rows,'total',total,'locked',case when paid then 0 else greatest(total-free_n,0) end,'basic',paid,'free_count',free_n,'price_cents',price,'page',page_no,'page_size',case when paid then 50 else free_n end);
end $$;
revoke all on function public.gw_v3_catalog(uuid,integer,text,text) from public,anon,authenticated;
grant execute on function public.gw_v3_catalog(uuid,integer,text,text) to service_role;
-- Owner may change the proposed staging price. No payment or self-activation.
create function public.gw_v3_set_price(p_actor uuid,p_price integer) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
 perform require_owner(p_actor);
 update catalog_settings set basic_price_cents=p_price where singleton;
 return jsonb_build_object('price_cents',p_price);
end $$;
grant update(basic_price_cents) on gewerkora_v2.catalog_settings to service_role;
revoke all on function public.gw_v3_set_price(uuid,integer) from public,anon,authenticated;
grant execute on function public.gw_v3_set_price(uuid,integer) to service_role;
-- Approved public source: auto-publish only valid TED information, no premium jobs.
create function gewerkora_v2.auto_publish_ted() returns integer
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare n integer;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then return 0;end if;
 update jobs j set status='open',published_at=now() from sources s where j.source_id=s.id and s.name='TED' and s.enabled and s.allow_display and not s.allow_commission and j.kind='information' and j.status='pending' and j.fee_bps=0 and j.deadline>now();
 get diagnostics n=row_count;return n;
end $$;
revoke all on function gewerkora_v2.auto_publish_ted() from public,anon,authenticated,service_role;
