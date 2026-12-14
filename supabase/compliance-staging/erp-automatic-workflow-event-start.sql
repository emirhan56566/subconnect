-- Explicit opt-in scheduled workflow starts in the existing staging environment.
create table gewerkora_erp.workflow_auto_settings(
 workflow_id uuid primary key,workflow_revision bigint not null references gewerkora_erp.management_records(id),
 enabled boolean not null,enabled_at timestamptz not null default now(),changed_at timestamptz not null default now(),
 actor_id uuid not null references auth.users(id),revision bigint not null default 1
);
alter table gewerkora_erp.workflow_auto_settings enable row level security;
revoke all on gewerkora_erp.workflow_auto_settings from public,anon,authenticated,service_role;

create function gewerkora_erp.workflow_auto_candidates() returns table(workflow_id uuid,workflow_revision bigint,job_id uuid,trigger_kind text)
language sql stable set search_path=pg_catalog as $gw$
select c.workflow_id,c.workflow_revision,j.id,v.data->>'trigger'
from gewerkora_erp.workflow_auto_settings c
join gewerkora_erp.management_latest('workflow') v on v.record_id=c.workflow_id and v.id=c.workflow_revision
join gewerkora_v2.jobs j on j.kind in ('request','sos','direct') and j.status in ('pending','open','selection','approved','contracted','paid','disputed')
left join gewerkora_v2.case_work w on w.job_id=j.id
where c.enabled and coalesce(w.stage,'new')<>'done'
and ((v.data->>'trigger'='new_case' and j.created_at>=c.enabled_at)
 or (v.data->>'trigger' in ('urgent','followup','support') and exists(
 select 1 from gewerkora_erp.automation_signals() s where s.job_id=j.id and s.rule_key=v.data->>'trigger')))
and not exists(select 1 from gewerkora_erp.workflow_runs r where r.job_id=j.id and r.workflow_id=c.workflow_id)
$gw$;
revoke all on function gewerkora_erp.workflow_auto_candidates() from public,anon,authenticated,service_role;

create function gewerkora_erp.workflow_auto_tick() returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare a uuid; item record; v gewerkora_erp.management_records%rowtype; t uuid; ids uuid[]; i int; n int:=0; remaining int; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled)
 or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled)
 or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then return jsonb_build_object('blocked',true,'created',0);end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-management:workflow',0));
 select user_id into strict a from gewerkora_v2.owner_identity where singleton;
 if not exists(select 1 from auth.users u where u.id=a and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until<=now())) then return jsonb_build_object('blocked',true,'created',0);end if;
 select greatest(0,10-count(*))::int into remaining from gewerkora_erp.workflow_runs where created_at>now()-interval '24 hours';
 for item in select * from gewerkora_erp.workflow_auto_candidates() order by case trigger_kind when 'urgent' then 1 when 'support' then 2 when 'followup' then 3 else 4 end,job_id,workflow_id limit least(remaining,5) loop
  perform 1 from gewerkora_v2.jobs where id=item.job_id for update;
  if not found or not exists(select 1 from gewerkora_erp.workflow_auto_candidates() c where c.workflow_id=item.workflow_id and c.workflow_revision=item.workflow_revision and c.job_id=item.job_id) then continue;end if;
  select * into strict v from gewerkora_erp.management_latest('workflow') where record_id=item.workflow_id and id=item.workflow_revision;
  ids:=array[]::uuid[];
  for i in 1..3 loop
   insert into gewerkora_v2.case_tasks(job_id,title,due_on,created_by) values(item.job_id,'[Workflow '||i||'] '||(v.data->>('step'||i)),today+(i-1),a) returning id into t;
   ids:=array_append(ids,t);
  end loop;
  insert into gewerkora_erp.workflow_runs(job_id,workflow_id,workflow_revision,actor_id,task_ids) values(item.job_id,item.workflow_id,item.workflow_revision,a,ids);
  insert into gewerkora_v2.audit_log(actor,action,entity_id) values(a,'erp.workflow.auto_start',item.job_id);
  n:=n+1;
 end loop;
 return jsonb_build_object('blocked',false,'created',n,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.workflow_auto_tick() from public,anon,authenticated,service_role;

create function gewerkora_erp.workflow_auto_read() returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session();
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 return jsonb_build_object('locked',false,'test_only',true,
 'templates',(select coalesce(jsonb_agg(to_jsonb(x) order by x.label,x.id),'[]'::jsonb) from(
 select v.record_id id,v.label,v.id::text template_revision,v.data->>'trigger' trigger_kind,
 coalesce(c.revision,0)::text config_revision,coalesce(c.enabled,false) configured,
 coalesce(c.enabled and c.workflow_revision=v.id,false) active,
 (select count(*) from gewerkora_erp.workflow_runs r where r.workflow_id=v.record_id) runs
 from gewerkora_erp.management_latest('workflow') v left join gewerkora_erp.workflow_auto_settings c on c.workflow_id=v.record_id)x),
 'candidates',(select count(*) from gewerkora_erp.workflow_auto_candidates()),
 'scheduler',(select coalesce(bool_or(active),false) from cron.job where jobname='gw-erp-workflow-auto'));
end $gw$;
create function gewerkora_erp.workflow_auto_write(p_action text,p_template uuid,p_template_revision bigint,p_expected bigint,p_enabled boolean,p_test boolean) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); v gewerkora_erp.management_records%rowtype; c gewerkora_erp.workflow_auto_settings%rowtype;
begin
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only guard';end if;
 if p_action='run' then return gewerkora_erp.workflow_auto_tick();end if;
 if p_action is distinct from 'configure' or p_enabled is null then raise exception 'Invalid action';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-management:workflow',0));
 select * into strict v from gewerkora_erp.management_latest('workflow') where record_id=p_template;
 select * into c from gewerkora_erp.workflow_auto_settings where workflow_id=p_template;
 if v.id is distinct from p_template_revision or coalesce(c.revision,0) is distinct from p_expected then raise exception 'Template changed' using errcode='40001';end if;
 insert into gewerkora_erp.workflow_auto_settings(workflow_id,workflow_revision,enabled,actor_id) values(p_template,v.id,p_enabled,auth.uid())
 on conflict(workflow_id) do update set workflow_revision=excluded.workflow_revision,enabled=excluded.enabled,enabled_at=now(),changed_at=now(),actor_id=auth.uid(),revision=workflow_auto_settings.revision+1;
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),case when p_enabled then 'erp.workflow.auto_enable' else 'erp.workflow.auto_disable' end,p_template);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.workflow_auto_read(),gewerkora_erp.workflow_auto_write(text,uuid,bigint,bigint,boolean,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.workflow_auto_read(),gewerkora_erp.workflow_auto_write(text,uuid,bigint,bigint,boolean,boolean) to authenticated;
create function public.gw_erp_workflow_auto_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.workflow_auto_read() $gw$;
create function public.gw_erp_workflow_auto_write(p_action text,p_template uuid,p_template_revision bigint,p_expected bigint,p_enabled boolean,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.workflow_auto_write(p_action,p_template,p_template_revision,p_expected,p_enabled,p_test) $gw$;
revoke all on function public.gw_erp_workflow_auto_read(),public.gw_erp_workflow_auto_write(text,uuid,bigint,bigint,boolean,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_workflow_auto_read(),public.gw_erp_workflow_auto_write(text,uuid,bigint,bigint,boolean,boolean) to authenticated;
select cron.schedule('gw-erp-workflow-auto','2-57/5 * * * *',$cron$select gewerkora_erp.workflow_auto_tick();$cron$);
