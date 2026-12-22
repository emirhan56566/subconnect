-- Gewerkora R20: internal commission tariff and immutable case-plan references.
begin;
create table gewerkora_erp.commission_tariff_versions (
 id bigint generated always as identity primary key,
 fixed_cents bigint not null check (fixed_cents between 0 and 100000000),
 anchors jsonb not null,
 created_at timestamptz not null default now(),
 actor_id uuid
);
alter table gewerkora_erp.commission_tariff_versions enable row level security;
revoke all on gewerkora_erp.commission_tariff_versions from public, anon, authenticated, service_role;
create table gewerkora_erp.commission_plan_snapshots (
 plan_id bigint primary key references gewerkora_erp.fee_plans(id),
 tariff_id bigint not null references gewerkora_erp.commission_tariff_versions(id),
 order_net_cents bigint check(order_net_cents between 1 and 10000000000),
 source_amount_cents bigint check(source_amount_cents between 1 and 10000000000),
 recommended_net_cents bigint,
 actual_net_cents bigint not null check(actual_net_cents > 0),
 created_at timestamptz not null default now()
);
alter table gewerkora_erp.commission_plan_snapshots enable row level security;
revoke all on gewerkora_erp.commission_plan_snapshots from public, anon, authenticated, service_role;

create function gewerkora_erp.validate_commission_tariff(p_fixed bigint,p_anchors jsonb) returns void
language plpgsql immutable set search_path=pg_catalog as $$
declare a jsonb; o bigint; f bigint; prev_o bigint:=0; prev_f bigint:=0;
begin
 if p_fixed is null or p_fixed not between 0 and 100000000 or jsonb_typeof(p_anchors) is distinct from 'array' or jsonb_array_length(p_anchors)<>8 then raise exception 'Invalid tariff';end if;
 for a in select value from jsonb_array_elements(p_anchors) loop
  if jsonb_typeof(a) is distinct from 'array' or jsonb_array_length(a)<>2 or (a->>0) !~ '^[0-9]{1,11}$' or (a->>1) !~ '^[0-9]{1,9}$' then raise exception 'Invalid tariff anchor';end if;
  o:=(a->>0)::bigint;f:=(a->>1)::bigint;
  if o is null or f is null or o<=prev_o or o>10000000000 or f<p_fixed or f<=0 or f>o or f<prev_f or f>84033613 or (prev_o>0 and f::numeric*prev_o>prev_f::numeric*o) then raise exception 'Tariff must have increasing order values, nondecreasing fees and nonincreasing effective rates';end if;
  prev_o:=o;prev_f:=f;
 end loop;
end $$;
create function gewerkora_erp.commission_quote(p_anchors jsonb,p_order bigint) returns bigint
language plpgsql immutable set search_path=pg_catalog as $$
declare a jsonb; o bigint; f bigint; prev_o bigint; prev_f bigint;
begin
 if p_order is null then return null;end if;
 for a in select value from jsonb_array_elements(p_anchors) loop
  o:=(a->>0)::bigint;f:=(a->>1)::bigint;
  if p_order=o then return f;end if;
  if p_order<o then
   if prev_o is null then return null;end if;
   return round(prev_f::numeric+(f-prev_f)::numeric*(p_order-prev_o)/(o-prev_o))::bigint;
  end if;
  prev_o:=o;prev_f:=f;
 end loop;
 return null;
end $$;
select gewerkora_erp.validate_commission_tariff(20000,'[[500000,40000],[1000000,60000],[2500000,137500],[5000000,262500],[10000000,500000],[25000000,1187500],[50000000,2250000],[100000000,4250000]]'::jsonb);
insert into gewerkora_erp.commission_tariff_versions(fixed_cents,anchors) values(20000,'[[500000,40000],[1000000,60000],[2500000,137500],[5000000,262500],[10000000,500000],[25000000,1187500],[50000000,2250000],[100000000,4250000]]');

create function gewerkora_erp.commission_read(p_job uuid) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $$
declare t gewerkora_erp.commission_tariff_versions%rowtype; snap jsonb; pid bigint;
begin
 perform gewerkora_admin_security.require_lease();
 select * into strict t from gewerkora_erp.commission_tariff_versions order by id desc limit 1;
 if p_job is not null then
  if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Unknown case' using errcode='42501';end if;
  select plan_id into pid from gewerkora_erp.case_invoices where job_id=p_job;
  if pid is null then select id into pid from gewerkora_erp.fee_plans where job_id=p_job order by id desc limit 1;end if;
  select jsonb_build_object('plan_id',s.plan_id::text,'tariff_id',s.tariff_id::text,'order_net_cents',s.order_net_cents::text,'source_amount_cents',s.source_amount_cents::text,'recommended_net_cents',s.recommended_net_cents::text,'actual_net_cents',s.actual_net_cents::text,'fixed_cents',v.fixed_cents::text) into snap
  from gewerkora_erp.commission_plan_snapshots s join gewerkora_erp.commission_tariff_versions v on v.id=s.tariff_id where s.plan_id=pid;
 end if;
 return jsonb_build_object('internal_only',true,'id',t.id::text,'fixed_cents',t.fixed_cents::text,'anchors',t.anchors,'created_at',t.created_at,'snapshot',snap);
end $$;

create function gewerkora_erp.commission_tariff_write(p_expected bigint,p_fixed bigint,p_anchors jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $$
declare rev bigint;
begin
 perform gewerkora_admin_security.require_lease();
 perform gewerkora_erp.validate_commission_tariff(p_fixed,p_anchors);
 lock table gewerkora_erp.commission_tariff_versions in share row exclusive mode;
 select max(id) into rev from gewerkora_erp.commission_tariff_versions;
 if rev is distinct from p_expected then raise exception 'Tariff changed' using errcode='40001';end if;
 insert into gewerkora_erp.commission_tariff_versions(fixed_cents,anchors,actor_id) values(p_fixed,p_anchors,auth.uid()) returning id into rev;
 return jsonb_build_object('recorded',true,'internal_only',true,'id',rev::text);
end $$;

create function gewerkora_erp.commission_plan_write(p_job uuid,p_data jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $$
declare t gewerkora_erp.commission_tariff_versions%rowtype; oldp gewerkora_erp.fee_plans%rowtype; pid bigint; amount bigint; source_amount bigint; actual bigint; gross bigint; quote bigint; r jsonb;
begin
 perform gewerkora_admin_security.require_lease();
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Invalid payload';end if;
 lock table gewerkora_erp.commission_tariff_versions in share mode;
 select * into strict t from gewerkora_erp.commission_tariff_versions order by id desc limit 1;
 if t.id is distinct from (p_data->>'tariff_id')::bigint then raise exception 'Tariff changed' using errcode='40001';end if;
 actual:=(p_data->>'actual_net_cents')::bigint;amount:=(p_data->>'order_net_cents')::bigint;source_amount:=(p_data->>'source_amount_cents')::bigint;
 if actual is null or actual not between 1 and 84033613 or (amount is not null and amount not between 1 and 10000000000) then raise exception 'Invalid commission amount';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Unknown case' using errcode='42501';end if;
 select * into oldp from gewerkora_erp.fee_plans where job_id=p_job order by id desc limit 1;
 gross:=(actual*119+50)/100;
 -- Preserve the exact historic gross amount if the net amount was not edited.
 if oldp.id is not null and (oldp.gross_cents*100+59)/119=actual then gross:=oldp.gross_cents;end if;
 quote:=gewerkora_erp.commission_quote(t.anchors,amount);
 r:=gewerkora_erp.write_case(p_job,'fee_plan',p_data||jsonb_build_object('gross_cents',gross::text));
 select id into strict pid from gewerkora_erp.fee_plans where job_id=p_job order by id desc limit 1;
 insert into gewerkora_erp.commission_plan_snapshots(plan_id,tariff_id,order_net_cents,source_amount_cents,recommended_net_cents,actual_net_cents) values(pid,t.id,amount,source_amount,quote,actual);
 return r;
end $$;
create function public.gw_erp_commission_tariff_read(p_job uuid default null) returns jsonb
language sql set search_path=pg_catalog as $$ select gewerkora_erp.commission_read(p_job) $$;
create function public.gw_erp_commission_tariff_write(p_expected bigint,p_fixed bigint,p_anchors jsonb) returns jsonb
language sql set search_path=pg_catalog as $$ select gewerkora_erp.commission_tariff_write(p_expected,p_fixed,p_anchors) $$;
create function public.gw_erp_commission_plan_write(p_job uuid,p_data jsonb) returns jsonb
language sql set search_path=pg_catalog as $$ select gewerkora_erp.commission_plan_write(p_job,p_data) $$;
revoke all on function gewerkora_erp.validate_commission_tariff(bigint,jsonb), gewerkora_erp.commission_quote(jsonb,bigint), gewerkora_erp.commission_read(uuid), gewerkora_erp.commission_tariff_write(bigint,bigint,jsonb), gewerkora_erp.commission_plan_write(uuid,jsonb), public.gw_erp_commission_tariff_read(uuid), public.gw_erp_commission_tariff_write(bigint,bigint,jsonb), public.gw_erp_commission_plan_write(uuid,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.commission_read(uuid), gewerkora_erp.commission_tariff_write(bigint,bigint,jsonb), gewerkora_erp.commission_plan_write(uuid,jsonb), public.gw_erp_commission_tariff_read(uuid), public.gw_erp_commission_tariff_write(bigint,bigint,jsonb), public.gw_erp_commission_plan_write(uuid,jsonb) to authenticated;
commit;

