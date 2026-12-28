-- Test-only dependency enforcement and bounded internal staff routing.
create or replace function gewerkora_erp.guard_workflow_order() returns trigger
language plpgsql security definer set search_path=pg_catalog as $gw$
begin
 if new.done_at is not distinct from old.done_at then return new; end if;
 if not exists(select 1 from gewerkora_erp.workflow_runs r where new.id=any(r.task_ids)) then return new; end if;
 perform 1 from gewerkora_v2.jobs where id=new.job_id for update;
 if new.done_at is not null and exists(
  select 1 from gewerkora_erp.workflow_runs r cross join lateral unnest(r.task_ids) with ordinality as x(task_id,n)
  left join gewerkora_v2.case_tasks t on t.id=x.task_id
  where new.id=any(r.task_ids) and x.n<array_position(r.task_ids,new.id) and t.done_at is null
 ) then raise exception 'Previous workflow step must be completed first' using errcode='23514'; end if;
 if new.done_at is null and exists(
  select 1 from gewerkora_erp.workflow_runs r cross join lateral unnest(r.task_ids) with ordinality as x(task_id,n)
  join gewerkora_v2.case_tasks t on t.id=x.task_id
  where new.id=any(r.task_ids) and x.n>array_position(r.task_ids,new.id) and t.done_at is not null
 ) then raise exception 'Later workflow step already completed' using errcode='23514'; end if;
 return new;
end $gw$;
revoke all on function gewerkora_erp.guard_workflow_order() from public,anon,authenticated,service_role;
create trigger gw_workflow_step_order before update of done_at on gewerkora_v2.case_tasks for each row execute function gewerkora_erp.guard_workflow_order();

create or replace function gewerkora_erp.route_ready_tasks() returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare owner_id uuid; item record; target uuid; n integer:=0;
begin
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled)
 or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled)
 or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then
 return jsonb_build_object('blocked',true,'assigned',0); end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-erp-routing',0));
 select user_id into strict owner_id from gewerkora_v2.owner_identity where singleton;
 if not exists(select 1 from auth.users u where u.id=owner_id and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until<=now())) then return jsonb_build_object('blocked',true,'assigned',0);end if;
 for item in
  with eligible as (
   select a.task_id,case when a.rule_key='research' then 'researcher' else 'coordinator' end as role,case when a.rule_key in ('urgent','support') then 1 else 2 end priority
   from gewerkora_erp.automation_actions a join gewerkora_erp.automation_rules r on r.rule_key=a.rule_key and r.enabled
   where a.rule_key in ('research','urgent','followup','support')
   union all
   select x.task_id,'coordinator',3 from gewerkora_erp.workflow_runs w cross join lateral unnest(w.task_ids) with ordinality as x(task_id,n)
   where not exists(select 1 from unnest(w.task_ids) with ordinality as prev(task_id,n) left join gewerkora_v2.case_tasks pt on pt.id=prev.task_id where prev.n<x.n and pt.done_at is null)
  )
  select t.id,t.job_id,e.role from eligible e join gewerkora_v2.case_tasks t on t.id=e.task_id join gewerkora_v2.jobs j on j.id=t.job_id
  where t.done_at is null and j.kind in ('request','sos','direct') and j.status in ('pending','open','selection','approved','contracted','paid','disputed')
  and not exists(select 1 from gewerkora_v2.staff_assignments a where a.task_id=t.id)
  order by e.priority,t.due_on nulls last,t.created_at,t.id limit 100
 loop
  exit when n>=20;
  perform 1 from gewerkora_v2.case_tasks where id=item.id and done_at is null for update skip locked;
  if not found then continue;end if;
  select s.user_id into target from gewerkora_v2.staff_members s join auth.users u on u.id=s.user_id
  cross join lateral (select count(*) load from gewerkora_v2.staff_assignments a join gewerkora_v2.case_tasks t on t.id=a.task_id where a.assignee=s.user_id and t.done_at is null and a.state in ('assigned','in_progress','returned','submitted')) l
  where s.active and s.role=item.role and s.user_id<>owner_id and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until<=now()) and l.load<5
  order by l.load,s.user_id limit 1 for update of s skip locked;
  if target is null then continue;end if;
  insert into gewerkora_v2.staff_assignments(task_id,assignee,brief) values(item.id,target,'Interne Testaufgabe gemäß Aufgabenbeschreibung bearbeiten; keine externe Aktion.') on conflict(task_id) do nothing;
  if found then
   insert into gewerkora_v2.audit_log(actor,action,entity_id) values(owner_id,'erp.automation.staff_route',item.job_id);
   n:=n+1;
  end if;
 end loop;
 return jsonb_build_object('blocked',false,'assigned',n,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.route_ready_tasks() from public,anon,authenticated,service_role;
select cron.schedule('gw-erp-ready-task-routing','*/5 * * * *',$cron$select gewerkora_erp.route_ready_tasks();$cron$);
