-- Owner-only order desk. Reuse order numbers, the dependency graph and the R170 test completion.
create table gewerkora_erp.views540(
 actor uuid not null, name text not null check(length(name) between 1 and 60), config jsonb not null,
 primary key(actor,name));
create table gewerkora_erp.arm540(
 job uuid primary key references gewerkora_v2.jobs(id) on delete cascade, actor uuid not null, armed_at timestamptz not null default now());
create table gewerkora_erp.log540(
 id bigint generated always as identity primary key, job uuid not null references gewerkora_v2.jobs(id) on delete cascade,
 at timestamptz not null default clock_timestamp(), actor uuid, event text not null, note text);
create index log540_job on gewerkora_erp.log540(job,at desc);
alter table gewerkora_erp.views540 enable row level security;
alter table gewerkora_erp.arm540 enable row level security;
alter table gewerkora_erp.log540 enable row level security;
create policy local_only on gewerkora_erp.views540 for all using(false) with check(false);
create policy local_only on gewerkora_erp.arm540 for all using(false) with check(false);
create policy local_only on gewerkora_erp.log540 for all using(false) with check(false);
revoke all on gewerkora_erp.views540,gewerkora_erp.arm540,gewerkora_erp.log540 from public,anon,authenticated,service_role;

create function gewerkora_erp.internal540(j uuid) returns boolean language sql stable set search_path=pg_catalog as $$
 select exists(select from gewerkora_erp.case_numbers n join gewerkora_v2.jobs z on z.id=n.job_id
 where n.job_id=j and n.kind='order' and z.kind in ('request','sos','direct')
 and not gewerkora_erp.is_pilot_case(j)
 and not exists(select from gewerkora_erp.case_list_disposition d where d.job_id=j and d.state<>'active'))
$$;
-- Record changed field names, never replicate contact details or document bodies.
create function gewerkora_erp.changes540() returns trigger language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare prev jsonb:=to_jsonb(old); nxt jsonb:=to_jsonb(new); j uuid; fields text; detail text;
begin
 j:=coalesce(nxt->>'job_id',prev->>'job_id',nxt->>'id',prev->>'id')::uuid;
 if not exists(select from case_numbers where job_id=j and kind='order') or is_pilot_case(j) then return null;end if;
 select string_agg(k,', ' order by k) into fields from jsonb_object_keys(coalesce(nxt,prev)) k
 where k not in ('updated_at','updated_by','created_at','created_by','actor_id','job_id','id')
 and prev->k is distinct from nxt->k;
 if fields is null then return null;end if;
 detail:=case when tg_table_name='case_work' then concat_ws(' · ',
 case when prev->>'priority' is distinct from nxt->>'priority' then 'Priorität '||coalesce(prev->>'priority','–')||' → '||coalesce(nxt->>'priority','–') end,
 case when prev->>'followup_on' is distinct from nxt->>'followup_on' then 'Wiedervorlage '||coalesce(prev->>'followup_on','–')||' → '||coalesce(nxt->>'followup_on','–') end,
 case when prev->>'stage' is distinct from nxt->>'stage' then 'Phase '||coalesce(prev->>'stage','–')||' → '||coalesce(nxt->>'stage','–') end,
 case when prev->>'next_action' is distinct from nxt->>'next_action' then 'Nächster Schritt geändert' end)
 else fields end;
 insert into log540(job,actor,event,note) values(j,auth.uid(),tg_table_name||'.'||tg_op,detail);
 return null;
end $$;
create trigger changes540 after update on gewerkora_v2.jobs for each row execute function gewerkora_erp.changes540();
create trigger changes540 after insert or update or delete on gewerkora_v2.case_work for each row execute function gewerkora_erp.changes540();
create trigger changes540 after update or delete on gewerkora_v2.case_tasks for each row execute function gewerkora_erp.changes540();
create trigger changes540 after insert or update or delete on gewerkora_v2.request_contacts for each row execute function gewerkora_erp.changes540();
create trigger changes540 after insert or update or delete on gewerkora_erp.process_schedules for each row execute function gewerkora_erp.changes540();
create trigger changes540 after insert or update or delete on gewerkora_erp.case_list_disposition for each row execute function gewerkora_erp.changes540();

-- One-shot policy. No changes to the job lifecycle, payments, billing approval or dispatch.
create function gewerkora_erp.try540(j uuid) returns text language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=auth.uid(); state540 jsonb; ledger jsonb; bill_id bigint; version540 int;
begin
 if a is null or a is distinct from owner350() or not internal540(j) then return 'blocked';end if;
 perform 1 from arm540 where job=j and actor=a for update;
 if not found then return 'off';end if;
 perform pg_advisory_xact_lock(hashtextextended('finance100:'||j::text,0));
 perform 1 from gewerkora_v2.jobs where id=j and status not in ('rejected','expired','disputed','cancelled') for update;
 if not found or not internal540(j) then return 'blocked';end if;
 state540:=status170(j,process_state(j),a);
 ledger:=state540->'ledger170';
 if coalesce((state540->>'closed')::boolean,false) or coalesce((ledger->>'finished')::boolean,false) then
  delete from arm540 where job=j;return 'done';
 end if;
 if ledger->>'ready' is distinct from 'true' or ledger->>'settled' is distinct from 'true'
 or ledger->>'checked' is distinct from 'true' or ledger->>'blocked' is distinct from 'false'
 or ledger#>>'{bill,state}' is distinct from 'sent' or ledger#>>'{bill,delivery280}' in ('failed','queued','sent')
 or exists(select from gewerkora_v2.case_tasks t where t.job_id=j and t.done_at is null)
 then return 'waiting';end if;
 bill_id:=(ledger#>>'{bill,id}')::bigint;version540:=(ledger#>>'{bill,rev}')::int;
 if ledger->>'staged' is distinct from 'true' then
  perform finance100(j,'stage',bill_id,version540,'{"confirm":"yes"}'::jsonb);
  version540:=version540+1;
 end if;
 perform finance100(j,'finish',bill_id,version540,'{"confirm":"yes"}'::jsonb);
 delete from arm540 where job=j;
 insert into log540(job,actor,event,note) values(j,a,'automatic','Alle Voraussetzungen erfüllt');
 return 'done';
end $$;

create function gewerkora_erp.watch540() returns trigger language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare j uuid;
begin
 if not exists(select from arm540) then return null;end if;
 if tg_table_name='events100' then
  select job into j from bills100 where id=new.bill;
  if new.op in ('finish','reopen170') then delete from arm540 where job=j;return null;end if;
 elsif tg_table_name='support_events' then select job_id into j from support_tickets where id=new.ticket_id;
 else j:=new.job_id;end if;
 if exists(select from arm540 where job=j and actor=auth.uid()) and internal540(j) then
  begin
   perform try540(j);
  exception when others then
   insert into log540(job,actor,event,note) values(j,auth.uid(),'retry','Abschluss nicht bestätigt. Voraussetzungen und Sitzung prüfen.');
  end;
 end if;
 return null;
end $$;
-- Deferred evaluation sees the complete transaction, including all new evidence.
do $$ declare t text;
begin
 foreach t in array array['gewerkora_erp.process_events','gewerkora_erp.events100','gewerkora_erp.support_events','gewerkora_erp.order_doc_versions','gewerkora_v2.case_tasks'] loop
  execute format('create constraint trigger watch540 after insert or update on %s deferrable initially deferred for each row execute function gewerkora_erp.watch540()',t);
 end loop;
end $$;

create function gewerkora_erp.history540(j uuid, pg int) returns jsonb language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 with events(at,actor,event,note,seq) as (
 select at,actor,event,note,id::text from log540 where job=j
 union all select assigned_at,null,'number',code,code from case_numbers where job_id=j
 union all select created_at,actor_id,'process.'||action,step_key,id::text from process_events where job_id=j
 union all select created_at,created_by,'task',title,id::text from gewerkora_v2.case_tasks where job_id=j
 union all select done_at,null,'done',title,id::text from gewerkora_v2.case_tasks where job_id=j and done_at is not null
 union all select created_at,actor,'note',null,id::text from gewerkora_v2.case_notes where job_id=j
 union all select created_at,actor_id,'document',kind||' · '||state,id::text from order_doc_versions where job_id=j
 union all select created_at,actor_id,'file',kind,id::text from case_file_events where job_id=j
 union all select created_at,actor_id,case when active then 'link' else 'unlink' end,reason,id::text from task_dependency_events where job_id=j
 union all select created_at,actor_id,'workflow',null,id::text from workflow_runs where job_id=j
 union all select created,actor,'mail',kind,id::text from post29 where job=j
 union all select created,actor,'team',op,id::text from log26 where job=j
 union all select x.created_at,x.actor_id,'support',x.state,x.id::text from support_events x join support_tickets t on t.id=x.ticket_id where t.job_id=j
 union all select e.at,e.actor,'bill.'||e.op,concat_ws(' · ',b.num,e.payload->>'reason'),e.id::text from events100 e join bills100 b on b.id=e.bill where b.job=j
 union all select created_at,actor,'audit',action,id::text from gewerkora_v2.audit_log where entity_id=j
 ), chunk as (select *,count(*) over() total from events order by at desc,event,seq desc limit 40 offset 40*pg)
 select coalesce(jsonb_agg(to_jsonb(chunk)-'seq' order by at desc,event,seq desc),'[]'::jsonb) from chunk
$$;

create function gewerkora_erp.desk540(op text,p jsonb) returns jsonb language plpgsql security definer
 set search_path=pg_catalog,gewerkora_erp as $$
declare
 a uuid:=auth.uid(); j uuid; k jsonb; cfg jsonb; label text; result jsonb; state540 jsonb; count540 int:=0;
 today date:=(now() at time zone 'Europe/Berlin')::date; pg int; reason540 text; r text; sid uuid;
begin
 if a is null or a is distinct from owner350() or jsonb_typeof(p) is distinct from 'object' or length(p::text)>18000
 then raise exception 'R540 access' using errcode='42501';end if;
 -- Read-only refresh does not extend an existing owner session.
 sid:=gewerkora_admin_security.owner_session();
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true'
 or not exists(select from gewerkora_admin_security.action_leases where session_id=sid and actor_id=a
 and last_activity>now()-interval '15 minutes' and opened_at>now()-interval '8 hours')
 then raise exception 'R540 access' using errcode='42501';end if;
 pg:=greatest(0,least(100000,coalesce((p->>'page')::int,0)));
 if op not in ('list','case','history') then perform gewerkora_admin_security.require_lease();end if;
 if op in ('list','save','drop') then
  cfg:=jsonb_build_object('query',left(btrim(coalesce(p->>'query','')),100),'priority',left(coalesce(p->>'priority',''),12),
   'filter',left(coalesce(p->>'filter',''),14),'sector',left(coalesce(p->>'sector',''),100));
  if cfg->>'priority' not in ('','urgent','high','normal','low') or cfg->>'filter' not in ('','open','done','due','late','week','blocked','armed','reopened') then raise exception 'R540 filter';end if;
  if op<>'list' then
   label:=btrim(p->>'name');
   if coalesce(length(label),0) not between 1 and 60 then raise exception 'R540 name';end if;
   if op='drop' then delete from views540 where actor=a and name=label;
   else
    if (select count(*) from views540 where actor=a)>=30 and not exists(select from views540 where actor=a and name=label) then raise exception 'R540 limit';end if;
    insert into views540(actor,name,config) values(a,label,cfg) on conflict(actor,name) do update set config=excluded.config;
   end if;
   return '{"saved":true}';
  end if;
  with base as materialized (
   select z.id,z.title,z.sector,z.region,z.kind,rc.contact_name customer,n.code,case_number_info(z.id)->>'inquiry_number' inquiry,
    coalesce(w.priority,case when z.kind='sos' then 'urgent' else 'normal' end) priority,w.followup_on followup,
    coalesce(w.updated_at::text,'new') stamp,w.next_action next,w.stage,
    least(w.followup_on,t.due,s.end_on) due,t.n tasks,
    exists(select from arm540 where job=z.id) armed, z.status,
    exists(select from task_dependencies(z.id) e join gewerkora_v2.case_tasks u on u.id=e.prerequisite_id
     where e.active and u.done_at is null) blocked,
    status170(z.id,process_state(z.id),a) proc
   from case_numbers n join gewerkora_v2.jobs z on z.id=n.job_id
   left join gewerkora_v2.case_work w on w.job_id=z.id left join gewerkora_v2.request_contacts rc on rc.job_id=z.id
   left join process_schedules s on s.job_id=z.id
   cross join lateral (select min(due_on) due,count(*) n from gewerkora_v2.case_tasks where job_id=z.id and done_at is null) t
   where n.kind='order' and internal540(z.id)
    and (cfg->>'sector'='' or z.sector=cfg->>'sector')
    and position(lower(cfg->>'query') in lower(concat_ws(' ',n.code,case_number_info(z.id)->>'inquiry_number',z.title,z.region,z.sector,
      rc.contact_name,rc.contact_email,rc.contact_phone,w.next_action)))>0
  ), flags as (
   select base.*,coalesce((proc->>'closed')::boolean,false) or coalesce((proc->>'finished170')::boolean,false) as done,
    proc->>'label170' as flag from base
  ), picked as (
   select * from flags where (cfg->>'priority'='' or priority=cfg->>'priority') and case cfg->>'filter'
    when 'open' then not done when 'done' then done when 'late' then not done and due<today
    when 'due' then not done and due=today when 'week' then not done and due between today and today+7
    when 'armed' then armed when 'blocked' then not done and (blocked or flag='blocked') when 'reopened' then flag='reopened' else true end
  ), subset as (select * from picked order by done,due nulls last,code desc limit 30 offset pg*30)
  select jsonb_build_object('today',today,'total',(select count(*) from picked),
   'late',(select count(*) from picked where not done and due<today),
   'due',(select count(*) from picked where not done and due=today),
   'sectors',(select coalesce(jsonb_agg(distinct z.sector order by z.sector),'[]') from gewerkora_v2.jobs z join case_numbers n on n.job_id=z.id where n.kind='order' and internal540(z.id)),
   'views',(select coalesce(jsonb_agg(jsonb_build_object('name',name,'config',config) order by name),'[]') from views540 where actor=a),
   'rows',(select coalesce(jsonb_agg(to_jsonb(x)-'proc' order by done,due nulls last,code desc),'[]') from subset x))
   into result;
  return result;
 end if;
 if op='bulk' then
  reason540:=btrim(p->>'reason');
  if coalesce(length(reason540),0) not between 3 and 300 or jsonb_typeof(p->'items') is distinct from 'array'
   or jsonb_array_length(p->'items') not between 1 and 30 or (coalesce(p->>'priority','')='' and coalesce(p->>'followup','')='')
   or coalesce(p->>'priority','') not in ('','urgent','high','normal','low')
   or nullif(p->>'followup','')::date not between today and today+3650
   or (select count(distinct value->>'id') from jsonb_array_elements(p->'items'))<>jsonb_array_length(p->'items')
   then raise exception 'R540 bulk';end if;
  for k in select value from jsonb_array_elements(p->'items') order by value->>'id' loop
   j:=(k->>'id')::uuid;
   perform 1 from gewerkora_v2.jobs where id=j and status not in ('expired','rejected','disputed','cancelled') for update;
   if not found or not internal540(j) then raise exception 'R540 scope';end if;
   perform 1 from gewerkora_v2.case_work where job_id=j for update;
   state540:=status170(j,process_state(j),a);
   if state540 is null or state540->>'closed' is distinct from 'false' or state540->>'finished170'='true'
    or coalesce((select updated_at::text from gewerkora_v2.case_work where job_id=j),'new') is distinct from k->>'stamp'
    then raise exception 'R540 conflict';end if;
   insert into gewerkora_v2.case_work(job_id,priority,followup_on,updated_by,updated_at)
    select j,coalesce(nullif(p->>'priority',''),case when kind='sos' then 'urgent' else 'normal' end),nullif(p->>'followup','')::date,a,clock_timestamp()
    from gewerkora_v2.jobs where id=j
    on conflict(job_id) do update set priority=coalesce(nullif(p->>'priority',''),case_work.priority),
     followup_on=coalesce(excluded.followup_on,case_work.followup_on),updated_by=a,updated_at=clock_timestamp();
   insert into log540(job,actor,event,note) values(j,a,'bulk',reason540);
   count540:=count540+1;
  end loop;
  return jsonb_build_object('saved',count540);
 end if;
 j:=(p->>'id')::uuid;
 if not internal540(j) then raise exception 'R540 scope';end if;
 if op='history' then return history540(j,pg);end if;
 if op='case' then
  state540:=status170(j,process_state(j),a);
  return jsonb_build_object('id',j,'today',today,'numbers',case_number_info(j),'process',state540,
   'title',z.title,'sector',z.sector,'region',z.region,'description',z.public_description,'budget',z.budget_cents,
   'customer',c.contact_name,'email',c.contact_email,'phone',c.contact_phone,'followup',w.followup_on,'next',w.next_action,
   'armed',exists(select from arm540 where job=j),'candidates',(select count(*) from gewerkora_v2.case_candidates where job_id=j),
   'messages',(select count(*) from post29 where job=j),'history',history540(j,0),
   'tasks',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'due',due_on,'done',done_at) order by done_at nulls first,due_on,id),'[]') from gewerkora_v2.case_tasks where job_id=j),
   'links',(select coalesce(jsonb_agg(to_jsonb(e)),'[]') from task_dependencies(j)e))
  from gewerkora_v2.jobs z left join gewerkora_v2.request_contacts c on c.job_id=z.id left join gewerkora_v2.case_work w on w.job_id=z.id where z.id=j;
 end if;
 if op='arm' and p->>'confirm'='yes' then
  perform 1 from gewerkora_v2.jobs where id=j and status not in ('rejected','expired','disputed','cancelled') for update;
  if not found or not internal540(j) then raise exception 'R540 scope';end if;
  state540:=status170(j,process_state(j),a);
  if state540->>'closed' is distinct from 'false' or state540->>'finished170'='true' or state540->>'invoice' is not null then raise exception 'R540 closed';end if;
  insert into arm540(job,actor) values(j,a) on conflict do nothing;
  if found then insert into log540(job,actor,event) values(j,a,'arm');end if;
  r:=try540(j);return jsonb_build_object('state',r);
 elsif op='off' then
  delete from arm540 where job=j and actor=a;
  if found then insert into log540(job,actor,event) values(j,a,'off');end if;
  return '{"state":"off"}';
 end if;
 raise exception 'R540 action';
end $$;

create function public.gw_orders540(op text,p jsonb) returns jsonb language sql security invoker
 set search_path=pg_catalog as $$ select gewerkora_erp.desk540(op,p) $$;
revoke all on function gewerkora_erp.internal540(uuid),gewerkora_erp.changes540(),gewerkora_erp.history540(uuid,int),
 gewerkora_erp.try540(uuid),gewerkora_erp.watch540(),gewerkora_erp.desk540(text,jsonb),public.gw_orders540(text,jsonb)
 from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.desk540(text,jsonb),public.gw_orders540(text,jsonb) to authenticated;
notify pgrst,'reload schema';
