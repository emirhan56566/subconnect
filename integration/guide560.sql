-- Owner-only read model. No stored escalation flags, notifications or completion writes.
create function gewerkora_erp.guide560(p_job uuid) returns jsonb language plpgsql security definer
 set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=auth.uid(); today date:=(now() at time zone 'Europe/Berlin')::date; result jsonb;
begin
 if a is null or a is distinct from owner350() then raise exception 'R560 owner' using errcode='42501';end if;
 perform gewerkora_admin_security.require_lease();
 if p_job is not null then
  select jsonb_build_object('job',z.id,'today',today,'trade',t.trade,'sector',z.sector,
   'waiting',coalesce((select jsonb_object_agg(step_key,due_on) from (
    select distinct on (step_key) step_key,due_on,action from process_events
    where job_id=z.id order by step_key,id desc) e where action='waiting' and due_on is not null),'{}'),
   'sections',coalesce((select jsonb_object_agg(k,v) from (
    select distinct on (e.key) e.key k,jsonb_build_object('status',e.value->>'status',
     'at',s.updated_at,'active',s.ended_at is null,'data',case when e.key='extra' then e.value->'data' end) v
    from call_sessions s cross join lateral jsonb_each(s.payload)e
    where s.job_id=z.id and s.actor_id=a and e.key<>'meta' order by e.key,s.updated_at desc,s.id desc) last_seen),'{}'),
   'tasks',coalesce((select jsonb_agg(jsonb_build_object('step',l.step_key,'due',q.due_on,'title',q.title,
    'before',array(select t2.title from task_dependencies(z.id) g join gewerkora_v2.case_tasks t2
    on t2.id=g.prerequisite_id and t2.job_id=z.id where g.active and g.task_id=q.id and t2.done_at is null))
    order by q.due_on,q.id) from gewerkora_v2.case_tasks q left join process_task_links l
    on l.job_id=z.id and l.task_id=q.id where q.job_id=z.id and q.done_at is null),'[]'))
  into result from gewerkora_v2.jobs z left join gewerkora_v2.test_request_details t on t.job_id=z.id
  where z.id=p_job and z.kind in ('request','direct','sos') and not is_pilot_case(z.id)
   and not exists(select from case_list_disposition where job_id=z.id and state<>'active');
  if result is null then raise exception 'R560 scope';end if;
  return result;
 end if;

 with candidates as (
  select job_id from gewerkora_v2.case_tasks where done_at is null and due_on<=today
  union select job_id from process_events where due_on<=today
  union select job from bills100 where actor=a and state='sent' and due<=today and gross-credit>paid
 ), scope as materialized (
  select z.id,z.title,z.kind,case_number_info(z.id) numbers,status170(z.id,process_state(z.id),a) proc
  from candidates k join gewerkora_v2.jobs z on z.id=k.job_id
  where z.kind in ('request','direct','sos') and z.status not in ('rejected','expired','cancelled')
   and not is_pilot_case(z.id) and not exists(select from case_list_disposition where job_id=z.id and state<>'active')
 ), active as (
  select * from scope where not coalesce((proc->>'closed')::boolean,false) and not coalesce((proc->>'finished170')::boolean,false)
 ), deadlines as (
  select b.id,x->>'key' step,x->>'title' label,ev.due_on due,'Schritt' source
  from active b cross join lateral jsonb_array_elements(b.proc->'steps') x
  join lateral (select e.due_on from process_events e where e.job_id=b.id and e.step_key=x->>'key' order by e.id desc limit 1) ev on true
  where x->>'done'='false' and x->>'waiting'='true' and ev.due_on<=today
   and ev.due_on is distinct from (x#>>'{task,due_on}')::date and not (x->>'phase_no'='9' and b.proc->>'invoice' is null)
  union all
  select b.id,coalesce(l.step_key,'tasks'),q.title,q.due_on,'Aufgabe' from active b
   join gewerkora_v2.case_tasks q on q.job_id=b.id left join process_task_links l on l.task_id=q.id and l.job_id=b.id
   where q.done_at is null and q.due_on<=today
  union all
  select b.id,'paid','Zahlungsziel prüfen',t.due,'Testbeleg' from active b join bills100 t on t.job=b.id
   where t.actor=a and t.state='sent' and t.due<=today and t.gross-t.credit>t.paid
 )
 select jsonb_build_object('today',today,'rows',coalesce(jsonb_agg(jsonb_build_object(
   'id',d.id,'title',b.title,'numbers',b.numbers,'step',d.step,'label',d.label,'source',d.source,
   'due',d.due,'days',today-d.due,'level',case when d.due=today then 0 when b.kind='sos' or today-d.due>=3 then 2 else 1 end)
   order by (d.due<today and (b.kind='sos' or today-d.due>=3)) desc,d.due,d.id,d.step),'[]')) into result
 from deadlines d join active b on b.id=d.id;
 return result;
end $$;
create function public.gw_guide560(p_job uuid) returns jsonb language sql security invoker
 set search_path=pg_catalog as $$ select gewerkora_erp.guide560(p_job) $$;
revoke all on function gewerkora_erp.guide560(uuid),public.gw_guide560(uuid) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.guide560(uuid),public.gw_guide560(uuid) to authenticated;
notify pgrst,'reload schema';
