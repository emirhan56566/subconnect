-- Additive, isolated test workflows. No customer fields in the public view.
create table gewerkora_erp.avail161(
 partner uuid primary key references gewerkora_erp.directory55(partner) on delete cascade,
 account uuid not null, until_day date not null, capacity int not null check(capacity between 0 and 999),
 alerts boolean not null, listed boolean not null, alias text not null check(length(alias) between 2 and 60));
create table gewerkora_erp.flow161(
 job uuid primary key references gewerkora_v2.jobs(id), rev integer not null default 0,
 answers jsonb not null default '{}', queue uuid[] not null default '{}', started timestamptz,
 taken uuid, accepted timestamptz, rating int check(rating between 1 and 5));
create table gewerkora_erp.log161(
 job uuid references gewerkora_erp.flow161(job), rev integer, actor uuid not null,
 event text not null, payload jsonb not null, recorded timestamptz not null default now(), primary key(job,rev));
alter table gewerkora_erp.avail161 enable row level security;
alter table gewerkora_erp.flow161 enable row level security;
alter table gewerkora_erp.log161 enable row level security;
revoke all on gewerkora_erp.avail161,gewerkora_erp.flow161,gewerkora_erp.log161 from public,anon,authenticated,service_role;

create function gewerkora_erp.pool161() returns table(pid uuid,uid uuid,display text,trade text,region text,free int,listed boolean,stars numeric,reviews int)
language sql stable security invoker set search_path=pg_catalog as $$
 select d.partner,d.account,a.alias,d.trade::text,d.region::text,
 case when a.alerts and a.until_day>=(now() at time zone 'Europe/Berlin')::date then greatest(0,least(a.capacity,d.slots)::int-(select count(*)::int from gewerkora_erp.flow161 f where f.taken=d.partner and f.rating is null)) else 0 end,
 a.listed,(select round(avg(f.rating),1) from gewerkora_erp.flow161 f where f.taken=d.partner),
 (select count(f.rating)::int from gewerkora_erp.flow161 f where f.taken=d.partner)
 from gewerkora_erp.directory55 d join gewerkora_erp.avail161 a on d.partner=a.partner and d.account=a.account
 where d.verified and not d.blocked and d.valid>=(now() at time zone 'Europe/Berlin')::date and not gewerkora_erp.hold55(d.partner)
 and exists(select from gewerkora_v2.cloud_testers b join auth.users u on u.id=b.user_id where b.user_id=d.account and u.email_confirmed_at is not null)
 and public.gw_v2_cloud_allowed(d.account) and not exists(select from gewerkora_v2.staff_members where user_id=d.account)
$$;
revoke all on function gewerkora_erp.pool161() from public,anon,authenticated,service_role;

create function gewerkora_erp.route161(op text,p jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $$
declare a uuid:=auth.uid(); j uuid; k uuid; f gewerkora_erp.flow161; d gewerkora_erp.directory55;
 q uuid[]; x jsonb; target gewerkora_v2.jobs; idx integer; stamp timestamptz; z text;
begin
 if not exists(select from gewerkora_v2.settings where singleton and staging_enabled) or op is null or p is null or jsonb_typeof(p)<>'object' or length(p::text)>9000 then raise exception 'test161';end if;
 if op='profiles' then
 return coalesce((select jsonb_agg(to_jsonb(t)) from (select display,trade,region,free,stars,reviews from gewerkora_erp.pool161() where listed order by display limit 100)t),'[]');
 end if;
 if a is null then raise insufficient_privilege;end if;
 if op in ('feed','capacity','take') then
 if (gewerkora_erp.tender55(a,'portal','{}')->>'enabled') is distinct from 'true' then raise insufficient_privilege;end if;
 select * into strict d from gewerkora_erp.directory55 where account=a;
 k:=d.partner;
 if op='capacity' then
 if (p->>'until_day')::date not between current_date and current_date+90 or (p->>'capacity')::int>d.slots then raise exception 'capacity161';end if;
 insert into gewerkora_erp.avail161 values(k,a,(p->>'until_day')::date,(p->>'capacity')::int,(p->>'alerts')::boolean,(p->>'listed')::boolean,trim(p->>'alias'))
 on conflict(partner) do update set account=a,until_day=excluded.until_day,capacity=excluded.capacity,alerts=excluded.alerts,listed=excluded.listed,alias=excluded.alias;
 return 'true';
 elsif op='feed' then
 return jsonb_build_object('slots',d.slots,'settings',(select to_jsonb(v)-'account'-'partner' from gewerkora_erp.avail161 v where v.partner=k and account=a),
 'calls',coalesce((select jsonb_agg(jsonb_build_object('job',b.id,'trade',b.sector,'region',b.region,'accepted',w.taken=k,'expires',w.started+array_position(w.queue,k)*interval '5 min'))
 from gewerkora_erp.flow161 w join gewerkora_v2.jobs b on b.id=w.job
 where b.status not in ('cancelled','closed','rejected','deleted') and w.rating is null and
 (w.taken=k or (w.taken is null and now()>=w.started and w.queue[1+floor(extract(epoch from now()-w.started)/300)::integer]=k and exists(select from gewerkora_erp.pool161() where pid=k and free>0)))),'[]'));
 end if;
 else
 if not exists(select from gewerkora_v2.owner_identity where user_id=a) then raise insufficient_privilege;end if;
 perform gewerkora_admin_security.require_lease();
 if op='pool' then return coalesce((select jsonb_agg(to_jsonb(b)-'uid') from gewerkora_erp.pool161() b),'[]');end if;
 end if;
 j:=(p->>'job')::uuid;
 if op='take' then
 perform 1 from gewerkora_erp.avail161 where partner=k and account=a for update;
 if not found then raise exception 'capacity161';end if;
 end if;
 select * into strict target from gewerkora_v2.jobs where id=j and kind in ('request','direct','sos') for share;
 if op='read' then
 return jsonb_build_object('flow',(select to_jsonb(b) from gewerkora_erp.flow161 b where b.job=j),'sector',target.sector,'region',target.region,'kind',target.kind,'now',now(),'partner',(select b.alias from gewerkora_erp.flow161 w join gewerkora_erp.avail161 b on b.partner=w.taken where w.job=j),
 'history',coalesce((select jsonb_agg(jsonb_build_object('event',event,'at',recorded,'rev',rev,'hash',payload->>'hash','name',payload->>'name') order by rev desc) from gewerkora_erp.log161 where job=j),'[]'));
 end if;
 if target.status in ('cancelled','closed','deleted','rejected') then raise exception 'closed161';end if;
 if op<>'take' then insert into gewerkora_erp.flow161(job) values(j) on conflict do nothing;end if;
 select * into strict f from gewerkora_erp.flow161 where job=j for update;
 stamp:=clock_timestamp();
 if op='take' then
 idx:=1+floor(extract(epoch from stamp-f.started)/300)::integer;
 if f.taken is not null or f.queue[idx] is distinct from k or not exists(select from gewerkora_erp.pool161() where pid=k and uid=a and free>0) then raise exception 'expired161';end if;
 f.taken:=k; f.accepted:=stamp;
 elsif f.rev is distinct from (p->>'rev')::int then raise exception 'stale161';
 elsif op='qualify' then
 x:=p->'answers';
 if jsonb_typeof(x) is distinct from 'object' or exists(select from jsonb_each(x) where key not in ('contact','scope','budget','time','files','decision','intent','call','release') or jsonb_typeof(value)<>'boolean') then raise exception 'answers161';end if;
 f.answers:=x;
 elsif op='sign' then
 if p->>'confirm' is distinct from 'yes' or coalesce(length(trim(p->>'name')),0) not between 2 and 90 or coalesce(p->>'hash','')!~'^[a-f0-9]{64}$' then raise exception 'sign161';end if;
 elsif op='dispatch' then
 if target.kind<>'sos' or f.taken is not null or f.started+cardinality(f.queue)*interval '5 minutes'>stamp or not f.answers@>'{"contact":true,"scope":true,"release":true}' then raise exception 'guard161';end if;
 select array_agg(pid order by stars desc nulls last,free desc,pid) into q from gewerkora_erp.pool161() b
 where free>0 and lower(trim(b.region))=lower(trim(target.region)) and exists(select from regexp_split_to_table(b.trade,',') g where lower(trim(g))=lower(trim(target.sector::text)));
 if q is null then raise exception 'empty161';end if;
 f.queue:=q[1:3];f.started:=stamp;
 elsif op='stop' and f.taken is null and f.started is not null then
 f.started:=null;f.queue:='{}';
 elsif op='rate' and f.taken is not null and f.rating is null and p->>'done'='yes' and p->>'rating'~'^[1-5]$' then f.rating:=(p->>'rating')::int;
 else raise exception 'state161';end if;
 f.rev:=f.rev+1;
 update gewerkora_erp.flow161 set rev=f.rev,answers=f.answers,queue=f.queue,started=f.started,taken=f.taken,accepted=f.accepted,rating=f.rating where job=j;
 insert into gewerkora_erp.log161 values(j,f.rev,a,op,case when op='dispatch' then to_jsonb(f.queue) else p end,stamp);
 return jsonb_build_object('rev',f.rev);
end $$;
revoke all on function gewerkora_erp.route161(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.route161(text,jsonb) to authenticated,anon;
create function public.gw_flow161(op text,p jsonb) returns jsonb language sql security invoker set search_path=pg_catalog return gewerkora_erp.route161(op,p);
revoke all on function public.gw_flow161(text,jsonb) from public,service_role;
grant execute on function public.gw_flow161(text,jsonb) to authenticated,anon;
notify pgrst,'reload schema';
