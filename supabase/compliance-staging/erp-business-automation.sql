-- Test-only, internal automation and risk centre. No dispatch, financial mutation or arbitrary code.
create table gewerkora_erp.automation_rules(
 rule_key text primary key check(rule_key in ('urgent','research','followup','invoice_due','support')),
 enabled boolean not null default false,
 revision bigint not null default 1,
 changed_by uuid references auth.users(id), changed_at timestamptz not null default now()
);
insert into gewerkora_erp.automation_rules(rule_key) values ('urgent'),('research'),('followup'),('invoice_due'),('support');
create table gewerkora_erp.automation_config_events(
 id bigint generated always as identity primary key,rule_key text not null references gewerkora_erp.automation_rules(rule_key),
 actor_id uuid not null references auth.users(id),enabled boolean not null,revision bigint not null,created_at timestamptz not null default now()
);
create table gewerkora_erp.automation_actions(
 id bigint generated always as identity primary key,rule_key text not null references gewerkora_erp.automation_rules(rule_key),
 job_id uuid not null references gewerkora_v2.jobs(id),entity_key uuid not null,
 task_id uuid not null unique references gewerkora_v2.case_tasks(id),
 action_day date not null,created_at timestamptz not null default now(),
 unique(rule_key,entity_key,action_day)
);
create index automation_open_lookup on gewerkora_erp.automation_actions(rule_key,entity_key);
create table gewerkora_erp.automation_runs(
 id bigint generated always as identity primary key,run_kind text not null check(run_kind in ('manual','scheduled')),
 actor_id uuid not null references auth.users(id),created_count int not null check(created_count between 0 and 20),
 created_at timestamptz not null default now()
);
do $gw$ declare t text;begin
 foreach t in array array['automation_rules','automation_config_events','automation_actions','automation_runs'] loop
 execute format('alter table gewerkora_erp.%I enable row level security',t);
 execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated,service_role',t);
 if t<>'automation_rules' then execute format('create trigger immutable_automation_history before update or delete on gewerkora_erp.%I for each row execute function gewerkora_admin_security.reject_mutation()',t);end if;
 end loop;
end $gw$;
revoke all on all sequences in schema gewerkora_erp from public,anon,authenticated,service_role;
create function gewerkora_erp.automation_signals() returns table(rule_key text,job_id uuid,entity_key uuid,task_title text,severity int) language sql stable security invoker set search_path=pg_catalog as $gw$
with cases as (
 select j.id,j.kind,j.status,coalesce(w.stage,'new') stage,coalesce(w.priority,case when j.kind='sos' then 'urgent' else 'normal' end) priority,w.followup_on
 from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id where j.kind in ('request','sos','direct')
), active_cases as(select * from cases where status in ('pending','open','selection','approved','contracted','paid','disputed') and stage<>'done'),
today as(select (now() at time zone 'Europe/Berlin')::date d)
select 'urgent',c.id,c.id,'[AUTO] Dringenden Vorgang intern prüfen',1 from active_cases c where c.priority='urgent' or c.status='disputed'
union all select 'research',c.id,c.id,'[AUTO] Fachbetriebsrecherche vorbereiten',3 from active_cases c where c.status in ('pending','open') and c.stage in ('new','clarify','research') and not exists(select 1 from gewerkora_v2.case_candidates x where x.job_id=c.id) and not exists(select 1 from gewerkora_v2.case_tasks t where t.job_id=c.id and t.done_at is null)
union all select 'followup',c.id,c.id,'[AUTO] Fällige Wiedervorlage intern prüfen',2 from active_cases c,today where c.followup_on<=today.d
union all select 'invoice_due',l.job_id,l.document_id,'[AUTO] Überfällige Testforderung intern prüfen',2 from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id cross join today where l.due_on<today.d and d.gross_cents>coalesce((select sum(p.cents) from gewerkora_erp.payment_entries p where p.document_id=d.id),0)
union all select 'support',t.job_id,t.id,'[AUTO] Dringenden Supportfall intern prüfen',1 from gewerkora_erp.support_tickets t join cases c on c.id=t.job_id where t.priority='urgent' and coalesce((select e.state from gewerkora_erp.support_events e where e.ticket_id=t.id order by e.id desc limit 1),'open')<>'resolved'
$gw$;
create function gewerkora_erp.automation_tick(p_kind text) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare a uuid; item record; task uuid; n int:=0; today date:=(now() at time zone 'Europe/Berlin')::date; remaining int;
begin
 if p_kind not in ('manual','scheduled') then raise exception 'Invalid run';end if;
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled) or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then return jsonb_build_object('blocked',true,'created',0);end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-automation-tick',0));
 select user_id into strict a from gewerkora_v2.owner_identity where singleton;
 if not exists(select 1 from gewerkora_erp.automation_rules where enabled) then return jsonb_build_object('blocked',false,'created',0,'no_rules',true);end if;
 if not exists(select 1 from auth.users u where u.id=a and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until<=now())) then return jsonb_build_object('blocked',true,'created',0);end if;
 select greatest(0,20-count(*))::int into remaining from gewerkora_erp.automation_actions where action_day=today;
 for item in select s.* from gewerkora_erp.automation_signals() s join gewerkora_erp.automation_rules r on r.rule_key=s.rule_key and r.enabled
 where not exists(select 1 from gewerkora_erp.automation_actions x left join gewerkora_v2.case_tasks t on t.id=x.task_id where x.rule_key=s.rule_key and x.entity_key=s.entity_key and (x.action_day=today or t.done_at is null))
 order by s.severity,s.rule_key,s.job_id,s.entity_key limit remaining loop
 perform 1 from gewerkora_v2.jobs where id=item.job_id for update;
 if not found or not exists(select 1 from gewerkora_erp.automation_signals() s where s.rule_key=item.rule_key and s.entity_key=item.entity_key) then continue;end if;
 if item.rule_key='research' and exists(select 1 from gewerkora_v2.case_tasks where job_id=item.job_id and done_at is null) then continue;end if;
 insert into gewerkora_v2.case_tasks(job_id,title,due_on,created_by) values(item.job_id,item.task_title,today,a) returning id into task;
 insert into gewerkora_erp.automation_actions(rule_key,job_id,entity_key,task_id,action_day) values(item.rule_key,item.job_id,item.entity_key,task,today);
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(a,'erp.automation.'||item.rule_key,item.job_id);
 n:=n+1;
 end loop;
 insert into gewerkora_erp.automation_runs(run_kind,actor_id,created_count) values(p_kind,a,n);
 return jsonb_build_object('blocked',false,'created',n,'external_action',false);
end $gw$;
create function gewerkora_erp.automation_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session();
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 return jsonb_build_object('locked',false,'test_only',true,
 'rules',(select jsonb_agg(to_jsonb(x) order by x.rule_key) from (select r.rule_key,r.enabled,r.revision::text,(select count(*) from gewerkora_erp.automation_signals() s where s.rule_key=r.rule_key) matches from gewerkora_erp.automation_rules r)x),
 'signals',(select coalesce(jsonb_agg(to_jsonb(x) order by x.severity,x.rule_key,x.job_id),'[]'::jsonb) from (select s.*,j.title from gewerkora_erp.automation_signals() s join gewerkora_v2.jobs j on j.id=s.job_id order by s.severity,s.rule_key,s.job_id limit 100)x),
 'runs',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select id,run_kind,created_count,created_at from gewerkora_erp.automation_runs order by id desc limit 30)x),
 'actions',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select a.id,a.rule_key,a.job_id,t.title,t.done_at,a.created_at from gewerkora_erp.automation_actions a join gewerkora_v2.case_tasks t on t.id=a.task_id order by a.id desc limit 50)x));
end $gw$;
CREATE OR REPLACE FUNCTION gewerkora_erp.automation_write(p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_fresh(); v gewerkora_erp.automation_rules%rowtype;
begin
 perform gewerkora_admin_security.require_lease();
 if p_data->'explicit_test' is distinct from 'true'::jsonb or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>2000 then raise exception 'Explicit test approval required';end if;
 if p_action='run' then return gewerkora_erp.automation_tick('manual');end if;
 if p_action='configure_all' then
  if jsonb_typeof(p_data->'enabled') is distinct from 'boolean' or jsonb_typeof(p_data->'expected') is distinct from 'object' then raise exception 'Invalid batch';end if;
  perform pg_advisory_xact_lock(hashtextextended('gw-automation-tick',0));
  if (select count(*) from jsonb_object_keys(p_data->'expected')) <> (select count(*) from gewerkora_erp.automation_rules) then raise exception 'Rules changed' using errcode='40001';end if;
  for v in select * from gewerkora_erp.automation_rules order by rule_key for update loop
   if p_data->'expected'->>v.rule_key is distinct from v.revision::text then raise exception 'Rule changed' using errcode='40001';end if;
   if v.enabled is distinct from (p_data->>'enabled')::boolean then
    update gewerkora_erp.automation_rules set enabled=(p_data->>'enabled')::boolean,revision=revision+1,changed_at=now(),changed_by=auth.uid() where rule_key=v.rule_key;
    insert into gewerkora_erp.automation_config_events(rule_key,actor_id,enabled,revision) values(v.rule_key,auth.uid(),(p_data->>'enabled')::boolean,v.revision+1);
   end if;
  end loop;
  return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
 end if;
 if p_action<>'configure' or jsonb_typeof(p_data->'enabled') is distinct from 'boolean' then raise exception 'Invalid action';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-automation-tick',0));
 select * into strict v from gewerkora_erp.automation_rules where rule_key=p_data->>'rule_key' for update;
 if v.revision is distinct from (p_data->>'expected')::bigint then raise exception 'Rule changed' using errcode='40001';end if;
 update gewerkora_erp.automation_rules set enabled=(p_data->>'enabled')::boolean,revision=revision+1,changed_at=now(),changed_by=auth.uid() where rule_key=v.rule_key;
 insert into gewerkora_erp.automation_config_events(rule_key,actor_id,enabled,revision) values(v.rule_key,auth.uid(),(p_data->>'enabled')::boolean,v.revision+1);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $function$;

revoke all on function gewerkora_erp.automation_signals(),gewerkora_erp.automation_tick(text),gewerkora_erp.automation_read(),gewerkora_erp.automation_write(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.automation_read(),gewerkora_erp.automation_write(text,jsonb) to authenticated;
create function public.gw_erp_automation_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.automation_read() $gw$;
create function public.gw_erp_automation_write(p_action text,p_data jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.automation_write(p_action,p_data) $gw$;
revoke all on function public.gw_erp_automation_read(),public.gw_erp_automation_write(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_automation_read(),public.gw_erp_automation_write(text,jsonb) to authenticated;
select cron.schedule('gw-erp-internal-automation','15 * * * *',$cron$select gewerkora_erp.automation_tick('scheduled');$cron$);
