-- A single scoped read for navigation and the actionable work list.
create table gewerkora_erp.dates110 (
 id uuid primary key default gen_random_uuid(), person uuid not null, title text not null check(length(trim(title)) between 1 and 150),
 day date not null, at_time time, shared boolean not null default false, state text not null check(state in ('pending','confirmed','done','cancelled')),
 rev integer not null default 1, updated timestamptz not null default now());
create index dates110_person on gewerkora_erp.dates110(person,day);
alter table gewerkora_erp.dates110 enable row level security;
revoke all on gewerkora_erp.dates110 from public,anon,authenticated,service_role;

create function gewerkora_erp.work110(p_op text,p_data jsonb)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare
 a uuid:=auth.uid(); own boolean; leader boolean:=false; sid uuid;
 today date:=(now() at time zone 'Europe/Berlin')::date;
 result jsonb:='[]'; more jsonb; team jsonb:='[]'; picked uuid;
begin
 if a is null or not exists(select from gewerkora_v2.settings where singleton and staging_enabled) then raise exception 'Login required' using errcode='42501';end if;
 own:=exists(select from gewerkora_v2.owner_identity where singleton and user_id=a);
 if own then
 -- Background polling must never renew a lease.
 sid:=gewerkora_admin_security.owner_session();
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true'
 or not exists(select from gewerkora_admin_security.action_leases where session_id=sid and actor_id=a and last_activity>now()-interval '15 minutes' and opened_at>now()-interval '8 hours')
 then raise exception 'Action session locked' using errcode='42501';end if;
 else
 if not exists(select from gewerkora_v2.staff_members m left join gewerkora_erp.team26 t on t.uid=m.user_id where m.user_id=a and m.active and coalesce(t.cfg->>'enabled','true')='true')
 then raise exception 'Staff access required' using errcode='42501';end if;
 leader:=exists(select from gewerkora_erp.team26 where uid=a and released and passed and cfg->>'leader'='true' and cfg->>'enabled'='true');
 end if;
 if p_op='create' then
 insert into gewerkora_erp.dates110(person,title,day,at_time,state,shared) values(a,trim(p_data->>'title'),(p_data->>'day')::date,nullif(p_data->>'time','')::time,'pending',coalesce(p_data->>'shared'='on',false)) returning id into picked;
 elsif p_op in ('confirmed','done','cancelled') then
 update gewerkora_erp.dates110 set state=p_op,rev=rev+1,updated=now()
 where person=a and id=(p_data->>'id')::uuid and rev=(p_data->>'rev')::int and state in ('pending','confirmed') and state<>p_op returning id into picked;
 if not found then raise exception 'Version changed';end if;
 elsif p_op is distinct from 'read' then raise exception 'Invalid operation';end if;
 select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('k','dates','id',id,'title',title,'day',day,'time',to_char(at_time,'HH24:MI'),'state',state,'rev',rev,'mine',true))),'[]')
 into result from gewerkora_erp.dates110 where person=a and (state in ('pending','confirmed') or updated>=today-90);
 if own or leader then
 select result||coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('k','dates','id',d.id,'title',m.display_name||' · '||d.title,'day',d.day,'time',to_char(d.at_time,'HH24:MI'),'state',d.state,'flag','shared','mine',false))),'[]')
 into result from gewerkora_erp.dates110 d join gewerkora_v2.staff_members m on m.user_id=d.person and m.active
 where d.person<>a and d.shared and d.state in ('pending','confirmed') and (own or gewerkora_erp.scope26(a,d.person));
 end if;
 select result||coalesce(jsonb_agg(jsonb_build_object('k','dm','id',m.id,'title','Ungelesene Direktnachricht','mine',true)),'[]')
 into result from gewerkora_erp.direct_messages m where recipient=a and not exists(select from gewerkora_erp.direct_message_reads r where r.actor_id=a and r.message_id=m.id);
 if own or leader then
 select coalesce(jsonb_agg(to_jsonb(h) order by h.n desc,h.name),'[]') into team from (
 select m.display_name as name,m.user_id as uid,count(t.id) n,count(t.id) filter(where t.due_on<today) late,count(t.id) filter(where t.due_on=today) due
 from gewerkora_v2.staff_members m left join gewerkora_v2.staff_assignments sa on sa.assignee=m.user_id and sa.state in ('assigned','in_progress','returned')
 left join gewerkora_v2.case_tasks t on t.id=sa.task_id and t.done_at is null
 where m.active and (own or gewerkora_erp.scope26(a,m.user_id)) group by m.user_id,m.display_name) h;
 end if;
 if not own then
 select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('k',case sa.state when 'submitted' then 'review' when 'accepted' then 'done' else 'all' end,'id',t.id,
 'title',coalesce(nullif(sa.brief,''),'Zugewiesene Aufgabe'),'day',t.due_on,'mine',true,'state',sa.state,'completed',case when sa.state='accepted' then (sa.updated_at at time zone 'Europe/Berlin')::date end))),'[]')
 into more from gewerkora_v2.staff_assignments sa join gewerkora_v2.case_tasks t on t.id=sa.task_id
 where sa.assignee=a and (sa.state='submitted' or (sa.state='accepted' and sa.updated_at>=today-90) or (sa.state in ('assigned','in_progress','returned') and t.done_at is null));
 result:=result||more;
 select result||coalesce(jsonb_agg(jsonb_build_object('k','staffbill','id',q.id,'title','Rechnung zur Prüfung','mine',true,'flag','review')),'[]')
 into result from gewerkora_erp.bills100 q where q.state='review' and q.doc->>'reviewer'=a::text and exists(select from gewerkora_erp.reviewers100(q.job) where uid=a);
 else
 with cases as materialized (
 select j.id,j.title,j.kind,j.created_at,w.followup_on,w.next_action,w.priority,w.stage,n.code,coalesce(u.person,a) person
 from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id
 left join gewerkora_erp.case_numbers n on n.job_id=j.id and n.kind='order'
 left join gewerkora_erp.assign26 u on u.job=j.id and u.phase=0
 where j.kind in ('request','direct','sos') and j.status not in ('cancelled','closed','rejected','deleted')
 and coalesce(w.stage,'new')<>'done' and not exists(select from gewerkora_erp.case_list_disposition d where d.job_id=j.id and d.state<>'active')
 ), items(k,id,title,day,job,tab,person,flag) as (
 select case when code is null then 'cases' else 'orders' end,id::text,concat_ws(' · ',code,title),null::date,id,'process',person,case when priority='urgent' then 'urgent' when coalesce(stage,'new')='new' then 'new' end from cases
 union all select 'erp_sos',id::text,title,null,id,'process',person,'urgent' from cases where kind='sos'
 union all select 'follow',id::text,concat_ws(' · ',title,nullif(next_action,'')),followup_on,id,'overview',person,null from cases where followup_on is not null
 union all select case when t.done_at is not null then 'completed' else 'tasks' end,t.id::text,t.title,case when t.done_at is null then t.due_on else today end,t.job_id,'tasks',coalesce(sa.assignee,a),case when sa.state='submitted' then 'check' end
 from gewerkora_v2.case_tasks t left join gewerkora_v2.staff_assignments sa on sa.task_id=t.id where t.done_at is null or (t.done_at at time zone 'Europe/Berlin')::date=today
 union all select 'dates','entry-'||e.id,e.title,e.event_on,e.job_id,'communication',c.person,'fixed' from gewerkora_erp.case_entries e join cases c on c.id=e.job_id where e.kind='appointment' and e.event_on>=today
 union all select 'dates',s.job_id::text||v.label,c.title||' · '||v.label,v.day,s.job_id,'budget',c.person,'fixed' from gewerkora_erp.process_schedules s join cases c on c.id=s.job_id cross join lateral (values('Beginn',s.start_on),('Ende',s.end_on))v(label,day) where v.day>=today
 union all select 'dates',s.entry_id::text,s.title,s.due_on,s.job_id,'budget',c.person,null from (select distinct on(job_id,entry_id) * from gewerkora_erp.project_control_events order by job_id,entry_id,id desc)s join cases c on c.id=s.job_id where s.state in ('open','review') and s.due_on is not null
 union all select 'notifications',id::text,kind,null,job_id,'overview',a,'new' from gewerkora_v2.owner_notifications where read_at is null
 union all select 'erp_documents',v.document_id::text,v.title,null,v.job_id,'documents',c.person,null from (select distinct on(document_id) job_id,document_id,title,state from gewerkora_erp.order_doc_versions order by document_id,id desc)v join cases c on c.id=v.job_id where v.state='draft'
 union all select 'erp_support',t.id::text,t.title,null,t.job_id,'support',a,case when t.priority='urgent' then 'urgent' end from gewerkora_erp.support_tickets t where coalesce((select state from gewerkora_erp.support_events e where e.ticket_id=t.id order by e.id desc limit 1),'open')<>'resolved'
 union all select 'erp_mail',id::text,coalesce(subject,'E-Mail'),null,null,null,a,'new' from gewerkora_erp.mail_intake_test where assigned_job is null
 union all select 'approval_review',id::text,coalesce(num,doc->>'project','Entwurf #'||id),case when state='sent' and paid<gross-credit then due end,job,'finance',actor,
 case when paid>gross-credit then 'refund' when dispute then 'dispute' when state='sent' and paid=gross-credit then 'commission' else state end
 from gewerkora_erp.bills100 where actor=a and (state in ('draft','review','approved','rejected') or paid>gross-credit or state='sent' and (dispute or paid<>gross-credit or settled is null))
 union all select 'erp_hr',id::text,kind,start_on,null,null,a,null from gewerkora_erp.hr_requests h where not exists(select from gewerkora_erp.hr_decisions d where d.request_id=h.id)
 union all select 'r26_people',m.user_id::text,m.display_name,null,null,null,a,null from gewerkora_v2.staff_members m left join gewerkora_erp.team26 z on z.uid=m.user_id where m.active and not coalesce(z.released,false)
 union all select 'files',f.id::text,concat_ws(' · ',m.display_name,f.kind),f.expires,null,null,a,null from gewerkora_erp.files26 f join gewerkora_v2.staff_members m on m.user_id=f.person and m.active where f.state='geprüft' and f.expires<=today+30
 union all select 'erp_directory',d.partner::text,p.name,d.valid,null,null,a,null from gewerkora_erp.directory55 d join gewerkora_erp.partner_master p on p.id=d.partner where not d.blocked and (not d.verified or d.valid<=today+30)
 union all select 'registrations',account::text,company,null,null,null,a,'new' from gewerkora_erp.requests55 where partner is null
 union all select 'bids',i.lot::text||':'||i.partner::text,l.title,i.valid,l.job,'offers',a,null from gewerkora_erp.invites55 i join gewerkora_erp.lots55 l on l.id=i.lot where i.state='Angebot' and l.cancelled is null and i.valid>=today
 union all select 'erp_tenders55',id::text,title,deadline,job,'offers',a,null from gewerkora_erp.lots55 where cancelled is null and deadline>=today
 union all select 'erp_marketing',z->>'id',z->>'name',case when z->>'end' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then (z->>'end')::date end,null,null,a,'active' from jsonb_array_elements((select snapshot->'ads' from gewerkora_erp.marketing_versions order by rev desc limit 1))z where z->>'status'='Online'
 )
 select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('k',k,'id',id,'title',left(title,180),'day',day,'job',job,'tab',tab,'who',person,'mine',person=a,'flag',flag))),'[]') into more from items;
 result:=result||more;
 end if;
 return jsonb_build_object('owner',own,'today',today,'rows',result,'team',team,'leader',leader,'saved',picked);
end $$;
revoke all on function gewerkora_erp.work110(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.work110(text,jsonb) to authenticated;
create function public.gw_work110(p_op text,p_data jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $$ select gewerkora_erp.work110(p_op,p_data) $$;
revoke all on function public.gw_work110(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_work110(text,jsonb) to authenticated;
notify pgrst,'reload schema';
