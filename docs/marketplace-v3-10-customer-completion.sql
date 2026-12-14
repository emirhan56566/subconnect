create table gewerkora_v2.customer_profiles(
 user_id uuid primary key references auth.users(id) on delete cascade,display_name text not null check(length(btrim(display_name)) between 1 and 120),phone text not null default '' check(length(phone)<=40),updated_at timestamptz not null default now()
);
create table gewerkora_v2.customer_messages(
 id uuid primary key default gen_random_uuid(),job_id uuid not null references gewerkora_v2.test_request_details(job_id) on delete cascade,
 sender uuid not null references auth.users(id),from_owner boolean not null,body text not null check(length(btrim(body)) between 1 and 2000),created_at timestamptz not null default now(),read_at timestamptz
);
create index customer_messages_job_idx on gewerkora_v2.customer_messages(job_id,created_at desc);
alter table gewerkora_v2.customer_profiles enable row level security;
alter table gewerkora_v2.customer_messages enable row level security;
revoke all on gewerkora_v2.customer_profiles,gewerkora_v2.customer_messages from public,anon,authenticated;
grant select,insert,update on gewerkora_v2.customer_profiles,gewerkora_v2.customer_messages to service_role;
grant insert,delete on gewerkora_v2.cloud_testers to service_role;
create function public.gw_v310_customer(p_actor uuid,p_action text,p_data jsonb default '{}') returns jsonb language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare own boolean;target uuid;jid uuid;m uuid;q text;pg int;phone text;stage_label text;
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Test access required';end if;
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Invalid data';end if;
 own:=exists(select 1 from owner_identity where user_id=p_actor);
 if p_action='profile' then
 return (select jsonb_build_object('email',u.email,'display_name',coalesce(c.display_name,''),'phone',coalesce(c.phone,'')) from auth.users u left join customer_profiles c on c.user_id=u.id where u.id=p_actor);
 elsif p_action='save_profile' then
 phone:=btrim(coalesce(p_data->>'phone',''));
 if length(phone)>40 or (phone<>'' and phone!~'^[0-9+() /.-]{3,40}$') then raise exception 'Invalid phone';end if;
 insert into customer_profiles(user_id,display_name,phone) values(p_actor,btrim(p_data->>'display_name'),phone) on conflict(user_id) do update set display_name=excluded.display_name,phone=excluded.phone,updated_at=now();
 return '{"ok":true}';
 elsif p_action='my_requests' then
 pg:=greatest(1,least(10000,coalesce((p_data->>'page')::int,1)));
 return (with matched as(select j.id,j.title,j.kind,j.status,j.region,j.created_at,d.trade,d.postal_code,(select count(*) from customer_messages m where m.job_id=j.id and m.from_owner and m.read_at is null) unread from test_request_details d join jobs j on j.id=d.job_id where d.actor=p_actor),rows as(select * from matched order by created_at desc,id limit 40 offset (pg-1)*40) select jsonb_build_object('total',(select count(*) from matched),'page',pg,'items',coalesce((select jsonb_agg(to_jsonb(x)) from rows x),'[]')));
 elsif p_action='access_list' then
 perform require_owner(p_actor);
 return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select t.user_id,u.email,p.display_name,c.name company_name,c.review_status,(select count(*) from test_request_details where actor=t.user_id) requests from cloud_testers t join auth.users u on u.id=t.user_id left join customer_profiles p on p.user_id=t.user_id left join companies c on c.user_id=t.user_id order by t.created_at desc limit 200)x);
 elsif p_action in ('enable','disable') then
 perform require_owner(p_actor);
 if p_action='enable' then
 select id into strict target from auth.users where lower(email)=lower(btrim(p_data->>'email')) and email_confirmed_at is not null and not coalesce(is_anonymous,false);
 if exists(select 1 from owner_identity where user_id=target) or exists(select 1 from staff_members where user_id=target) then raise exception 'Separate customer account required';end if;
 perform pg_advisory_xact_lock(hashtext('gw310_test_access'));
 if (select count(*) from cloud_testers)>=200 and not exists(select 1 from cloud_testers where user_id=target) then raise exception 'Test limit';end if;
 insert into cloud_testers(user_id) values(target) on conflict do nothing;
 else
 target:=(p_data->>'user_id')::uuid;
 if exists(select 1 from basic_entitlements where user_id=target and origin='verified_billing') then raise exception 'Billing account protected';end if;
 delete from cloud_testers where user_id=target;
 end if;
 insert into audit_log(actor,action,entity_id) values(p_actor,'customer.'||p_action,target);return '{"ok":true}';
 end if;
 jid:=nullif(p_data->>'job_id','')::uuid;
 if jid is null or not exists(select 1 from test_request_details d where d.job_id=jid and (own or d.actor=p_actor)) then raise exception 'Request unavailable';end if;
 if p_action='request' then
 update customer_messages set read_at=now() where job_id=jid and from_owner<>own and read_at is null;
 return (select jsonb_build_object('job',jsonb_build_object('id',j.id,'title',j.title,'kind',j.kind,'status',j.status,'region',j.region,'description',j.public_description,'budget_cents',j.budget_cents,'created_at',j.created_at,'trade',d.trade,'postal_code',d.postal_code,'requested_start',d.requested_start,'urgency',d.urgency,'latest_start_local',d.latest_start_local),'messages',coalesce((select jsonb_agg(to_jsonb(x)) from (select id,from_owner,body,created_at from customer_messages where job_id=jid order by created_at desc limit 100)x),'[]')) from jobs j join test_request_details d on d.job_id=j.id where j.id=jid);
 elsif p_action='send' then
 if not exists(select 1 from jobs where id=jid and status not in ('rejected','expired','released')) then raise exception 'Request closed';end if;
 if (select count(*) from customer_messages where job_id=jid)>=200 then raise exception 'Message limit';end if;
 insert into customer_messages(job_id,sender,from_owner,body) values(jid,p_actor,own,btrim(p_data->>'body')) returning id into m;
 insert into audit_log(actor,action,entity_id) values(p_actor,'customer.message',jid);return jsonb_build_object('id',m);
 else raise exception 'Unknown customer action';end if;
end $$;
revoke all on function public.gw_v310_customer(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.gw_v310_customer(uuid,text,jsonb) to service_role;
