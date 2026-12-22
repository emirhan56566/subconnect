-- Staging only. No public enrollment or real customer intake.
alter table gewerkora_v2.test_request_details alter column actor drop not null;
create table gewerkora_v2.guest_test_codes(
 id uuid primary key default gen_random_uuid(), code_hash bytea unique not null,
 purpose text not null check(purpose in ('request','contact')),created_at timestamptz not null default now(),
 expires_at timestamptz not null default now()+interval '7 days',used_at timestamptz,
 revoked_at timestamptz, job_id uuid references gewerkora_v2.jobs(id),
 created_by uuid not null references auth.users(id)
);
create table gewerkora_v2.contact_inbox(
 id uuid primary key default gen_random_uuid(),sender uuid references auth.users(id),
 name text not null check(length(btrim(name)) between 1 and 120),
 email text not null check(length(email) between 3 and 254),
 body text not null check(length(btrim(body)) between 1 and 2000),
 status text not null default 'new' check(status in ('new','done')),
 created_at timestamptz not null default now()
);
alter table gewerkora_v2.guest_test_codes enable row level security;
alter table gewerkora_v2.contact_inbox enable row level security;
revoke all on gewerkora_v2.guest_test_codes,gewerkora_v2.contact_inbox from public,anon,authenticated;
grant select,insert,update on gewerkora_v2.guest_test_codes,gewerkora_v2.contact_inbox to service_role;
create function public.gw_v311_intake(p_actor uuid,p_action text,p_data jsonb default '{}') returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare own boolean; code text; g guest_test_codes%rowtype; j uuid; tr text; sec text; z text; em text; ph text; n text; b text; k text; budget bigint; purpose_name text;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Invalid data';end if;
 own:=exists(select 1 from owner_identity where user_id=p_actor);
 if p_action in ('create_code','codes','revoke_code','contacts','close_contact') then
  perform require_owner(p_actor);
  if p_action='create_code' then
   purpose_name:=p_data->>'purpose';
   if purpose_name is null or purpose_name not in ('request','contact') then raise exception 'Invalid purpose';end if;
   perform pg_advisory_xact_lock(hashtext('gw311_codes'));
   if (select count(*) from guest_test_codes where revoked_at is null and expires_at>now() and used_at is null)>=30 then raise exception 'Code limit';end if;
   code:=replace(gen_random_uuid()::text,'-','')||replace(gen_random_uuid()::text,'-','');
   insert into guest_test_codes(code_hash,purpose,created_by) values(sha256(convert_to(code,'UTF8')),purpose_name,p_actor);
   return jsonb_build_object('code',code,'purpose',purpose_name,'valid_days',7);
  elsif p_action='codes' then
   return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select id,purpose,created_at,expires_at,used_at,revoked_at,job_id from guest_test_codes order by created_at desc limit 100)x);
  elsif p_action='revoke_code' then
   update guest_test_codes set revoked_at=now() where id=(p_data->>'id')::uuid and revoked_at is null;return '{"ok":true}';
  elsif p_action='contacts' then
   return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select id,name,email,body,status,created_at from contact_inbox order by (status='done'),created_at desc limit 100)x);
  else
   update contact_inbox set status='done' where id=(p_data->>'id')::uuid;return '{"ok":true}';
  end if;
 end if;
 if p_action is null or p_action not in ('submit_guest','guest_status','contact') then raise exception 'Unknown action';end if;
 if p_action='contact' and p_actor is not null then
  if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Test access required';end if;
  select email into em from auth.users where id=p_actor and email_confirmed_at is not null;
  if em is null then raise exception 'Verified email required';end if;
  if (select count(*) from contact_inbox where sender=p_actor and created_at>now()-interval '1 day')>=10 then raise exception 'Contact limit';end if;
 else
  code:=lower(btrim(coalesce(p_data->>'code','')));
  if code !~ '^[0-9a-f]{64}$' then raise exception 'Invalid or expired test code';end if;
  select * into g from guest_test_codes where code_hash=sha256(convert_to(code,'UTF8')) and revoked_at is null and expires_at>now() for update;
  if not found then raise exception 'Invalid or expired test code';end if;
  if p_action='guest_status' then
   if g.purpose<>'request' or g.used_at is null or g.job_id is null then raise exception 'Invalid or expired test code';end if;
   return (select jsonb_build_object('id',id,'status',status) from jobs where id=g.job_id);
  end if;
  if g.used_at is not null or g.purpose<>(case when p_action='contact' then 'contact' else 'request' end) then raise exception 'Invalid or expired test code';end if;
  em:=btrim(coalesce(p_data->>'email',''));
 end if;
 n:=btrim(coalesce(p_data->>'name',''));b:=btrim(coalesce(p_data->>'description',''));
 if length(n) not between 1 and 120 or length(em) not between 3 and 254 or em !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or length(b) not between 1 and 1600 then raise exception 'Invalid fields';end if;
 if p_action='contact' then
  insert into contact_inbox(sender,name,email,body) values(p_actor,n,em,b) returning id into j;
  if p_actor is null then update guest_test_codes set used_at=now() where id=g.id;end if;
  return jsonb_build_object('id',j,'contact',true);
 end if;
 tr:=p_data->>'trade';z:=p_data->>'zip';k:=p_data->>'kind';
 if not exists(select 1 from research_terms where trade=tr) or coalesce(z,'')!~'^[0-9]{5}$' or k is null or k not in ('request','sos') or coalesce(length(btrim(p_data->>'title')),0) not between 1 and 120 then raise exception 'Invalid request';end if;
 ph:=nullif(btrim(p_data->>'phone'),'');
 if ph is not null and (length(ph)>40 or ph!~'^[0-9+() /.-]{3,40}$') then raise exception 'Invalid phone';end if;
 if k='sos' and (ph is null or coalesce(p_data->>'urgency','') not in ('Heute','Innerhalb von 24 Stunden','Innerhalb von 48 Stunden','Innerhalb einer Woche')) then raise exception 'Invalid SOS';end if;
 budget:=(p_data->>'budget_cents')::bigint;
 select sector into sec from research_terms where trade=tr;
 j:=submit_guest(k,p_data->>'title',sec,'PLZ '||z,'Gewerk: '||tr||E'\n'||b,budget,n,em);
 update request_contacts set contact_phone=ph where job_id=j;
 insert into test_request_details(job_id,actor,trade,postal_code,customer_type,requested_start,urgency,latest_start_local) values(j,null,tr,z,left(coalesce(p_data->>'customer_type',''),80),left(coalesce(p_data->>'start',''),80),left(coalesce(p_data->>'urgency',''),80),left(coalesce(p_data->>'deadline',''),40));
 update guest_test_codes set used_at=now(),job_id=j,expires_at=now()+interval '30 days' where id=g.id;
 return jsonb_build_object('id',j,'guest',true);
end $$;
revoke all on function public.gw_v311_intake(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.gw_v311_intake(uuid,text,jsonb) to service_role;
