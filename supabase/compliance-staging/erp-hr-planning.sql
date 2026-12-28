-- Test HR workspace for existing active staff only. Does not grant new authorization roles.
create table gewerkora_erp.departments(
 id uuid primary key default gen_random_uuid(),name text not null unique check(length(btrim(name)) between 2 and 100),
 actor_id uuid not null references auth.users(id),created_at timestamptz not null default now()
);
create table gewerkora_erp.staff_org(
 staff_id uuid primary key references gewerkora_v2.staff_members(user_id),department_id uuid references gewerkora_erp.departments(id),
 function_label text not null check(length(btrim(function_label)) between 2 and 100),
 weekly_minutes int not null check(weekly_minutes between 0 and 3600),
 revision bigint not null default 1,actor_id uuid not null references auth.users(id),updated_at timestamptz not null default now()
);
create table gewerkora_erp.staff_shifts(
 id uuid primary key default gen_random_uuid(),staff_id uuid not null references gewerkora_v2.staff_members(user_id),
 shift_on date not null,start_min int not null check(start_min between 0 and 1439),end_min int not null check(end_min between 1 and 1440 and end_min>start_min),
 label text not null check(length(btrim(label)) between 2 and 160),actor_id uuid not null references auth.users(id),created_at timestamptz not null default now()
);
create table gewerkora_erp.shift_cancellations(
 shift_id uuid primary key references gewerkora_erp.staff_shifts(id),actor_id uuid not null references auth.users(id),
 note text not null check(length(btrim(note)) between 3 and 300),created_at timestamptz not null default now()
);
create table gewerkora_erp.hr_requests(
 id uuid primary key default gen_random_uuid(),staff_id uuid not null references gewerkora_v2.staff_members(user_id),
 kind text not null check(kind in ('leave','absence','expense')),start_on date not null,end_on date not null check(end_on>=start_on),
 amount_cents bigint not null default 0 check(amount_cents between 0 and 10000000),
 description text not null check(length(btrim(description)) between 1 and 300),
 created_at timestamptz not null default now(),
 check((kind='expense' and amount_cents>0 and start_on=end_on) or (kind in ('leave','absence') and amount_cents=0))
);
create table gewerkora_erp.hr_decisions(
 id bigint generated always as identity primary key,request_id uuid not null references gewerkora_erp.hr_requests(id),
 actor_id uuid not null references auth.users(id),state text not null check(state in ('approved','rejected','withdrawn')),
 note text not null check(length(btrim(note)) between 3 and 300),created_at timestamptz not null default now()
);
create index hr_requests_staff on gewerkora_erp.hr_requests(staff_id,start_on);
create index hr_decisions_lookup on gewerkora_erp.hr_decisions(request_id,id desc);
create index hr_shifts_staff on gewerkora_erp.staff_shifts(staff_id,shift_on);
do $gw$ declare t text;begin
 foreach t in array array['departments','staff_org','staff_shifts','shift_cancellations','hr_requests','hr_decisions'] loop
 execute format('alter table gewerkora_erp.%I enable row level security',t);
 execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated,service_role',t);
 if t<>'staff_org' then execute format('create trigger immutable_hr_history before update or delete on gewerkora_erp.%I for each row execute function gewerkora_admin_security.reject_mutation()',t);end if;
 end loop;
end $gw$;
revoke all on all sequences in schema gewerkora_erp from public,anon,authenticated,service_role;
create function gewerkora_erp.hr_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare a uuid:=auth.uid(); own boolean:=false; sid uuid; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 own:=exists(select 1 from gewerkora_v2.owner_identity where singleton and user_id=a);
 if own then sid:=gewerkora_admin_security.owner_session();if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 else a:=gewerkora_erp.staff_actor();end if;
 return jsonb_build_object('locked',false,'test_only',true,'owner',own,
 'departments',(select coalesce(jsonb_agg(to_jsonb(x) order by x.name),'[]'::jsonb) from (select d.id,d.name from gewerkora_erp.departments d where own or exists(select 1 from gewerkora_erp.staff_org o where o.staff_id=a and o.department_id=d.id))x),
 'staff',(select coalesce(jsonb_agg(to_jsonb(x) order by x.display_name),'[]'::jsonb) from (select s.user_id id,s.display_name,s.role,s.active,o.department_id,d.name department,o.function_label,o.weekly_minutes,coalesce(o.revision,0)::text revision from gewerkora_v2.staff_members s left join gewerkora_erp.staff_org o on o.staff_id=s.user_id left join gewerkora_erp.departments d on d.id=o.department_id where own or s.user_id=a order by s.display_name limit 200)x),
 'shifts',(select coalesce(jsonb_agg(to_jsonb(x) order by x.shift_on,x.start_min),'[]'::jsonb) from (select h.id,h.staff_id,s.display_name,h.shift_on,h.start_min,h.end_min,h.label,c.shift_id is not null cancelled from gewerkora_erp.staff_shifts h join gewerkora_v2.staff_members s on s.user_id=h.staff_id left join gewerkora_erp.shift_cancellations c on c.shift_id=h.id where (own or h.staff_id=a) and h.shift_on between today-30 and today+90 order by h.shift_on,h.start_min limit 500)x),
 'requests',(select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb) from (select r.id,r.staff_id,s.display_name,r.kind,r.start_on,r.end_on,r.amount_cents::text amount_cents,r.description,coalesce(d.state,'pending') state,coalesce(d.id,0)::text revision,d.note,r.created_at from gewerkora_erp.hr_requests r join gewerkora_v2.staff_members s on s.user_id=r.staff_id left join lateral(select * from gewerkora_erp.hr_decisions where request_id=r.id order by id desc limit 1)d on true where own or r.staff_id=a order by r.created_at desc limit 200)x));
end $gw$;
create function gewerkora_erp.hr_write(p_action text,p_data jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare a uuid:=auth.uid(); own boolean:=false; sid uuid; target uuid; staff uuid; dept uuid; dt date; enddate date; today date:=(now() at time zone 'Europe/Berlin')::date; startm int; endm int; rev bigint; state text; kind text;
begin
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 or p_data->'explicit_test' is distinct from 'true'::jsonb then raise exception 'Test-only guard';end if;
 own:=exists(select 1 from gewerkora_v2.owner_identity where singleton and user_id=a);
 if own then sid:=gewerkora_admin_security.require_fresh();perform gewerkora_admin_security.require_lease();
 else a:=gewerkora_erp.staff_actor();if p_action not in ('request','withdraw') then raise exception 'Owner action' using errcode='42501';end if;end if;
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only gate';end if;
 if p_action='department' and own then
 insert into gewerkora_erp.departments(name,actor_id) values(btrim(p_data->>'name'),a) returning id into target;
 elsif p_action='staff_org' and own then
 staff:=(p_data->>'staff_id')::uuid;dept:=nullif(p_data->>'department_id','')::uuid;
 perform 1 from gewerkora_v2.staff_members where user_id=staff and active for update;if not found then raise exception 'Active staff required';end if;
 select revision into rev from gewerkora_erp.staff_org where staff_id=staff;
 if coalesce(rev,0) is distinct from (p_data->>'expected')::bigint then raise exception 'Staff record changed' using errcode='40001';end if;
 insert into gewerkora_erp.staff_org(staff_id,department_id,function_label,weekly_minutes,actor_id) values(staff,dept,btrim(p_data->>'function_label'),(p_data->>'weekly_minutes')::int,a)
 on conflict(staff_id) do update set department_id=excluded.department_id,function_label=excluded.function_label,weekly_minutes=excluded.weekly_minutes,actor_id=excluded.actor_id,revision=gewerkora_erp.staff_org.revision+1,updated_at=now();
 elsif p_action='shift' and own then
 staff:=(p_data->>'staff_id')::uuid;dt:=(p_data->>'date')::date;startm:=(p_data->>'start_min')::int;endm:=(p_data->>'end_min')::int;
 perform 1 from gewerkora_v2.staff_members where user_id=staff and active for update;if not found then raise exception 'Active staff required';end if;
 if dt is null or dt<today or dt>today+365 or startm is null or endm is null or startm<0 or endm>1440 or endm<=startm then raise exception 'Invalid shift';end if;
 if exists(select 1 from gewerkora_erp.staff_shifts s where staff_id=staff and shift_on=dt and s.start_min<endm and s.end_min>startm and not exists(select 1 from gewerkora_erp.shift_cancellations c where c.shift_id=s.id)) then raise exception 'Overlapping shift';end if;
 if exists(select 1 from gewerkora_erp.hr_requests r join lateral(select d.state from gewerkora_erp.hr_decisions d where d.request_id=r.id order by d.id desc limit 1)x on true where r.staff_id=staff and r.kind in ('leave','absence') and dt between r.start_on and r.end_on and x.state='approved') then raise exception 'Approved absence';end if;
 insert into gewerkora_erp.staff_shifts(staff_id,shift_on,start_min,end_min,label,actor_id) values(staff,dt,startm,endm,btrim(p_data->>'label'),a) returning id into target;
 elsif p_action='cancel_shift' and own then
 target:=(p_data->>'shift_id')::uuid;
 insert into gewerkora_erp.shift_cancellations(shift_id,actor_id,note) values(target,a,btrim(p_data->>'note'));
 elsif p_action='request' and not own then
 dt:=(p_data->>'start_on')::date;enddate:=(p_data->>'end_on')::date;kind:=p_data->>'kind';
 if dt is null or enddate is null or dt<today-90 or enddate>today+365 or enddate<dt or (kind='expense' and dt>today) or (kind='leave' and dt<today) then raise exception 'Invalid dates';end if;
 -- Absence records intentionally do not accept medical details.
 insert into gewerkora_erp.hr_requests(staff_id,kind,start_on,end_on,amount_cents,description) values(a,kind,dt,enddate,case when kind='expense' then (p_data->>'amount_cents')::bigint else 0 end,case when kind='expense' then btrim(p_data->>'description') else 'Interner Abwesenheitsantrag' end) returning id into target;
 elsif p_action in ('decision','withdraw') then
 target:=(p_data->>'request_id')::uuid;
 select r.staff_id,r.kind into staff,kind from gewerkora_erp.hr_requests r where r.id=target;
 if staff is null or not own and staff<>a then raise exception 'Request unavailable' using errcode='42501';end if;
 perform 1 from gewerkora_v2.staff_members where user_id=staff for update;
 perform 1 from gewerkora_erp.hr_requests where id=target for update;
 select d.id,d.state into rev,state from gewerkora_erp.hr_decisions d where d.request_id=target order by d.id desc limit 1;
 if coalesce(rev,0) is distinct from (p_data->>'expected')::bigint or coalesce(state,'pending')<>'pending' then raise exception 'Request already resolved';end if;
 state:=case when p_action='withdraw' and not own then 'withdrawn' when p_action='decision' and own and p_data->>'state' in ('approved','rejected') then p_data->>'state' else null end;
 if state is null then raise exception 'Invalid decision';end if;
 if state='approved' and kind in ('leave','absence') and exists(select 1 from gewerkora_erp.hr_requests r join gewerkora_erp.staff_shifts s on s.staff_id=r.staff_id and s.shift_on between r.start_on and r.end_on where r.id=target and not exists(select 1 from gewerkora_erp.shift_cancellations c where c.shift_id=s.id)) then raise exception 'Cancel overlapping shifts first';end if;
 insert into gewerkora_erp.hr_decisions(request_id,actor_id,state,note) values(target,a,state,btrim(p_data->>'note'));
 else raise exception 'Unsupported HR action' using errcode='42501';end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.hr_read(),gewerkora_erp.hr_write(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.hr_read(),gewerkora_erp.hr_write(text,jsonb) to authenticated;
create function public.gw_erp_hr_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.hr_read() $gw$;
create function public.gw_erp_hr_write(p_action text,p_data jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.hr_write(p_action,p_data) $gw$;
revoke all on function public.gw_erp_hr_read(),public.gw_erp_hr_write(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_hr_read(),public.gw_erp_hr_write(text,jsonb) to authenticated;
