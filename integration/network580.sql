-- R561–580. Additional data stays in the internal schema. No grants to individual accounts.
create table gewerkora_erp.special580(
 partner uuid not null references gewerkora_erp.partner_master(id), rev integer not null,
 trades text[] not null, skills text not null, lat numeric,lon numeric,km integer not null,
 actor uuid not null, saved timestamptz not null default now(),primary key(partner,rev));
create table gewerkora_erp.work580(
 id uuid not null,rev int not null,person uuid not null,job uuid not null references gewerkora_v2.jobs(id),
 step int not null check(step between 1 and 35),title text not null,due date not null,
 minutes int not null check(minutes between 1 and 1440),state text not null check(state in ('open','done','cancelled')),
 actor uuid not null,saved timestamptz not null default now(),primary key(id,rev));
create index work580_person on gewerkora_erp.work580(person,due);
alter table gewerkora_erp.special580 enable row level security;
alter table gewerkora_erp.work580 enable row level security;
revoke all on gewerkora_erp.special580,gewerkora_erp.work580 from public,anon,authenticated,service_role;

create function gewerkora_erp.open580(j uuid) returns boolean language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select exists(select from gewerkora_v2.jobs b where b.id=j and b.kind in ('request','direct','sos')
 and b.status not in ('rejected','expired','cancelled') and not is_pilot_case(j)
 and not exists(select from case_list_disposition where job_id=j and state<>'active')
 and not exists(select from bills100 where job=j and finished is not null))
$$;
create function gewerkora_erp.away580(u uuid,day date) returns boolean language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select exists(select from hr_requests r where r.staff_id=u and r.kind in ('leave','absence') and day between r.start_on and r.end_on
 and (select state from hr_decisions d where d.request_id=r.id order by d.id desc limit 1)='approved')
$$;
create function gewerkora_erp.allow580(u uuid,j uuid,n int) returns boolean language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select coalesce(n between 1 and 35 and ready390(u) and open580(j)
 and access26(u,j,n,phase390(n)) in ('direct','submit','approve')
 and exists(select from team26 t where t.uid=u and (n not between 27 and 30 or t.cfg->>'finance28'='true' and access26(u,j,n,9)='direct')
 and (n<>32 or access26(u,j,n,10)='direct') and (access26(u,j,n,phase390(n))<>'approve' or t.cfg->>'leader'='true')),false)
$$;

create function gewerkora_erp.network580(op text,p jsonb) returns jsonb language plpgsql security definer
 set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=auth.uid(); boss uuid:=owner350(); own boolean:=coalesce(a=boss,false);
 dt date:=(now() at time zone 'Europe/Berlin')::date; monday date:=dt-extract(isodow from dt)::int+1;
 pid uuid;u uuid;j uuid;n int;v int;tid uuid;due_day date;mins int;labels text[];x numeric;y numeric;rad int;w work580;answer jsonb;
begin
 if a is null or boss is null or op is null or jsonb_typeof(p) is distinct from 'object' or length(p::text)>5500 then raise exception 'R580 session' using errcode='42501';end if;
 if own then perform gewerkora_admin_security.require_lease();
 elsif op not in ('roster','complete') or staff_actor() is distinct from a
 or not exists(select from team26 t where t.uid=a and t.cfg->>'enabled'='true')
 then raise exception 'R580 owner' using errcode='42501';end if;
 if op in ('special','plan','complete','cancel') then
  if p->>'confirm' is distinct from 'yes' then raise exception 'R580 confirm';end if;
  perform pg_advisory_xact_lock(hashtextextended('gewerkora:network580',0));
 end if;
 if op in ('special','timeline') then
  pid:=(p->>'partner')::uuid;
  if not exists(select from partner_master where id=pid) then raise exception 'R580 partner';end if;
 end if;
 if op='special' then
  select coalesce(max(rev),0) into v from special580 where partner=pid;
  if v is distinct from (p->>'rev')::int then raise exception 'R580 changed' using errcode='40001';end if;
  labels:=array(select distinct trim(value) from jsonb_array_elements_text(p->'trades') order by 1);
  x:=nullif(p->>'lat','')::numeric;y:=nullif(p->>'lon','')::numeric;rad:=(p->>'km')::int;
  if cardinality(labels) not between 1 and 18 or exists(select from unnest(labels) t where t is null or length(t) not between 2 and 120)
  or length(coalesce(p->>'skills',''))>500 or (x is null)<>(y is null) or abs(x)>90 or abs(y)>180
  or rad is null or rad not between 1 and 1500 then raise exception 'R580 profile';end if;
  insert into special580(partner,rev,trades,skills,lat,lon,km,actor)
   values(pid,v+1,labels,trim(coalesce(p->>'skills','')),x,y,rad,a);
  return jsonb_build_object('saved',true,'rev',v+1);
 elsif op='firms' then
  return jsonb_build_object('today',dt,'jobs',(select coalesce(jsonb_agg(to_jsonb(k) order by title),'[]') from (
   select b.id,b.title,b.lat,b.lon,b.region,coalesce(nullif(t.trade,''),b.sector) trade from gewerkora_v2.jobs b
   left join gewerkora_v2.test_request_details t on t.job_id=b.id where b.kind in ('direct','request','sos') and open580(b.id))k),
   'rows',(select coalesce(jsonb_agg(to_jsonb(q) order by q.name,q.id),'[]') from (
    select m.id,m.name,m.website,d.trade,d.region,d.slots,d.valid,d.verified,d.blocked,hold55(m.id) held,
    s.rev,s.skills,s.trades,s.lat,s.lon,s.km,
    (select jsonb_agg(jsonb_build_object('kind',e.kind,'rev',e.rev,'data',e.data)) from current390 e
     where e.kind in ('capacity','score','check','alias') and (e.ref=m.id::text or e.ref like m.id::text||'/%')) entries,
    (select jsonb_agg(z.payload||jsonb_build_object('entry_id',z.entry_id,'expected',z.id::text)) from
     (select distinct on(entry_id) entry_id,id,payload from partner_master_entries where master_id=m.id and kind='certificate' order by entry_id,id desc) z) certs,
    (select jsonb_build_object('total',count(*),'answered',count(i.answered),
     'due',count(*) filter(where l.deadline<dt or i.answered is not null),
     'onTime',count(*) filter(where (i.answered at time zone 'Europe/Berlin')::date<=l.deadline),
     'hours',round(avg(extract(epoch from i.answered-l.created)/3600) filter(where i.answered>=l.created),1))
     from invites55 i join lots55 l on l.id=i.lot where i.partner=m.id and l.cancelled is null and not is_pilot_case(l.job)) response,
    (select jsonb_agg(f.rating) from flow161 f where f.taken=m.id and f.rating is not null and not is_pilot_case(f.job)) stars,
    (select jsonb_agg(z.payload->'score') from (select distinct on(entry_id) payload from partner_master_entries
     where master_id=m.id and kind='rating' and not is_pilot_case(job_id) order by entry_id,id desc) z) grades,
    (select jsonb_agg(distinct l.job_id) from partner_master_links l where l.master_id=m.id and not is_pilot_case(l.job_id)) links
    from partner_master m left join directory55 d on d.partner=m.id
    left join lateral(select * from special580 where partner=m.id order by rev desc limit 1)s on true)q));
 elsif op='timeline' then
  with family as (select pid id union select ref::uuid from current390 where kind='alias' and data->>'canonical'=pid::text),
  bound as (select * from partner_master_links where master_id in (select id from family)),
  events(at_time,job,kind,detail) as (
   select created_at,null::uuid,'Betrieb angelegt',name from partner_master where id in (select id from family)
   union all select saved,null,'Profil',array_to_string(trades,', ')||' · '||skills from special580 where partner in (select id from family)
   union all select created_at,job_id,'Akte verknüpft','' from bound
   union all select created_at,job_id,kind,concat_ws(' · ',payload->>'name',payload->>'score',payload->>'note',payload->>'status') from partner_master_entries where master_id in (select id from family)
   union all select c.created_at,c.job_id,'Kontakt',c.channel||' · '||c.content from process_contact_records c join bound b using(job_id,candidate_id)
   union all select c.created_at,c.job_id,c.kind,concat_ws(' · ',c.payload->>'status',c.payload->>'note',c.payload->>'subject',c.payload->>'summary',c.payload->>'body',c.payload->>'due') from candidate_case_events c join bound b using(job_id,candidate_id)
   union all select c.created_at,c.job_id,'Angebot',c.reference||' · '||c.description from received_offers c join bound b using(job_id,candidate_id)
   union all select c.checked_at,b.job_id,'Qualifikation und Kapazität',concat_ws(' · ',c.qualification,c.evidence,c.capacity,c.capacity_note)
    from gewerkora_v2.candidate_checks c join bound b using(candidate_id)
   union all select f.created_at,f.job_id,'Dokument',concat_ws(' · ',f.category,f.filename)
    from case_file_archive f join bound b using(job_id,candidate_id)
   union all select e.created_at,e.job_id,'Dokumentverlauf',concat_ws(' · ',e.kind,e.note)
    from case_file_events e join case_file_archive f on f.id=e.file_id and f.job_id=e.job_id
    join bound b on b.candidate_id=f.candidate_id and b.job_id=f.job_id
   union all select l.created,l.job,'Ausschreibung',l.title from invites55 i join lots55 l on l.id=i.lot where i.partner in (select id from family)
   union all select i.answered,l.job,'Antwort',i.state from invites55 i join lots55 l on l.id=i.lot where i.partner in (select id from family) and i.answered is not null
   union all select e.at_time,nullif(e.data->>'job','')::uuid,e.kind,concat_ws(' · ',e.data->>'state',e.data->>'day',e.data->>'score',e.data->>'note')
    from ops390 e join family f on split_part(e.ref,'/',1)=f.id::text where e.kind in ('score','capacity','check','alias')
   union all select coalesce(accepted,started),job,'Vermittlung',case when rating is null then 'Übernahme' else rating||' / 5' end from flow161 where taken in (select id from family)
  )
  select jsonb_build_object('rows',coalesce(jsonb_agg(jsonb_build_object('at',e.at_time,'job',e.job,'case',b.title,'kind',e.kind,'detail',e.detail)
   order by e.at_time desc,e.kind),'[]')) into answer from events e left join gewerkora_v2.jobs b on b.id=e.job where e.job is null or not is_pilot_case(e.job);
  return answer;
 elsif op='roster' then
  return jsonb_build_object('today',dt,'monday',monday,'owner',own,
   'jobs',case when own then (select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title) order by title),'[]') from gewerkora_v2.jobs where kind in ('direct','sos','request') and open580(id)) else '[]'::jsonb end,
   'people',(select coalesce(jsonb_agg(to_jsonb(q) order by q.name),'[]') from (
   select m.user_id uid,m.display_name name,m.active,m.role account,t.cfg->>'role' position,t.cfg->>'team' team,t.cfg->>'department' scope_department,
    t.cfg->>'type' employment,t.cfg->>'scope' reach,t.cfg->>'required' required,t.cfg->>'leader' leader,
    t.cfg->>'finance28' finance,t.cfg->>'mail29' mail,coalesce(t.cfg->>'enabled'='true',false) enabled,
    t.version,t.released,t.passed,ready390(m.user_id) ready,away580(m.user_id,dt) away,
    coalesce(length(trim(t.personal->>'name'))>1 and t.personal->>'intro'='true',false) intro,
    case when own then t.cfg->>'deputy' end deputy,t.cfg->>'start' start_on,t.cfg->>'end' end_on,
    d.name department,o.weekly_minutes target,o.function_label title,
    (select coalesce(sum(end_min-start_min),0) from staff_shifts h where h.staff_id=m.user_id and h.shift_on between monday and monday+6
      and not exists(select from shift_cancellations c where c.shift_id=h.id)) planned,
    (select coalesce(sum(minutes),0) from staff_time h where h.actor_id=m.user_id and h.work_on between monday and monday+6) worked,
    (select count(*) from generate_series(0,4) k where away580(m.user_id,monday+k)) absence_days,
    (select jsonb_agg(jsonb_build_object('kind',kind,'state',state,'expires',expires) order by expires) from files26 where person=m.user_id) files,
    (select jsonb_agg(jsonb_build_object('kind',r.kind,'start',r.start_on,'end',r.end_on,'state',coalesce(
      (select state from hr_decisions z where z.request_id=r.id order by z.id desc limit 1),'pending')) order by r.start_on)
      from hr_requests r where r.staff_id=m.user_id and r.kind in ('absence','leave') and r.end_on>=monday) absences,
    (select jsonb_agg(jsonb_build_object('job',g.job,'title',b.title,'phase',g.phase,'due',g.due) order by g.due)
      from assign26 g join gewerkora_v2.jobs b on b.id=g.job where g.person=m.user_id and open580(g.job)
      and (own or exists(select from generate_series(1,35)n1 where g.phase in (0,phase390(n1)) and access26(a,g.job,n1,phase390(n1)) in ('read','submit','direct','approve')))) cases,
    (select count(*) from gewerkora_v2.staff_assignments sa join gewerkora_v2.case_tasks ct on ct.id=sa.task_id
     where sa.assignee=m.user_id and ct.done_at is null and open580(ct.job_id) and (own or ready390(a))) assigned
   from gewerkora_v2.staff_members m left join team26 t on t.uid=m.user_id left join staff_org o on o.staff_id=m.user_id
   left join departments d on d.id=o.department_id where own or m.user_id=a)q),
   'tasks',(select coalesce(jsonb_agg(to_jsonb(q) order by q.due),'[]') from (
    select w1.id,w1.rev,w1.title,w1.person,w1.job,b.title project,w1.step,w1.minutes,w1.due,w1.state,
     allow580(w1.person,w1.job,w1.step) eligible,away580(w1.person,w1.due) absent
    from (select distinct on(id) * from work580 order by id,rev desc) w1 join gewerkora_v2.jobs b on b.id=w1.job
    where (own or w1.person=a and allow580(a,w1.job,w1.step)) and not is_pilot_case(w1.job)
     and (w1.state='open' or w1.saved>=monday::timestamp at time zone 'Europe/Berlin'))q));
 elsif op='audit' then
  u:=(p->>'person')::uuid;j:=(p->>'job')::uuid;
  if not open580(j) or not exists(select from gewerkora_v2.staff_members where user_id=u) then raise exception 'R580 scope';end if;
  select jsonb_build_object('rows',jsonb_agg(jsonb_build_object('step',z.i,'phase',phase390(z.i),
    'mail',coalesce(t.cfg->>'mail29'='true' and access26(u,j,1,1)='direct' and access26(u,j,3,1)='direct',false),
    'simulation',coalesce(z.i between 27 and 30 and t.cfg->>'finance28'='true' and access26(u,j,z.i,9)='direct',false),
    'case_task',coalesce(z.i=32 and access26(u,j,32,10)='direct',false),
    'review',coalesce(t.cfg->>'leader'='true' and access26(u,j,z.i,phase390(z.i)) in ('direct','approve'),false),
    'profile',coalesce(t.cfg->'rights'->>(z.i-1),'none'),'effective',coalesce(access26(u,j,z.i,phase390(z.i)),'none'),
    'route',valid390(u,j,z.i),'plan',allow580(u,j,z.i),
    'assigned',(select g.person from assign26 g where g.job=j and g.phase in (0,phase390(z.i)) order by g.phase desc limit 1))
    order by z.i)) into answer from generate_series(1,35) z(i) left join team26 t on t.uid=u;
  return answer;
 elsif op in ('plan','complete','cancel') then
  tid:=coalesce(nullif(p->>'id','')::uuid,gen_random_uuid());
  select * into w from work580 where id=tid order by rev desc limit 1;
  if coalesce(w.rev,0) is distinct from (p->>'rev')::int or w.state<>'open' then raise exception 'R580 changed' using errcode='40001';end if;
  if op='plan' then
   u:=(p->>'person')::uuid;j:=(p->>'job')::uuid;n:=(p->>'step')::int;due_day:=(p->>'due')::date;mins:=(p->>'minutes')::int;
   if w.id is not null and (w.job is distinct from j or w.step is distinct from n) then raise exception 'R580 scope';end if;
   if not allow580(u,j,n) then raise exception 'R580 rights' using errcode='42501';end if;
   if due_day is null or due_day not between dt and dt+365 or mins is null or mins not between 1 and 1440
     or coalesce(length(trim(p->>'title')),0) not between 3 and 160 then raise exception 'R580 task';end if;
   if away580(u,due_day) then raise exception 'R580 absent';end if;
   insert into work580(id,rev,person,job,step,title,due,minutes,state,actor)
    values(tid,coalesce(w.rev,0)+1,u,j,n,trim(p->>'title'),due_day,mins,'open',a);
  else
   if w.id is null or not own and (w.person<>a or not allow580(a,w.job,w.step)) or is_pilot_case(w.job) then raise exception 'R580 rights' using errcode='42501';end if;
   insert into work580(id,rev,person,job,step,title,due,minutes,state,actor)
   values(tid,w.rev+1,w.person,w.job,w.step,w.title,w.due,w.minutes,case when op='complete' then 'done' else 'cancelled' end,a);
  end if;
  return jsonb_build_object('saved',true,'id',tid,'rev',coalesce(w.rev,0)+1);
 end if;
 raise exception 'R580 operation' using errcode='42501';
end $$;
create function public.gw_network580(op text,p jsonb) returns jsonb language sql security invoker
 set search_path=pg_catalog as $$ select gewerkora_erp.network580(op,p) $$;
revoke all on function gewerkora_erp.allow580(uuid,uuid,int),gewerkora_erp.away580(uuid,date),gewerkora_erp.open580(uuid),
 gewerkora_erp.network580(text,jsonb),public.gw_network580(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.network580(text,jsonb),public.gw_network580(text,jsonb) to authenticated;
notify pgrst,'reload schema';
