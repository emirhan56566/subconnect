-- R621–640. The existing marketing snapshot stays authoritative. Only internal test effects.
create table gewerkora_erp.contacts640(
 actor uuid not null,ref text not null,person text,email text,phone text,primary key(actor,ref));
create table gewerkora_erp.rules640(
 id uuid primary key default gen_random_uuid(),actor uuid not null,rev int not null,config jsonb not null,
 enabled boolean not null default false,previewed timestamptz,created timestamptz not null default now());
create table gewerkora_erp.actions640(
 id uuid primary key default gen_random_uuid(),rule_id uuid not null references gewerkora_erp.rules640(id),
 actor uuid not null,lead text not null,job uuid,phase text not null,rule_rev int not null,config jsonb not null,
 state text not null check(state in ('open','error','failed','done','obsolete')),task uuid,person uuid,
 tries int not null default 0,level int not null default 0,next_at timestamptz,problem text,created timestamptz not null default now(),
 unique(rule_id,lead,phase));
create index actions640_due on gewerkora_erp.actions640(actor,state,next_at);
create table gewerkora_erp.log640(
 id bigint generated always as identity primary key, actor uuid not null,rule_id uuid,item uuid,lead text,event text not null,detail jsonb not null,at timestamptz not null default clock_timestamp());
create index log640_actor on gewerkora_erp.log640(actor,id);
do $$declare t text;begin
 foreach t in array array['contacts640','rules640','actions640','log640'] loop
  execute format('alter table gewerkora_erp.%I enable row level security',t);
  execute format('create policy no_direct_access on gewerkora_erp.%I for all using(false) with check(false)',t);
  execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated,service_role',t);
 end loop;
end$$;
revoke all on sequence gewerkora_erp.log640_id_seq from public,anon,authenticated,service_role;

create function gewerkora_erp.leads640(a uuid) returns table(code text,job uuid,info jsonb,phase text,since_at timestamptz,score int)
 language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 with candidates as materialized (select id,title,kind,region,sector,created_at from gewerkora_v2.jobs where kind in ('request','sos','direct')), raw as (
  select x, nullif(x->>'job','') linked from jsonb_array_elements(coalesce((select snapshot->'leads' from marketing_versions order by rev desc limit 1),'[]')) x
 ), base as (
  select b.id::text code,b.id job,coalesce(l.x,'{}')||jsonb_build_object('id',coalesce(l.x->>'id',b.id::text),'job',b.id,
   'name',coalesce(nullif(l.x->>'name',''),b.title,'Anfrage'),'date',(b.created_at at time zone 'Europe/Berlin')::date,
   'trade',coalesce(nullif(d.trade,''),b.sector),'region',b.region,'sos',b.kind='sos',
   'ad',coalesce(s.ad::text,l.x->>'ad'),'fixed',s.ad is not null,
   'contact',exists(select from gewerkora_v2.request_contacts c where c.job_id=b.id and
    (nullif(trim(c.contact_email),'') is not null or nullif(trim(c.contact_phone),'') is not null)),
   'ordered',exists(select from case_numbers n where n.job_id=b.id and n.kind='order'),
   'available',open580(b.id)) info,b.created_at started
  from candidates b left join gewerkora_v2.test_request_details d on d.job_id=b.id
  left join marketing_sources s on s.job=b.id left join lateral(select x from raw where linked=b.id::text limit 1)l on true
  where allowed430(a,b.id)
  union all
  select distinct on (x->>'id') x->>'id',null,x||jsonb_build_object('contact',(coalesce(x->>'reachable','')='yes' or exists(select from contacts640 u where u.actor=a and u.ref=x->>'id' and (u.email is not null or u.phone is not null))),'available',true,'sos',false,'ordered',false,'fixed',false),
   case when x->>'date' ~ '^\d{4}-\d\d-\d\d$' then (x->>'date')::date::timestamp at time zone 'Europe/Berlin' else now() end
  from raw where linked is null and nullif(x->>'id','') is not null
   and not exists(select from candidates z where z.id::text=x->>'id')
 ), stage as (
  select b.*,case when info->>'status'='Verloren' then 'Verloren'
   when info->>'ordered'='true' or info->>'status'='Gewonnen' then 'Gewonnen'
   when info->>'status'=info->>'base640' and info->>'phase640' in ('Neu','Prüfung','Kontakt','Qualifiziert','Angebot','Verhandlung','Rückgewinnung') then info->>'phase640'
   when info->>'status'='Qualifiziert' then 'Qualifiziert' else 'Neu' end p from base b
 )
 select code,job,info,p,coalesce((info->>'changed640')::timestamptz,started),
   (case when info->>'contact'='true' then 25 else 0 end+
    case when nullif(trim(info->>'trade'),'') is not null then 15 else 0 end+
    case when nullif(trim(info->>'region'),'') is not null then 10 else 0 end+
    case when info->>'need'='yes' then 20 else 0 end+
    case when info->>'budgetOk'='yes' then 15 else 0 end+
    case when info->>'timing'='yes' or info->>'sos'='true' then 15 else 0 end)::int
 from stage
$$;

create function gewerkora_erp.save640(a uuid,s jsonb,v bigint) returns void language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
begin
 if v is distinct from (select max(rev) from marketing_versions) then raise exception 'R640 stale';end if;
 if s is null or length(s::text)>1500000 then raise exception 'R640 size';end if;
 insert into marketing_versions(rev,snapshot,actor) values(v+1,s,a);
end$$;
create function gewerkora_erp.move640(a uuid,l jsonb,target text,patch jsonb) returns void language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare s jsonb;v bigint;next_row jsonb;coarse text;idx int;
begin
 select snapshot,rev into strict s,v from marketing_versions order by rev desc limit 1;
 if v=0 then raise exception 'R640 setup';end if;
 coarse:=case when target in ('Gewonnen','Verloren') then target when target in ('Qualifiziert','Angebot','Verhandlung') then 'Qualifiziert' else 'Neu' end;
 next_row:=((l->'info')-'ordered'-'contact'-'available'-'sos'-'fixed')||patch||
  jsonb_build_object('status',coarse,'base640',coarse,'phase640',target,'changed640',
   case when target=l->>'phase' then (l->>'since_at')::timestamptz else now() end);
 select (n-1)::int into idx from jsonb_array_elements(s->'leads') with ordinality r(x,n) where x->>'id'=next_row->>'id' limit 1;
 if idx is not null then s:=jsonb_set(s,array['leads',idx::text],next_row);
 else s:=jsonb_set(s,'{leads}',(s->'leads')||jsonb_build_array(next_row));end if;
 perform save640(a,s,v);
end$$;

create function gewerkora_erp.test640(l jsonb,c jsonb) returns boolean language plpgsql stable set search_path=pg_catalog,gewerkora_erp as $$
declare g jsonb;f jsonb;ok boolean;hit boolean;result boolean:=(c->>'joiner'='all');v text;
begin
 if l is null or l#>>'{info,available}' is distinct from 'true' or l->>'phase'<>c->>'phase' then return false;end if;
 for g in select * from jsonb_array_elements(c->'groups') loop
  ok:=g->>'mode'='all';
  for f in select * from jsonb_array_elements(g->'terms') loop
   v:=f->>'value';
   hit:=case f->>'field'
    when 'score' then (l->>'score')::int>=v::int
    when 'below' then (l->>'score')::int<v::int
    when 'region' then lower(l#>>'{info,region}')=lower(v)
    when 'trade' then lower(l#>>'{info,trade}')=lower(v)
    when 'contact' then l#>>'{info,contact}'=v
    when 'sos' then l#>>'{info,sos}'=v
    when 'ad' then l#>>'{info,ad}'=v
    when 'follow' then nullif(l#>>'{info,follow}','')::date<=(now() at time zone 'Europe/Berlin')::date
    when 'linked' then (l->>'job' is not null)=v::boolean
    else false end;
   if g->>'mode'='all' then ok:=ok and coalesce(hit,false);else ok:=ok or coalesce(hit,false);end if;
  end loop;
  if c->>'joiner'='all' then result:=result and ok;else result:=result or ok;end if;
 end loop;
 return result;
end$$;
create function gewerkora_erp.check640(c jsonb) returns void language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare g jsonb;f jsonb;v text;
begin
 if coalesce(length(trim(c->>'name')),0) not between 3 and 90 or octet_length(c::text)>7000
  or coalesce(c->>'phase','') not in ('Neu','Prüfung','Kontakt','Qualifiziert','Angebot','Verhandlung','Rückgewinnung','Verloren')
  or coalesce(c->>'joiner','') not in ('all','any')
  or jsonb_typeof(c->'groups') is distinct from 'array' or jsonb_array_length(c->'groups') not between 1 and 4
  or coalesce(c->>'effect','') not in ('task','advance','notice')
  or (c->>'effect'='advance' and c->>'phase' not in ('Neu','Prüfung'))
  or coalesce((c->>'delay')::int,-1) not between 0 and 8760
  or coalesce((c->>'days')::int,-1) not between 0 and 90
  or coalesce((c->>'escalate')::int,-1) not between 1 and 720
  or coalesce((c->>'step')::int,-1) not between 1 and 35
  or coalesce((c->>'minutes')::int,-1) not between 1 and 480
  or coalesce((c->>'limit')::int,-1) not between 1 and 100 then raise exception 'R640 rule';end if;
 for g in select * from jsonb_array_elements(c->'groups') loop
  if coalesce(g->>'mode','') not in ('all','any') or jsonb_typeof(g->'terms') is distinct from 'array'
   or jsonb_array_length(g->'terms') not between 1 and 5 then raise exception 'R640 rule';end if;
  for f in select * from jsonb_array_elements(g->'terms') loop
   v:=coalesce(trim(f->>'value'),'');
   if coalesce(f->>'field','') not in ('score','below','contact','sos','region','trade','linked','follow','ad')
    or length(v) not between 1 and 120 or (f->>'field' in ('contact','sos','linked') and v not in ('true','false'))
    or (f->>'field' in ('score','below') and (v!~'^[0-9]{1,3}$' or v::int>100)) then raise exception 'R640 rule';end if;
  end loop;
 end loop;
end$$;

create function gewerkora_erp.tick640(manual_run boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=owner350();dt date:=(now() at time zone 'Europe/Berlin')::date;r rules640;x actions640;l jsonb;c jsonb;
 n int:=0;err int:=0;raised int:=0;quota int;due620 date;u uuid;tid uuid;target text;why text;state640 text;item_id uuid;st text;
begin
 if a is null and not manual_run then return jsonb_build_object('blocked',true);end if;
 if a is null or (manual_run and auth.uid() is distinct from a) then raise exception 'R640 session' using errcode='42501';end if;
 perform pg_advisory_xact_lock(hashtextextended('gewerkora:workflow350',0));
 if (select stopped from switch350 where singleton) is not false then return jsonb_build_object('blocked',true);end if;
 perform pg_advisory_xact_lock(hashtextextended('gw640',0));
 if not manual_run and not exists(select from rules640 where actor=a and enabled) then return jsonb_build_object('processed',0);end if;
 perform pg_advisory_xact_lock(64182024);
 perform pg_advisory_xact_lock(hashtextextended('gewerkora:network580',0));
 begin
  for x in select z.* from actions640 z join rules640 h on h.id=z.rule_id where z.actor=a and h.enabled and z.state='open' loop
   st:=null;
   if x.task is not null then select w.state into st from work580 w where w.id=x.task order by w.rev desc limit 1;end if;
   if st in ('done','cancelled') or (x.job is not null and open580(x.job) is not true) then
    update actions640 set state='done',next_at=null where id=x.id;
    insert into log640(actor,rule_id,item,lead,event,detail) values(a,x.rule_id,x.id,x.lead,'resolved',jsonb_build_object('reason',coalesce(st,'closed')));
   elsif x.next_at<=now() and x.level<2 then
    update actions640 set level=level+1,next_at=case when level=0 then now()+make_interval(hours=>(x.config->>'escalate')::int) end where id=x.id;
    insert into log640(actor,rule_id,item,lead,event,detail) values(a,x.rule_id,x.id,x.lead,'escalated',jsonb_build_object('level',x.level+1));
    raised:=raised+1;
   end if;
  end loop;
  for r in select * from rules640 where actor=a and enabled order by created,id loop
   c:=r.config;
   select greatest(0,(c->>'limit')::int-count(*)) into quota from actions640 z where z.rule_id=r.id and (z.created at time zone 'Europe/Berlin')::date=dt;
   for l in select to_jsonb(b) from leads640(a) b where test640(to_jsonb(b),c)
     and b.since_at+make_interval(hours=>(c->>'delay')::int)<=now()
     and not exists(select from actions640 z where z.rule_id=r.id and z.lead=b.code and z.phase=b.phase)
     order by b.score desc,b.since_at,b.code limit quota loop
    insert into actions640(rule_id,actor,lead,job,phase,config,rule_rev,state,next_at)
     values(r.id,a,l->>'code',(l->>'job')::uuid,l->>'phase',c,r.rev,'error',now()) returning id into item_id;
    insert into log640(actor,rule_id,item,lead,event,detail) values(a,r.id,item_id,l->>'code','queued',jsonb_build_object('rev',r.rev,'score',l->'score','phase',l->>'phase'));
   end loop;
   for x in select * from actions640 z where z.rule_id=r.id and z.state='error' and z.next_at<=now() order by z.created,z.id limit 100 loop
    select to_jsonb(b) into l from leads640(a) b where b.code=x.lead;
    if x.config<>c or l is null or test640(l,c) is not true or l->>'phase'<>x.phase or
     (l->>'since_at')::timestamptz+make_interval(hours=>(c->>'delay')::int)>now() then
     update actions640 set state='obsolete',next_at=null where id=x.id;
     insert into log640(actor,rule_id,item,lead,event,detail) values(a,r.id,x.id,x.lead,'obsolete','{}');
     continue;
    end if;
    u:=null;tid:=null;target:=null;why:=null;state640:='open';
    begin
     if x.job is not null and ((process_state(x.job)->>'closed')::boolean or open580(x.job) is not true) then raise exception 'R640 closed';end if;
     if c->>'effect'='task' then
      if x.job is null then raise exception 'R640 link';end if;
      due620:=dt+(c->>'days')::int;
      select s.user_id into u from gewerkora_v2.staff_members s
       where s.active and (nullif(c->>'person','') is null or s.user_id=nullif(c->>'person','')::uuid)
        and allow580(s.user_id,x.job,(c->>'step')::int) and not away580(s.user_id,due620)
       order by (select coalesce(sum(w.minutes),0) from (select distinct on(id) * from work580 order by id,rev desc) w
        where w.person=s.user_id and w.state='open' and w.due=due620),s.user_id limit 1;
      if u is null then raise exception 'R640 staff';end if;
      tid:=gen_random_uuid();
      insert into work580(id,rev,person,job,step,title,due,minutes,state,actor)
       values(tid,1,u,x.job,(c->>'step')::int,'Vertrieb · '||(c->>'name'),due620,(c->>'minutes')::int,'open',a);
     elsif c->>'effect'='advance' then
      target:=case when x.phase='Neu' then 'Prüfung' else 'Qualifiziert' end;
      perform move640(a,l,target,'{}');state640:='done';
     end if;
     update actions640 set state=state640,task=tid,person=u,tries=tries+1,problem=null,
      next_at=case when state640='open' then (case when tid is null then now() else (due620+1)::timestamp at time zone 'Europe/Berlin' end)+make_interval(hours=>(c->>'escalate')::int) end where id=x.id;
     insert into log640(actor,rule_id,item,lead,event,detail) values(a,r.id,x.id,x.lead,'applied',
      jsonb_build_object('rev',r.rev,'try',x.tries+1,'task',tid,'person',u,'target',target,'effect',c->>'effect'));
     n:=n+1;
    exception when others then
     why:=case when sqlerrm in ('R640 link','R640 staff','R640 setup','R640 size','R640 closed') then sqlerrm else sqlstate end;
     update actions640 set tries=tries+1,problem=why,state=case when tries>=2 then 'failed' else 'error' end,
      next_at=case when tries<2 then now()+make_interval(mins=>case when tries=0 then 10 else 30 end) end where id=x.id;
     insert into log640(actor,rule_id,item,lead,event,detail) values(a,r.id,x.id,x.lead,'error',jsonb_build_object('reason',why,'try',x.tries+1));
     err:=err+1;
    end;
   end loop;
  end loop;
  insert into log640(actor,event,detail) values(a,'run',jsonb_build_object('manual',manual_run,'processed',n,'errors',err,'escalated',raised));
  return jsonb_build_object('processed',n,'errors',err,'escalated',raised);
 exception when others then
  insert into log640(actor,event,detail) values(a,'abort',jsonb_build_object('code',sqlstate));
  return jsonb_build_object('failed',true);
 end;
end$$;

create function gewerkora_erp.growth640(op text,p jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=auth.uid();dt date:=(now() at time zone 'Europe/Berlin')::date;s jsonb;v bigint;l jsonb;c jsonb:=p->'config';result jsonb;
 r rules640;x actions640;key640 text:=nullif(p->>'code','');rid uuid:=(p->>'rule')::uuid;target text:=p->>'phase';
 title640 text:=btrim(p->>'name');ad640 text:=nullif(p->>'ad','');amount640 bigint:=(p->>'cents')::bigint;idx int;row640 jsonb;
 mon text:=p->>'month';term640 text:=btrim(p->>'note');patch jsonb;at640 date:=nullif(p->>'date','')::date;
begin
 if a is null or a is distinct from owner350() or jsonb_typeof(p) is distinct from 'object' or length(p::text)>100000 then raise exception 'R640 session' using errcode='42501';end if;
 perform gewerkora_admin_security.require_lease();
 if op='run' and p->>'confirm'='yes' then return tick640(true);end if;
 perform pg_advisory_xact_lock(hashtextextended('gw640',0));
 perform pg_advisory_xact_lock(64182024);
 select snapshot,rev into strict s,v from marketing_versions order by rev desc limit 1;
 if op='board' then
  return jsonb_build_object('day',dt,'rev',v,'board',jsonb_build_object('ads',s->'ads','plans',s->'plans','channels',s->'channels','costs',s->'costs','config',s->'config','budgets',s->'budgets640'),
   'leads',(select coalesce(jsonb_agg(to_jsonb(b) order by b.score desc,b.code),'[]') from leads640(a) b),
   'rules',(select coalesce(jsonb_agg(to_jsonb(h) order by h.created desc),'[]') from rules640 h where h.actor=a),
   'items',(select coalesce(jsonb_agg(to_jsonb(z) order by z.level desc,z.created desc),'[]') from actions640 z where z.actor=a and z.state in ('open','error','failed')),
   'people',(select coalesce(jsonb_agg(jsonb_build_object('id',m.user_id,'name',m.display_name) order by m.display_name),'[]') from gewerkora_v2.staff_members m where m.active and ready390(m.user_id)),
   'stopped',(select stopped from switch350 where singleton),'scheduler',exists(select from cron.job where jobname='gw-erp-growth640' and active));
 elsif op='contact' then
  select to_jsonb(b) into strict l from leads640(a) b where b.code=key640;
  if l->>'job' is not null then
   select jsonb_build_object('person',m.contact_name,'email',m.contact_email,'phone',m.contact_phone) into result from gewerkora_v2.request_contacts m where m.job_id=(l->>'job')::uuid limit 1;
  else
   select jsonb_build_object('person',m.person,'email',m.email,'phone',m.phone) into result from contacts640 m where m.actor=a and m.ref=l#>>'{info,id}';
  end if;
  return coalesce(result,'{}');
 elsif op='log' then
  return jsonb_build_object('rows',(select coalesce(jsonb_agg(to_jsonb(z) order by z.id::bigint desc),'[]') from (
   select g.id::text,g.rule_id,g.item,g.lead,g.event,g.detail,g.at from log640 g where g.actor=a and (rid is null or g.rule_id=rid)
    and (key640 is null or g.lead=key640) and (p->>'before' is null or g.id<(p->>'before')::bigint) order by g.id desc limit 100) z));
 end if;
 if p->>'confirm' is distinct from 'yes' then raise exception 'R640 confirm';end if;
 if op in ('lead','campaign','budget','cost') then
  if v=0 then raise exception 'R640 setup';end if;
  if (p->>'rev')::bigint is distinct from v then raise exception 'R640 stale';end if;
  perform gewerkora_admin_security.require_fresh();
  if ad640 is not null and not exists(select from jsonb_array_elements(s->'ads') z where z->>'id'=ad640) then raise exception 'R640 source';end if;
  if op='lead' then
   if key640 is null then
    key640:=gen_random_uuid()::text;
    l:=jsonb_build_object('code',key640,'phase','', 'info',jsonb_build_object('id',key640,'date',dt));
   else
    select to_jsonb(b) into strict l from leads640(a) b where b.code=key640;
    if l#>>'{info,available}' is distinct from 'true' or (l#>>'{info,fixed}'='true' and ad640 is distinct from l#>>'{info,ad}') then raise exception 'R640 source';end if;
   end if;
   if coalesce(length(title640),0) not between 2 and 150 or coalesce(target,'') not in ('Neu','Prüfung','Kontakt','Qualifiziert','Angebot','Verhandlung','Rückgewinnung','Gewonnen','Verloren')
    or l#>>'{info,ordered}'='true' and target not in ('Gewonnen','Verloren')
    or coalesce(length(term640),0)>1000 or coalesce(amount640,-1) not between 0 and 99999999999
    or (target='Rückgewinnung' and nullif(p->>'follow','')::date<dt) or length(p->>'trade')>100 or length(p->>'region')>100 or coalesce(length(p->>'loss'),0)>150
    or (target='Verloren' and coalesce(length(trim(p->>'loss')),0)<3)
    or (target='Rückgewinnung' and nullif(p->>'follow','') is null)
    or nullif(p->>'follow','')::date>dt+1095 then raise exception 'R640 lead';end if;
   if l->>'job' is null and p ? 'person' then
    if length(p->>'person')>150 or length(p->>'phone')>60 or length(p->>'email')>254 or
     (nullif(trim(p->>'email'),'') is not null and trim(p->>'email') !~ '^[^[:space:]<>@]+@[^[:space:]<>@]+[.][^[:space:]<>@]+$')
     then raise exception 'R640 contact';end if;
    insert into contacts640(actor,ref,person,email,phone) values(a,l#>>'{info,id}',nullif(trim(p->>'person'),''),nullif(lower(trim(p->>'email')),''),nullif(trim(p->>'phone'),''))
     on conflict(actor,ref) do update set person=excluded.person,email=excluded.email,phone=excluded.phone;
   end if;
   patch:=jsonb_build_object('name',title640,'ad',ad640,'region',p->>'region','trade',p->>'trade','reachable',p->>'reachable','need',p->>'need',
     'budgetOk',p->>'budgetOk','timing',p->>'timing','potential640',amount640,'follow',p->>'follow','note640',term640,
     'loss',case when target='Verloren' then p->>'loss' else l#>>'{info,loss}' end,'recover',p->>'recover');
   perform move640(a,l,target,patch);
   insert into log640(actor,lead,event,detail) values(a,key640,'lead',jsonb_build_object('before',l->>'phase','after',target,'rev',v+1,'note',term640,'loss',patch->>'loss'));
   return jsonb_build_object('code',key640);
  elsif op='campaign' then
   if coalesce(length(title640),0) not between 3 and 120 or coalesce(p->>'state','') not in ('Entwurf','Geplant','Pausiert','Archiviert')
    or at640 is null or nullif(p->>'end','')::date<at640 or not exists(select from jsonb_array_elements(s->'channels') z where z->>'id'=p->>'channel')
    or coalesce(length(p->>'target'),0)>200 then raise exception 'R640 campaign';end if;
   if ad640 is null then
    ad640:=gen_random_uuid()::text;
    s:=jsonb_set(s,'{plans}',coalesce(s->'plans','[]')||jsonb_build_array(jsonb_build_object('id',ad640,'name',title640,'start',at640,'end',p->>'end','target',p->>'target')));
    row640:=jsonb_build_object('id',ad640,'plan',ad640);
   else
    select z,(n-1)::int into strict row640,idx from jsonb_array_elements(s->'ads') with ordinality t(z,n) where z->>'id'=ad640;
    if row640->>'status' in ('Online','Freigegeben') then raise exception 'R640 source';end if;
   end if;
   row640:=row640||jsonb_build_object('name',title640,'channel',p->>'channel','start',at640,'end',p->>'end','target',p->>'target','status',p->>'state');
   if idx is null then s:=jsonb_set(s,'{ads}',s->'ads'||jsonb_build_array(row640));
   else
    s:=jsonb_set(s,array['ads',idx::text],row640);
    if row640->>'plan'=ad640 then
     s:=jsonb_set(s,'{plans}',(select jsonb_agg(case when z->>'id'=ad640 then z||jsonb_build_object('name',title640,'start',at640,'end',p->>'end','target',p->>'target') else z end order by n) from jsonb_array_elements(s->'plans') with ordinality t(z,n)));
    end if;
   end if;
  elsif op='cost' then
   if ad640 is null or at640 is null or at640>dt or coalesce(amount640,0) not between 1 and 9999999999 or coalesce(length(term640),0) not between 2 and 100
    or exists(select from jsonb_array_elements(s->'costs') z where z->>'ad'=ad640 and z->>'date'=at640::text and lower(trim(z->>'bill'))=lower(term640)) then raise exception 'R640 cost';end if;
   s:=jsonb_set(s,'{costs}',coalesce(s->'costs','[]')||jsonb_build_array(jsonb_build_object('id',gen_random_uuid(),'name','Kosten · '||term640,'ad',ad640,'date',at640,'bill',term640,'amount',amount640/100.0)));
  else
   if coalesce(mon,'')!~'^[0-9]{4}-(0[1-9]|1[0-2])$' or coalesce(amount640,-1) not between 0 and 9999999999 or coalesce((p->>'reserve')::bigint,-1) not between 0 and amount640
    or jsonb_typeof(p->'parts') is distinct from 'object' or exists(select from jsonb_each_text(p->'parts') e where e.value is null or e.value!~'^[0-9]{1,10}$' or not exists(select from jsonb_array_elements(s->'ads') z where z->>'id'=e.key))
    or coalesce((select sum(value::bigint) from jsonb_each_text(p->'parts')),0)+(p->>'reserve')::bigint>amount640 then raise exception 'R640 budget';end if;
   s:=jsonb_set(s,'{budgets640}',coalesce(s->'budgets640','{}')||jsonb_build_object(mon,jsonb_build_object('budget',amount640,'reserve',(p->>'reserve')::bigint,'parts',p->'parts')));
  end if;
  perform save640(a,s,v);
  insert into log640(actor,event,detail) values(a,op,jsonb_build_object('ad',ad640,'rev',v+1,'month',mon,'cents',amount640));
  return jsonb_build_object('saved',true);
 end if;
 if rid is not null then
  select * into strict r from rules640 h where h.actor=a and h.id=rid for update;
  if r.rev is distinct from (p->>'rev')::int then raise exception 'R640 stale';end if;
 end if;
 if op='simulate' then
  perform check640(c);
  if rid is null then
   insert into rules640(actor,rev,config,previewed) values(a,1,c,now()) returning * into r;
  else
   update rules640 set config=c,enabled=false,rev=rev+1,previewed=now() where id=rid returning * into r;
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('code',z.code,'score',z.score,'due',z.since_at+make_interval(hours=>(c->>'delay')::int),
   'seen',exists(select from actions640 t where t.rule_id=r.id and t.lead=z.code and t.phase=z.phase),
   'eligible',case when c->>'effect'='task' then exists(select from gewerkora_v2.staff_members m where m.active and
     (nullif(c->>'person','') is null or m.user_id=nullif(c->>'person','')::uuid) and allow580(m.user_id,z.job,(c->>'step')::int)
     and not away580(m.user_id,dt+(c->>'days')::int)) else true end) order by z.score desc,z.code),'[]')
   into result from leads640(a) z where test640(to_jsonb(z),c);
  insert into log640(actor,rule_id,event,detail) values(a,r.id,'simulation',jsonb_build_object('rev',r.rev,'config',c,'hits',result));
  return jsonb_build_object('rule',r.id,'rev',r.rev,'hits',result);
 elsif op in ('enable','pause') and rid is not null then
  if op='enable' then
   perform gewerkora_admin_security.require_fresh();
   if r.enabled or r.previewed is null or r.previewed<now()-interval '24 hours' or v=0 or (select stopped from switch350 where singleton) is not false then raise exception 'R640 simulate';end if;
  end if;
  update rules640 set enabled=(op='enable'),rev=rev+1,previewed=null where id=rid;
  insert into log640(actor,rule_id,event,detail) values(a,r.id,op,jsonb_build_object('rev',r.rev+1));
 elsif op in ('retry','resolve') then
  select * into strict x from actions640 z where z.id=(p->>'item')::uuid and z.actor=a for update;
  if x.state is distinct from p->>'state' or x.tries is distinct from (p->>'tries')::int or coalesce(length(term640),0) not between 3 and 500 then raise exception 'R640 stale';end if;
  if op='retry' then
   if x.state not in ('failed','error') or not exists(select from rules640 h where h.id=x.rule_id and h.enabled and h.config=x.config) then raise exception 'R640 retry';end if;
   update actions640 set state='error',next_at=now() where id=x.id;
  else
   if x.state not in ('failed','error','open') then raise exception 'R640 stale';end if;
   update actions640 set state='done',next_at=null where id=x.id;
  end if;
  insert into log640(actor,rule_id,item,lead,event,detail) values(a,x.rule_id,x.id,x.lead,op,jsonb_build_object('note',term640));
 else raise exception 'R640 input';end if;
 return jsonb_build_object('saved',true);
end$$;
create function public.gw_growth640(op text,p jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $$ select gewerkora_erp.growth640(op,p) $$;
revoke all on function gewerkora_erp.leads640(uuid),gewerkora_erp.move640(uuid,jsonb,text,jsonb),gewerkora_erp.save640(uuid,jsonb,bigint),gewerkora_erp.check640(jsonb),gewerkora_erp.test640(jsonb,jsonb),gewerkora_erp.tick640(boolean),gewerkora_erp.growth640(text,jsonb),public.gw_growth640(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.growth640(text,jsonb),public.gw_growth640(text,jsonb) to authenticated;
notify pgrst,'reload schema';
-- Scheduler
do $$begin
 if exists(select from cron.job where jobname='gw-erp-growth640') then raise exception 'Schedule already exists';end if;
 perform cron.schedule('gw-erp-growth640','*/10 * * * *','select gewerkora_erp.tick640(false)');
end$$;
