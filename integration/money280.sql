-- R221–280. This ledger never calls bank, delivery or production billing services.
alter table gewerkora_erp.bills100 add column delivery280 text check (delivery280 in ('queued','failed','sent','delivered'));
create table gewerkora_erp.log280(
 id bigint generated always as identity primary key,
 actor uuid not null, action text not null, ref text not null, payload jsonb not null,
 created timestamptz not null default now()
);
create index log280_actor_ref on gewerkora_erp.log280(actor,ref,id desc);
create unique index log280_receipt on gewerkora_erp.log280(actor,ref) where action='expense';
alter table gewerkora_erp.log280 enable row level security;
revoke all on gewerkora_erp.log280 from public,anon,authenticated,service_role;

create function gewerkora_erp.rule280(a uuid,r text) returns jsonb language sql stable set search_path=pg_catalog as $$
 select coalesce((select payload from gewerkora_erp.log280 where actor=a and ref=r order by id desc limit 1),'{}')
$$;
revoke all on function gewerkora_erp.rule280(uuid,text) from public,anon,authenticated,service_role;
create or replace function gewerkora_erp.rate190() returns integer language sql stable set search_path=pg_catalog as $$
 select case when data->>'regime'='small' then 0 when data->>'regime' in ('regular','other') and data->>'tax' in ('0','7','19') then (data->>'tax')::int end
 from gewerkora_erp.master190 where owner_id=auth.uid() and kind='company' and
 coalesce(nullif(data->>'valid','')::date,(now() at time zone 'Europe/Berlin')::date)<=(now() at time zone 'Europe/Berlin')::date order by rev desc limit 1
$$;

create function public.gw_money280(op text,p jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare
 a uuid:=auth.uid(); today date:=(now() at time zone 'Europe/Berlin')::date;
 pol jsonb; z jsonb; r text; d date; n bigint; prev text; lastid bigint; locked date;
 b gewerkora_erp.bills100%rowtype; entry jsonb; src jsonb;
begin
 if a is null or not exists(select from gewerkora_v2.owner_identity where user_id=a)
 or not exists(select from gewerkora_v2.settings where singleton and staging_enabled)
 or not exists(select from gewerkora_billing.issuer_profile where singleton and not issuance_enabled)
 then raise exception 'Owner staging only' using errcode='42501';end if;
 perform gewerkora_admin_security.require_lease();
 if op is null or p is null or jsonb_typeof(p)<>'object' or length(p::text)>10000 then raise exception 'R280 input';end if;
 if op in ('rates','pause','resume') then
   select job into strict r from gewerkora_erp.bills100 where actor=a and id=(p->>'id')::bigint;
   perform pg_advisory_xact_lock(hashtextextended('finance100:'||r,0));
 end if;
 perform pg_advisory_xact_lock(hashtextextended(a::text,280));
 pol:=gewerkora_erp.rule280(a,'policy');
 locked:=(pol->>'locked')::date;
 if op='read' then
 return jsonb_build_object('test_only',true,'today',today,'policy',pol,'rate',gewerkora_erp.rate190(),
 'reviewers',coalesce((select jsonb_agg(jsonb_build_object('id',m.user_id,'name',m.display_name) order by m.display_name) from gewerkora_erp.team26 tm join gewerkora_v2.staff_members m on m.user_id=tm.uid where m.active and tm.cfg->>'finance28'='true' and m.user_id<>a),'[]'),
 'bills',coalesce((select jsonb_agg((to_jsonb(q)-'doc'-'actor')||jsonb_build_object('doc',q.doc-'logo') order by id desc) from gewerkora_erp.bills100 q where q.actor=a and q.state<>'discarded'),'[]'),
 'events',coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'bill',e.bill,'op',e.op,'at',e.at,'actor',e.actor,
 'day',case when e.op in ('pay','refund') and e.payload->>'posted280' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then e.payload->>'posted280' else ((e.at at time zone 'Europe/Berlin')::date)::text end,
 'number',e.payload->>'number','ref',e.payload->>'transaction220','amount',case when e.op='import' then e.payload->>'paid' else e.payload->>'amount' end,
 'reason',left(e.payload->>'reason',500)) order by e.id desc)
 from gewerkora_erp.events100 e join gewerkora_erp.bills100 q on q.id=e.bill where q.actor=a),'[]'),
 'logs',coalesce((select jsonb_agg(to_jsonb(l)||jsonb_build_object('day',(l.created at time zone 'Europe/Berlin')::date) order by id desc) from gewerkora_erp.log280 l where l.actor=a),'[]'),
 'receipts',coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'ref',e.ref,'seller',e.payload->>'seller','number',e.payload->>'number','date',e.payload->>'date','cents',e.payload->>'cents','credit',e.payload->>'credit') order by e.id desc)
 from gewerkora_erp.audit220 e where e.actor=a and e.section='finance' and e.action='receive' and exists(select from gewerkora_erp.audit220 k where k.actor=a and k.section='finance' and k.ref=e.ref and k.action='reviewed')),'[]'),
 'plans',coalesce((select jsonb_agg(q order by q.id desc) from (select distinct on(f.job_id) f.id,f.job_id as job,gewerkora_erp.case_number_info(f.job_id) as numbers,f.gross_cents as gross,f.payer_side as payer,f.success_condition,f.due_condition,f.created_at,s.order_net_cents,s.actual_net_cents,s.recommended_net_cents,s.tariff_id
 from gewerkora_erp.fee_plans f left join gewerkora_erp.commission_plan_snapshots s on s.plan_id=f.id where f.actor_id=a order by f.job_id,f.id desc)q),'[]'));
 end if;
 if p->>'confirm' is distinct from 'yes' then raise exception 'R280 confirm';end if;
 if op='policy' then
   r:='policy';
   d:=nullif(p->>'locked','')::date;
   if d>=today or (locked is not null and (d is null or d<locked)) then raise exception 'R280 locked';end if;
   if coalesce(p->>'opening','')!~'^-?[0-9]{1,12}$' or coalesce(p->>'threshold','')!~'^[0-9]{1,10}$'
    or jsonb_typeof(p->'days') is distinct from 'array' or jsonb_array_length(p->'days')<>4
    or exists(select from jsonb_array_elements_text(p->'days') with ordinality t(v,i)
      where v is null or v!~'^[1-9][0-9]{0,2}$' or (i>1 and v::int<=(p->'days'->>(i::int-2))::int)) then raise exception 'R280 policy';end if;
   z:=jsonb_build_object('threshold',(p->>'threshold')::bigint,'opening',(p->>'opening')::bigint,'days',p->'days','locked',d);
 elsif op='limit' then
   r:='limit:'||(p->>'user')::uuid::text;
   if r is null or not exists(select from gewerkora_erp.team26 tm join gewerkora_v2.staff_members m on m.user_id=tm.uid where m.active and tm.cfg->>'finance28'='true' and m.user_id=(p->>'user')::uuid and m.user_id<>a) or coalesce(p->>'cap','')!~'^[0-9]{1,10}$' then raise exception 'R280 input';end if;
   z:=jsonb_build_object('cap',(p->>'cap')::bigint);
 elsif op='expense' then
   if exists(select from unnest(array['seller','number','date','due','category','account','center']) f where nullif(trim(p->>f),'') is null)
    or coalesce(p->>'gross','')!~'^-?[1-9][0-9]{0,10}$' or coalesce(p->>'vat','')!~'^-?[0-9]{1,11}$' then raise exception 'R280 fields';end if;
   d:=(p->>'date')::date;
   if d<=locked then raise exception 'R280 locked';end if;
   if d>today or (p->>'due')::date<d or abs((p->>'vat')::bigint)>=abs((p->>'gross')::bigint) or sign((p->>'vat')::numeric)*sign((p->>'gross')::numeric)<0 then raise exception 'R280 fields';end if;
   if nullif(p->>'job','') is not null and not exists(select from gewerkora_erp.fee_plans where job_id=(p->>'job')::uuid and actor_id=a) then raise exception 'R280 job';end if;
   r:='expense:'||lower(trim(p->>'seller'))||'|'||lower(trim(p->>'number'));
   if exists(select from gewerkora_erp.log280 where actor=a and ref=r) then raise exception 'Duplicate280';end if;
   select payload into src from gewerkora_erp.audit220 where actor=a and section='finance' and ref=substr(r,9) and action='receive';
   if src is not null or nullif(p->>'source','') is not null then
     if src is null or p->>'source' is distinct from substr(r,9) or (src->>'date')::date is distinct from d
       or (case when src->>'credit'='true' then -abs((src->>'cents')::bigint) else (src->>'cents')::bigint end) is distinct from (p->>'gross')::bigint
       or not exists(select from gewerkora_erp.audit220 where actor=a and section='finance' and ref=substr(r,9) and action='reviewed') then raise exception 'R280 receipt';end if;
   end if;
   z:=jsonb_build_object('seller',trim(p->>'seller'),'number',trim(p->>'number'),'date',d,'due',(p->>'due')::date,
   'gross',(p->>'gross')::bigint,'vat',(p->>'vat')::bigint,'category',trim(p->>'category'),'account',trim(p->>'account'),
   'center',trim(p->>'center'),'job',p->>'job','source',p->>'source');
 elsif op in ('accept','payable','undo','reverse') then
   r:=p->>'ref';
   select id,action into lastid,prev from gewerkora_erp.log280 where actor=a and ref=r order by id desc limit 1;
   select payload into entry from gewerkora_erp.log280 where actor=a and ref=r and action='expense';
   if entry is null or lastid is distinct from (p->>'rev')::bigint or not ((prev='expense' and op='accept') or (prev in ('accept','undo') and op='payable') or (prev='payable' and op='undo') or (prev in ('expense','accept','undo') and op='reverse')) then raise exception 'Version changed';end if;
   if op='accept' and (entry->>'date')::date<=locked then raise exception 'R280 locked';end if;
   z:=jsonb_build_object('reason',p->>'reason','gross',entry->>'gross','vat',entry->>'vat','from',prev);
 elsif op in ('rates','pause','resume') then
   select * into strict b from gewerkora_erp.bills100 where actor=a and id=(p->>'id')::bigint for update;
   r:='bill:'||b.id;
   n:=b.gross-b.credit-b.paid;
   if b.rev is distinct from (p->>'rev')::int or b.state<>'sent' or b.finished is not null or n<1 or (b.delivery280 is not null and b.delivery280<>'delivered') then raise exception 'Version changed';end if;
   if op='rates' and (coalesce((p->>'count')::int,0) not between 2 and least(36,n) or nullif(p->>'start','') is null or (p->>'start')::date<today) then raise exception 'R280 rates';end if;
   z:=jsonb_build_object('mode',op,'reason',p->>'reason','balance',n,'count',case when op='rates' then (p->>'count')::int end,'start',case when op='rates' then (p->>'start')::date end);
   update gewerkora_erp.bills100 set rev=rev+1,updated=now() where id=b.id;
 else raise exception 'R280 input';end if;
 if op in ('undo','reverse','rates','pause','resume','limit','policy') and length(trim(coalesce(p->>'reason',''))) not between 4 and 500 then raise exception 'R280 reason';end if;
 if op in ('policy','limit') then
   select max(id) into lastid from gewerkora_erp.log280 where actor=a and ref=r;
   if coalesce(lastid,0) is distinct from (p->>'rev')::bigint then raise exception 'Version changed';end if;
   z:=z||jsonb_build_object('reason',p->>'reason');
 end if;
 insert into gewerkora_erp.log280(actor,action,ref,payload) values(a,op,r,z) returning id into lastid;
 return jsonb_build_object('test_only',true,'saved',op,'id',lastid);
end $$;
revoke all on function public.gw_money280(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_money280(text,jsonb) to authenticated;

-- Preserve R100–220 ACLs, existing checks, and transaction boundaries. Abort on schema drift.
do $patch$
declare orig text; src text; marker text; fn regprocedure;
begin
 fn:='gewerkora_erp.work110(text,jsonb)'::regprocedure;
 orig:=pg_get_functiondef(fn);
 src:=replace(orig,$q$case when paid>gross-credit then 'refund'$q$,$q$case when state='approved' and delivery280='queued' then 'queued280' when state='approved' and delivery280='failed' then 'failed280' when state='sent' and delivery280='sent' then 'delivery280' when paid>gross-credit then 'refund'$q$);
 if src=orig then raise exception 'Unexpected work queue baseline';end if;
 execute src;
 fn:='gewerkora_erp.commission_plan_write(uuid,jsonb)'::regprocedure;
 orig:=pg_get_functiondef(fn);
 src:=replace(orig,'gross:=(actual*',$q$if gewerkora_erp.rate190() is null then raise exception 'R280 tax';end if;
 gross:=(actual*$q$);
 if src=orig then raise exception 'Unexpected commission baseline';end if;
 execute src;
 fn:='public.gw_desk220(text,jsonb)'::regprocedure;
 orig:=pg_get_functiondef(fn);
 src:=replace(orig,$q$b.gross-b.credit-b.paid<(x->>'cents')::bigint$q$,$q$(b.gross-b.credit-b.paid<(x->>'cents')::bigint and p->>'excess' is distinct from 'yes')$q$);
 if src=orig then raise exception 'Unexpected reconciliation baseline';end if;
 orig:=src;
 src:=replace(src,$q$'transaction220',r));$q$,$q$'transaction220',r,'posted280',p->>'date','excess',p->>'excess'));$q$);
 if src=orig then raise exception 'Unexpected bank transaction baseline';end if;
 src:=replace(src,'paid,due,dispute,finished is not null locked','paid,due,dispute,delivery280,finished is not null locked');
 -- Acquire job locks before any row locks, also for a split transaction.
 orig:=src;
 src:=replace(src,$q$for x in select value from jsonb_array_elements(p->'items') order by value->>'bill' loop$q$,$q$
 for x in select to_jsonb(t.job::text) from gewerkora_erp.bills100 t where t.actor=a and t.id in (select (v->>'bill')::bigint from jsonb_array_elements(p->'items') v) order by t.job loop
   perform pg_advisory_xact_lock(hashtextextended('finance100:'||(x#>>'{}'),0));
 end loop;
 for x in select value from jsonb_array_elements(p->'items') order by value->>'bill' loop$q$);
 if src=orig then raise exception 'Unexpected reconciliation loop';end if;
 execute src;
 foreach fn in array array['gewerkora_erp.status170(uuid,jsonb,uuid)'::regprocedure,'gewerkora_erp.finance100(uuid,text,bigint,integer,jsonb)'::regprocedure] loop
   orig:=pg_get_functiondef(fn);
   src:=replace(orig,'checked:=coalesce(eligible and t.basis=', $q$checked:=coalesce(eligible and coalesce(t.delivery280,'delivered')='delivered' and not exists(select from gewerkora_erp.bills100 prev where prev.actor=t.actor and prev.job=j and prev.state='cancelled' and prev.paid>0) and t.basis=$q$);
   if src=orig then raise exception 'Unexpected R170 baseline';end if;
   if fn='gewerkora_erp.status170(uuid,jsonb,uuid)'::regprocedure then
     src:=replace(src,$q$'dispute',t.dispute,'due',t.due$q$,$q$'dispute',t.dispute,'delivery280',t.delivery280,'due',t.due$q$);
     src:=replace(src,$q$reason:=case when blocked$q$,$q$reason:=case when t.delivery280='failed' and t.state='approved' then 'Testversand fehlgeschlagen. E-Mail prüfen und erneut vormerken.' when t.delivery280='queued' and t.state='approved' then 'Vorgemerkten Versand simulieren.' when t.delivery280='sent' and t.state='sent' then 'Testzustellung bestätigen.' when blocked$q$);
     execute src;
   end if;
 end loop;
 orig:=src;
 src:=replace(src,$q$'peer',t.actor<>a,'hasReplacement'$q$,$q$'peer',t.actor<>a,
 'rules280',case when own then jsonb_build_object(
   'threshold',gewerkora_erp.rule280(a,'policy')->'threshold',
   'hold',gewerkora_erp.rule280(a,'bill:'||t.id)->>'mode',
   'next',case when t.level<4 then t.due+coalesce((gewerkora_erp.rule280(a,'policy')->'days'->>t.level)::int,(array[1,7,14,30])[t.level+1]) end) end,
 'hasReplacement'$q$);
 if src=orig then raise exception 'Unexpected finance read baseline';end if;
 marker:=$q$if op in ('new','replace') then$q$;
 if strpos(src,marker)=0 then raise exception 'Unexpected finance baseline';end if;
 src:=replace(src,marker,$q$
 declare
   owner280 uuid:=coalesce(t.actor,a); policy280 jsonb; lock280 date; at280 date; due280 date;
   doc280 jsonb; peer280 text; cap280 bigint; amt280 bigint; company280 jsonb;
 begin
   perform pg_advisory_xact_lock(hashtextextended(owner280::text,280));
   policy280:=gewerkora_erp.rule280(owner280,'policy');
   lock280:=(policy280->>'locked')::date;
   if t.finished is not null and t.finished=h and ready and op<>'reopen170' then raise exception 'R280 finished';end if;
   if op='replace' and t.paid>0 then raise exception 'R280 refund';end if;
   if op in ('submit','approve') then
     doc280:=case when op='submit' then p->'doc' else t.doc end;
     at280:=(doc280->>'date')::date;
     select data into company280 from gewerkora_erp.master190 where owner_id=owner280 and kind='company' and coalesce(nullif(data->>'valid','')::date,at280)<=at280 order by rev desc limit 1;
     if coalesce(company280->>'regime','') not in ('small','regular','other') or
       (company280->>'regime'<>'small' and coalesce(company280->>'tax','') not in ('0','7','19')) or
       (company280->>'regime'='small' and (exists(select from jsonb_array_elements(doc280->'lines') l where l->>'tax'<>'0') or doc280->>'notice190' is distinct from 'Steuerbefreiung für Kleinunternehmer gemäß § 19 UStG.'))
       then raise exception 'R280 tax';end if;
     if at280 is null or at280>today then raise exception 'R280 date';end if;
     if at280<=lock280 then raise exception 'R280 locked';end if;
     peer280:=nullif(doc280->>'reviewer','');
     amt280:=case when op='submit' then plan else t.gross end;
     if (policy280->>'threshold')::bigint>0 and amt280>=(policy280->>'threshold')::bigint and (peer280 is null or peer280=owner280::text) then raise exception 'R280 peer';end if;
     if peer280 is not null then
       cap280:=(gewerkora_erp.rule280(owner280,'limit:'||peer280)->>'cap')::bigint;
       if cap280 is not null and amt280>cap280 then raise exception 'R280 cap';end if;
     end if;
   end if;
   if op in ('pay','refund') then
     at280:=coalesce((p->>'posted280')::date,today);
     if at280<=lock280 then raise exception 'R280 locked';end if;
     if at280>today or at280<(t.doc->>'date')::date then raise exception 'R280 date';end if;
     if t.dispute then raise exception 'R280 dispute';end if;
     if op='pay' and coalesce(t.delivery280,'delivered')<>'delivered' then raise exception 'R280 delivery';end if;
     if op='pay' and (p->>'amount')::bigint>t.gross-t.credit-t.paid and p->>'excess' is distinct from 'yes' then raise exception 'R280 excess';end if;
   else p:=p-'posted280';end if;
   if op='remind' then
     due280:=t.due+coalesce((policy280->'days'->>t.level)::int,(array[1,7,14,30])[t.level+1]);
     if coalesce(t.delivery280,'delivered')<>'delivered' or blocked or t.dispute or today<due280
       or gewerkora_erp.rule280(owner280,'bill:'||t.id)->>'mode' in ('pause','rates')
       or exists(select from gewerkora_erp.events100 e where e.bill=t.id and e.op='remind' and (e.at at time zone 'Europe/Berlin')::date=today) then raise exception 'R280 hold';end if;
   end if;
 end;
 $q$||marker);
 orig:=src;
 src:=replace(src,$q$t.state:='sent';p:=p||jsonb_build_object('attachment',t.num);$q$,$q$
 if t.delivery280='queued' then raise exception 'Version changed';end if;
 t.delivery280:='queued';p:=p||jsonb_build_object('attachment',t.num);
 elsif op='dispatch280' and t.state='approved' and t.delivery280='queued' then
 if not eligible or t.gross<>plan then raise exception 'R100 plan';end if;
 t.state:='sent';t.delivery280:='sent';
 elsif op='fail280' and ((t.state='approved' and t.delivery280='queued') or (t.state='sent' and t.delivery280='sent')) then
 if length(trim(coalesce(p->>'reason','')))<3 then raise exception 'R100 reason';end if;
 t.state:='approved';t.delivery280:='failed';
 elsif op='deliver280' and t.state='sent' and t.delivery280='sent' then t.delivery280:='delivered';$q$);
 if src=orig then raise exception 'Unexpected send baseline';end if;
 orig:=src;
 src:=replace(src,'update gewerkora_erp.bills100 set rev=t.rev','update gewerkora_erp.bills100 set delivery280=t.delivery280,rev=t.rev');
 if src=orig then raise exception 'Unexpected update baseline';end if;
 execute src;
end $patch$;
notify pgrst,'reload schema';
