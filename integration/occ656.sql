-- R656: read-only, owner-only normalization of existing staging journals.
-- No copies of original messages, documents, user configuration, credentials or cron commands.
-- The old R520 RPC remains the authoritative MFA/session and pilot-disclosure gate.
create or replace function gewerkora_erp.occ656_collect(p_base jsonb, a uuid, cutoff timestamptz)
returns jsonb language sql stable security invoker
set search_path = pg_catalog,gewerkora_erp as $$
with legacy as (
 select (e || jsonb_build_object(
   'id',e->>'id','source','ERP R520',
   'trace',case when e->>'area' in ('intake','order','process','bid') then 'case/'||coalesce(e->>'track',e->>'id')
                else (e->>'area')||'/'||coalesce(e->>'track',e->>'id') end,
   'state',case when e->>'alarm'='true' then 'warning' else 'recorded' end,
   'detail','{}'::jsonb)) - 'lat' - 'lon' - 'cents' - 'category' as event
 from jsonb_array_elements(coalesce(p_base->'events','[]'::jsonb)) e
 where (e->>'ts')::timestamptz >= cutoff
   and (e->>'mode'='pilot' or not (e->>'id' ~ '^(w|r|p|c|m)/'))
), visible_jobs as materialized (
 select j.id,coalesce(o.code,q.code) code,q.code inquiry,o.code order_no
 from gewerkora_v2.jobs j
 left join case_numbers q on q.job_id=j.id and q.kind='inquiry'
 left join case_numbers o on o.job_id=j.id and o.kind='order'
 where j.kind in ('request','direct','sos') and not is_pilot_case(j.id)
 and not exists(select 1 from case_list_disposition d where d.job_id=j.id and d.state<>'active')
), recent_cron as materialized (
 select d.runid,j.jobname,d.status,d.start_time,d.end_time
 from cron.job_run_details d join cron.job j using(jobid)
 where j.jobname like 'gw-%' and d.start_time>=cutoff
 order by d.start_time desc,d.runid desc limit 220
), normalized(eid,source,area,trace,ts,job,who,op,label,state,detail) as (
 select 'occ/p/'||p.id,'ERP Prozessjournal','process','case/'||md5(p.job_id::text),p.created_at,p.job_id,p.actor_id,p.action,
  case when p.action='confirm' then 'Prozessschritt bestätigt' when p.action='reopen' then 'Prozessschritt wieder geöffnet' else 'Prozessschritt aktualisiert' end,
  case when p.action='reopen' then 'waiting' else 'recorded' end,
  jsonb_strip_nulls(jsonb_build_object('step',p.step_key,'due',p.due_on,'action',p.action))
 from process_events p join visible_jobs v on v.id=p.job_id where p.created_at>=cutoff
 union all select 'occ/w/'||w.id,'Workflow-Zentrale R350','auto',
  case when w.item is not null then 'wf350/item/'||w.item else 'wf350/log/'||w.id end,
  w.at,i.job,w.actor,w.op,
  case when w.op='created' then case i.effect when 'task' then 'Aufgabe erstellt' when 'draft' then 'Entwurf erstellt' when 'report' then 'Bericht erstellt' when 'review' then 'Prüfung vorgemerkt' else 'Hinweis erstellt' end
       when w.op='escalated' then 'An Inhaber eskaliert' when w.op='error' then 'Workflow-Fehler' when w.op='engine_error' then 'Workflow-Lauf fehlgeschlagen'
       when w.op='approve' then 'Intern freigegeben' when w.op='resolved' then 'Auslöser entfallen' when w.op='scheduled' then 'Zeitplan ausgeführt'
       when w.op='run' then 'Manueller Lauf' when w.op='toggle' then 'Regelstatus geändert' when w.op='save' then 'Regel gespeichert'
       when w.op='stop' then 'Zeitplan pausiert' when w.op='resume' then 'Zeitplan fortgesetzt' else 'Workflow-Ereignis: '||left(w.op,40) end,
  case when w.op in ('error','engine_error') then 'error' when w.op='escalated' then 'warning' when w.op in ('approve','resolved','dismiss') then 'done' when w.op='created' then 'recorded' when w.op='scheduled' then 'recorded' else 'recorded' end,
  jsonb_strip_nulls(jsonb_build_object('rule',left(r.title,96),'rule_id',w.rule_id,'trigger',i.trigger_key,'effect',i.effect,'item_state',i.state,'task',i.task,'revision',i.rule_rev,
   'due',i.due_on,'priority',i.priority,'escalated',i.escalated is not null,
   'created_count',case when jsonb_typeof(w.data->'created')='number' then w.data->'created' end,
   'error_count',case when jsonb_typeof(w.data->'errors')='number' then w.data->'errors' end,
   'old_enabled',case when jsonb_typeof(w.data#>'{before,enabled}')='boolean' then w.data#>'{before,enabled}' end,
   'new_enabled',case when jsonb_typeof(w.data#>'{after,enabled}')='boolean' then w.data#>'{after,enabled}' end,
   'error_code',case when w.data->>'code' ~ '^[0-9A-Z]{5}$' then w.data->>'code' end))
 from audit350 w left join inbox350 i on i.id=w.item left join rules350 r on r.id=w.rule_id
 where w.at>=cutoff and (i.job is null or exists(select from visible_jobs v where v.id=i.job))
 union all select 'occ/r/'||r.id,'Workflow-Ausführungen','auto','workflow/'||r.id,r.created_at,r.job_id,r.actor_id,'workflow','Workflow ausgeführt','done',
  jsonb_build_object('workflow_id',r.workflow_id,'revision',r.workflow_revision,'task_count',coalesce(cardinality(r.task_ids),0))
 from workflow_runs r join visible_jobs v on v.id=r.job_id where r.created_at>=cutoff
 union all select 'occ/g/'||l.id,'Regel-Editor R640','auto',case when l.item is not null then 'growth/'||l.item else 'growth/log/'||l.id end,
  l.at,x.job,l.actor,l.event,
  case l.event when 'queued' then 'Interne Aktion eingeplant' when 'applied' then 'Interne Aktion ausgeführt' when 'error' then 'Regel-Fehler'
    when 'simulation' then 'Regel simuliert (keine Aktion)' when 'escalated' then 'Regel eskaliert' when 'resolved' then 'Hinweis geklärt' when 'obsolete' then 'Auslöser entfallen' else 'Regelereignis: '||left(l.event,40) end,
  case when l.event='queued' then 'waiting' when l.event='error' then 'error' when l.event='escalated' then 'warning' when l.event in ('applied','resolved','obsolete') then 'done' else 'recorded' end,
  jsonb_strip_nulls(jsonb_build_object('rule_id',l.rule_id,'phase',x.phase,'action_state',x.state,'task',x.task,'attempts',x.tries,'next_at',x.next_at,'level',x.level,
    'action',case when jsonb_typeof(x.config->'effect')='string' then left(x.config->>'effect',48) end,
    'revision',x.rule_rev))
 from log640 l left join actions640 x on x.id=l.item where l.at>=cutoff and l.actor=a and (x.job is null or exists(select from visible_jobs v where v.id=x.job))
 union all select 'occ/c/'||e.id,'Finanzjournal R100','money','bill/'||e.bill,e.at,b.job,e.actor,e.op,
  case e.op when 'new' then 'Rechnung angelegt' when 'submit' then 'Zur Prüfung eingereicht' when 'approve' then 'Rechnung freigegeben' when 'send' then 'Versand simuliert'
   when 'pay' then 'Testzahlung erfasst' when 'refund' then 'Erstattung erfasst' when 'reject' then 'Rechnung zurückgewiesen' when 'cancel' then 'Rechnung storniert'
   when 'finish' then 'Abschluss bestätigt' when 'remind' then 'Mahnung erstellt' else 'Finanzereignis: '||left(e.op,40) end,
  case when e.op in ('reject','remind') then 'warning' when e.op='finish' then 'done' else 'recorded' end,
  jsonb_strip_nulls(jsonb_build_object('invoice',left(b.num,40),'revision',e.rev,'invoice_state',b.state,'delivery',b.delivery280,'due',b.due,'dispute',b.dispute))
 from events100 e join bills100 b on b.id=e.bill join visible_jobs v on v.id=b.job where b.actor=a and e.at>=cutoff
 union all select 'occ/m/'||t.id,'Postjournal R29','mail','mail/'||t.msg,t.created,m.job,t.actor,t.state,
  'Poststatus: '||left(t.state,48),case when t.state='Testfehler' then 'error' else 'recorded' end,
  jsonb_build_object('message_kind',m.kind,'attachment_present',m.attachment is not null,'task',m.task)
 from trail29 t join post29 m on m.id=t.msg where t.created>=cutoff and (m.job is null and m.actor=a or exists(select from visible_jobs v where v.id=m.job))
 union all select 'occ/u/'||e.id,'ERP Änderungsjournal',
   case when e.action in ('opportunity','phase') then 'sales' else 'settings' end,'workspace/'||e.id,e.created_at,
   case when v.id is not null then v.id end,e.actor_id,e.action,
   'Änderung gespeichert: '||left(e.action,48),'done',
   jsonb_strip_nulls(jsonb_build_object('before',jsonb_strip_nulls(jsonb_build_object('stage',left(e.before_data->>'stage',40),'priority',left(e.before_data->>'priority',24),'revision',case when jsonb_typeof(e.before_data->'revision')='number' then e.before_data->'revision' end)),
   'after',jsonb_strip_nulls(jsonb_build_object('stage',left(e.after_data->>'stage',40),'priority',left(e.after_data->>'priority',24),'revision',case when jsonb_typeof(e.after_data->'revision')='number' then e.after_data->'revision' end))))
 from workspace_events e left join visible_jobs v on v.id=e.entity_id where e.created_at>=cutoff
 and (not exists(select from gewerkora_v2.jobs j where j.id=e.entity_id) or v.id is not null)
 union all select 'occ/team/'||l.id,'Benutzer- und Rechtejournal','settings','teamlog/'||l.id,l.created,null,l.actor,l.op,
  'Team-/Rechteänderung: '||left(l.op,48),'recorded',jsonb_build_object('action',left(l.op,48))
 from log26 l where l.created>=cutoff and l.job is null
 union all select 'occ/autoconfig/'||e.id,'Automatisierungs-Konfiguration','settings','autoconfig/'||e.id,e.created_at,null,e.actor_id,'config',
  'Automatisierungsregel geändert','done',jsonb_build_object('rule_key',e.rule_key,'enabled',e.enabled,'revision',e.revision)
 from automation_config_events e where e.created_at>=cutoff
 union all select 'occ/autorun/'||e.id,'Interne Automatisierung','auto','autorun/'||e.id,e.created_at,null,e.actor_id,
  'run','Interne Automatisierung ausgeführt','done',jsonb_build_object('run_kind',e.run_kind,'created_count',e.created_count)
 from automation_runs e where e.created_at>=cutoff
 union all select 'occ/ai/'||e.id,'KI-Testjournal','ai','ai/'||e.id,e.created_at,null,e.actor_id,'attempt','KI-Testversuch registriert','recorded',
  jsonb_build_object('task',left(e.task,64),'result_verified',false)
 from ai_test_attempts e where e.created_at>=cutoff
 union all select 'occ/rd/'||e.seq,'Entwicklungszentrale (interner Eintrag)','development','release/'||e.item,e.created,null,e.actor,e.kind,
  case e.kind when 'release' then 'Interner Release-Eintrag gespeichert' when 'issue' then 'Fehlereintrag gespeichert' else 'Abnahmepunkt gespeichert' end,
  'recorded',jsonb_build_object('revision',e.ver,'kind',e.kind,'evidence','interner Eintrag; kein verifizierter Build')
 from cockpit_events e where e.actor=a and e.created>=cutoff and e.kind in ('release','issue','goal') and e.job is null
 union all select 'occ/support/'||e.id,'Supportjournal','support','support/'||e.ticket_id,e.created_at,null,e.actor_id,e.state,
  'Supportstatus geändert','recorded',jsonb_build_object('state',left(e.state,40))
 from support_events e where e.created_at>=cutoff
 union all select 'occ/hr/'||e.id,'Personaljournal','team','hr/'||e.request_id,e.created_at,null,e.actor_id,e.state,
  'Personalanfrage bearbeitet','recorded',jsonb_build_object('state',left(e.state,40))
 from hr_decisions e where e.created_at>=cutoff
 union all select 'occ/marketing/'||e.rev,'Marketingkonfiguration','sales','marketing/'||e.rev,e.saved_at,null,e.actor,'save',
  'Marketingplanung gespeichert','done',jsonb_build_object('revision',e.rev)
 from marketing_versions e where e.saved_at>=cutoff
 union all select 'occ/partner/'||e.id,'Vergabe- und Partnerjournal','bid','partnerlog/'||e.id,e.at_time,null,e.actor,e.action,
  'Vergabe-/Partneraktion: '||left(e.action,48),'recorded',jsonb_build_object('action',left(e.action,48))
 from events55 e where e.actor=a and e.at_time>=cutoff
 union all select 'occ/control/'||e.id,'Finanz- und Postkontrolle R620',case when e.kind ilike '%mail%' or e.kind ilike '%post%' then 'mail' else 'money' end,
  'control/'||e.id,e.created,e.job,e.actor,e.event,'Kontrollereignis: '||left(e.event,48),'recorded',
  jsonb_build_object('kind',left(e.kind,40),'event',left(e.event,40))
 from control_events620 e where e.actor=a and e.created>=cutoff and (e.job is null or exists(select from visible_jobs v where v.id=e.job))
 union all select 'occ/backup/'||e.kind||'/'||extract(epoch from e.recorded_at),'Kapazität & Sicherungsnachweise','security','backup/'||e.kind||'/'||extract(epoch from e.recorded_at),
  e.recorded_at,null,e.actor_id,'evidence','Sicherungsnachweis erfasst','recorded',jsonb_build_object('kind',left(e.kind,40),'completed_on',e.completed_on,'evidence','Dokumentierter Nachweis, kein Live-Backup-Lauf')
 from capacity_backup_evidence e where e.recorded_at>=cutoff
 union all select 'occ/ted/'||e.id,'TED Importprotokoll','import','ted/'||e.id,e.created_at,null,null,'import','TED-Importversuch protokolliert',
  case when e.outcome='ok' then 'done' else 'error' end,jsonb_build_object('outcome',left(e.outcome,48),'http_status',e.status,'imported',e.imported,'skipped',e.skipped)
 from gewerkora_v2.cloud_import_attempts e where e.created_at>=cutoff
 union all select 'occ/intl/'||e.id,'Internationale Quellen','import','international/'||e.id,e.created_at,null,null,'import','Importlauf: '||left(e.source,48),
  case when e.outcome='ok' then 'done' else 'error' end,jsonb_build_object('source',left(e.source,48),'outcome',left(e.outcome,48),'imported',e.imported,'updated',e.updated)
 from gewerkora_v2.international_runs e where e.created_at>=cutoff
 union all select 'occ/bkms/'||e.id,'BKMS Importprotokoll','import','bkms/'||e.id,e.created_at,null,null,'import','BKMS-Importversuch protokolliert',
  case when e.outcome='ok' then 'done' else 'error' end,jsonb_build_object('outcome',left(e.outcome,48),'http_status',e.status,'imported',e.imported,'skipped',e.skipped,'malformed',e.malformed,'files',e.files)
 from gewerkora_v2.bkms_attempts e where e.created_at>=cutoff
 union all select 'occ/research/'||e.id,'Fachbetriebsrecherche','bid','research/'||e.id,e.created_at,null,null,'research','Fachbetriebsrecherche protokolliert',
  case when e.outcome='ok' then 'done' else 'error' end,jsonb_build_object('outcome',left(e.outcome,48),'imported',e.imported,'page',e.page)
 from gewerkora_v2.research_runs e where e.created_at>=cutoff
 union all select 'occ/rge/'||e.id,'RGE Importprotokoll','import','rge/'||e.id,e.created_at,null,null,'import','RGE-Importversuch protokolliert',
  case when e.outcome='ok' then 'done' else 'error' end,jsonb_build_object('outcome',left(e.outcome,48),'imported',e.imported)
 from gewerkora_v2.rge_import_runs e where e.created_at>=cutoff
 union all select 'occ/source/'||e.id,'Quellen-Compliance','security','source/'||e.id,e.created_at,null,e.actor,e.operation,
  'Quellenrichtlinie aktualisiert','recorded',jsonb_build_object('operation',left(e.operation,48),'policy_version',e.policy_version)
 from gewerkora_v2.source_policy_events e where e.created_at>=cutoff
 union all select 'occ/cron/'||c.runid||'/start','Supabase Zeitplan','system','cron/'||c.runid,c.start_time,null,null,'start',
  'Zeitplan gestartet',case when c.status='running' and c.end_time is null then 'running' else 'recorded' end,jsonb_build_object('service',c.jobname)
 from recent_cron c where c.start_time is not null
 union all select 'occ/cron/'||c.runid||'/end','Supabase Zeitplan','system','cron/'||c.runid,c.end_time,null,null,'finish',
  case when c.status='succeeded' then 'Zeitplan technisch beendet' else 'Zeitplan: '||left(c.status,40) end,
  case when c.status='succeeded' then 'done' when c.status='failed' then 'error' else 'recorded' end,
  jsonb_build_object('service',c.jobname,'run_status',c.status,'duration_ms',greatest(0,round(extract(epoch from c.end_time-c.start_time)*1000)::bigint))
 from recent_cron c where c.end_time is not null
), supplemental as (
 select jsonb_strip_nulls(jsonb_build_object('id',n.eid,'ts',n.ts,'source',n.source,'trace',n.trace,'area',n.area,'op',n.op,'label',n.label,'state',n.state,
 'mode','test','job',v.id,'code',v.code,'detail',n.detail||jsonb_strip_nulls(jsonb_build_object('inquiry_code',v.inquiry,'order_code',v.order_no)),
 'person',case when n.who=a then 'Inhaber' when s.user_id is not null then left(s.display_name,48) when n.who is not null then 'Intern' else 'System' end)) as event
 from normalized n left join visible_jobs v on n.job=v.id left join gewerkora_v2.staff_members s on s.user_id=n.who and s.active
 where n.ts is not null and (n.job is null or v.id is not null)
), combined as materialized (
 select event from legacy union all select event from supplemental
), ranked as (
 select event,row_number() over(partition by event->>'area' order by (event->>'ts')::timestamptz desc,event->>'id' desc) as n from combined
), bounded as (
 select event from ranked where n<=180 order by (event->>'ts')::timestamptz desc,event->>'id' desc limit 1000
), cron_current as (
 select j.jobname,j.active,r.status,r.start_time,r.end_time from cron.job j
 left join lateral (select d.status,d.start_time,d.end_time from cron.job_run_details d where d.jobid=j.jobid order by d.start_time desc nulls last,d.runid desc limit 1) r on true
 where j.jobname like 'gw-%'
), counts as (
 select jsonb_build_object(
  'rules350',(select count(*) from rules350 where enabled),
  'rules640',(select count(*) from rules640 where actor=a and enabled),
  'legacy_rules',(select count(*) from automation_rules where enabled),
  'workflow_settings',(select count(*) from workflow_auto_settings where enabled),
  'paused',(select stopped from switch350 where singleton),
  'cron_registered',(select count(*) from cron_current),'cron_enabled',(select count(*) from cron_current where active),
  'cron_running',(select count(*) from cron_current where active and status='running' and end_time is null),
  'cron_failed_last',(select count(*) from cron_current where active and status='failed'),
  'workflow_open',(select count(*) from inbox350 i where state='open' and (job is null or exists(select from visible_jobs v where v.id=i.job))),
  'workflow_error',(select count(*) from inbox350 i where state='error' and (job is null or exists(select from visible_jobs v where v.id=i.job))),
  'workflow_escalated',(select count(*) from inbox350 i where state='open' and escalated is not null and (job is null or exists(select from visible_jobs v where v.id=i.job))),
  'growth_waiting',(select count(*) from actions640 x where actor=a and state in ('queued','retry') and (job is null or exists(select from visible_jobs v where v.id=x.job))),
  'growth_errors',(select count(*) from actions640 x where actor=a and state='error' and (job is null or exists(select from visible_jobs v where v.id=x.job)))
 ) summary
)
select jsonb_build_object('events',coalesce((select jsonb_agg(event order by (event->>'ts')::timestamptz desc,event->>'id' desc) from bounded),'[]'::jsonb),
 'summary',(select summary from counts),'services',coalesce((select jsonb_agg(to_jsonb(c) order by jobname) from cron_current c),'[]'::jsonb),
 'clock',p_base->'clock','limited',coalesce((p_base->>'limited')::boolean,false) or (select count(*) from combined)>(select count(*) from bounded),
 'legacy_limited',coalesce((p_base->>'limited')::boolean,false),
 'cron_limited',(select count(*)=220 from recent_cron))
$$;
revoke all on function gewerkora_erp.occ656_collect(jsonb,uuid,timestamptz) from public,anon,authenticated,service_role;

create or replace function public.gw_occ656(known text default '') returns jsonb
language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare b jsonb; out656 jsonb; stamp text; a uuid:=auth.uid();
begin
 -- This checks owner, MFA, current session/action lease and does not extend idle expiry.
 b:=public.gw_live520('');
 if b->>'staging' is distinct from 'true' or a is null then raise exception 'OCC access' using errcode='42501';end if;
 out656:=gewerkora_erp.occ656_collect(b,a,now()-interval '7 days');
 stamp:=md5(out656::text);
 return jsonb_build_object('version',stamp,'server',now(),'topic',b->>'topic','staging',true)
  ||case when stamp=known then '{"unchanged":true}'::jsonb else out656 end;
end $$;
revoke all on function public.gw_occ656(text) from public,anon,authenticated,service_role;
grant execute on function public.gw_occ656(text) to authenticated;

-- The optional provider endpoint must recheck the same owner lease before fetching external sources.
create or replace function public.gw_occ656_access() returns boolean
language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=auth.uid(); sid uuid;
begin
 if a is null or a is distinct from gewerkora_erp.owner350() then raise exception 'OCC access' using errcode='42501';end if;
 sid:=gewerkora_admin_security.owner_session();
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true'
 or not exists(select from gewerkora_admin_security.action_leases where session_id=sid and actor_id=a and last_activity>now()-interval '15 minutes' and opened_at>now()-interval '8 hours')
 then raise exception 'OCC access' using errcode='42501';end if;
 return true;
end $$;
revoke all on function public.gw_occ656_access() from public,anon,authenticated,service_role;
grant execute on function public.gw_occ656_access() to authenticated;
