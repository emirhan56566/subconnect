create table gewerkora_v2.staff_members(
 user_id uuid primary key references auth.users(id) on delete cascade,
 display_name text not null check(length(btrim(display_name)) between 1 and 120),
 role text not null check(role in ('researcher','coordinator')),
 active boolean not null default true,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
create table gewerkora_v2.staff_assignments(
 task_id uuid primary key references gewerkora_v2.case_tasks(id) on delete cascade,
 assignee uuid not null references gewerkora_v2.staff_members(user_id),
 brief text not null check(length(btrim(brief)) between 1 and 1500),
 state text not null default 'assigned' check(state in ('assigned','in_progress','submitted','accepted','returned')),
 result text not null default '' check(length(result)<=2000),
 candidate_name text not null default '' check(length(candidate_name)<=160),
 candidate_website text not null default '' check(length(candidate_website)<=500),
 feedback text not null default '' check(length(feedback)<=500),
 updated_at timestamptz not null default now()
);
create index staff_assignments_actor_idx on gewerkora_v2.staff_assignments(assignee,state);
alter table gewerkora_v2.staff_members enable row level security;
alter table gewerkora_v2.staff_assignments enable row level security;
revoke all on gewerkora_v2.staff_members,gewerkora_v2.staff_assignments from public,anon,authenticated;
grant select,insert,update on gewerkora_v2.staff_members,gewerkora_v2.staff_assignments to service_role;
grant select(is_anonymous) on auth.users to service_role;
create function public.gw_v37_team(p_actor uuid,p_action text,p_data jsonb default '{}') returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare is_owner boolean; staff_role text; target uuid; task uuid; jid uuid; d jsonb; q text; p int; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>14000 then raise exception 'Invalid data';end if;
 is_owner:=exists(select 1 from owner_identity where user_id=p_actor);
 select role into staff_role from staff_members where user_id=p_actor and active;
 if p_action='identity' then return jsonb_build_object('owner',is_owner,'staff_role',staff_role);end if;
 if p_action in ('my_tasks','start','submit') then
  if staff_role is null then raise exception 'Staff access required';end if;
  if p_action='my_tasks' then
   return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select a.task_id,a.brief,a.state,a.result,a.feedback,a.candidate_name,a.candidate_website,t.due_on from staff_assignments a join case_tasks t on t.id=a.task_id where a.assignee=p_actor order by (a.state='accepted'),t.due_on nulls last,a.updated_at desc limit 200)x);
  end if;
  task:=(p_data->>'task_id')::uuid;
  if p_action='start' then
   update staff_assignments set state='in_progress',updated_at=now() where task_id=task and assignee=p_actor and state in ('assigned','returned');
  else
   if coalesce(length(btrim(p_data->>'result')),0) not between 1 and 2000 then raise exception 'Result required';end if;
   if staff_role<>'researcher' and (coalesce(p_data->>'candidate_name','')<>'' or coalesce(p_data->>'candidate_website','')<>'') then raise exception 'Research role required';end if;
   update staff_assignments set state='submitted',result=btrim(p_data->>'result'),candidate_name=coalesce(p_data->>'candidate_name',''),candidate_website=coalesce(p_data->>'candidate_website',''),updated_at=now() where task_id=task and assignee=p_actor and state in ('assigned','in_progress','returned');
  end if;
  if not found then raise exception 'Assignment not available';end if;
  insert into audit_log(actor,action,entity_id) values(p_actor,'team.'||p_action,task);
  return jsonb_build_object('ok',true);
 end if;
 perform require_owner(p_actor);
 if p_action='members' then
  return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select s.user_id,s.display_name,s.role,s.active,u.email,(select count(*) from staff_assignments a where a.assignee=s.user_id and a.state<>'accepted') open_assignments from staff_members s join auth.users u on u.id=s.user_id order by s.active desc,s.display_name limit 200)x);
 elsif p_action='grant' then
  select id into strict target from auth.users where lower(email)=lower(btrim(p_data->>'email')) and email_confirmed_at is not null and not coalesce(is_anonymous,false);
  if exists(select 1 from owner_identity where user_id=target) or exists(select 1 from cloud_testers where user_id=target) or exists(select 1 from companies where user_id=target) then raise exception 'Use a separate staff account';end if;
  if (select count(*) from staff_members where active)>=50 and not exists(select 1 from staff_members where user_id=target and active) then raise exception 'Staff limit';end if;
  insert into staff_members(user_id,display_name,role) values(target,btrim(p_data->>'display_name'),p_data->>'role') on conflict(user_id) do update set display_name=excluded.display_name,role=excluded.role,active=true,updated_at=now();
 elsif p_action='revoke' then
  target:=(p_data->>'user_id')::uuid;update staff_members set active=false,updated_at=now() where user_id=target;if not found then raise exception 'Not found';end if;
 elsif p_action='assignments' then
  return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select t.id task_id,t.title,t.due_on,t.done_at,a.assignee,a.brief,a.state,a.result,a.feedback,a.candidate_name,a.candidate_website,s.display_name,s.active,j.title job_title from case_tasks t left join staff_assignments a on a.task_id=t.id left join staff_members s on s.user_id=a.assignee left join jobs j on j.id=t.job_id order by (t.done_at is not null),t.due_on nulls last,t.created_at desc limit 200)x);
 elsif p_action='assign' then
  task:=(p_data->>'task_id')::uuid;target:=(p_data->>'assignee')::uuid;
  if not exists(select 1 from staff_members where user_id=target and active) then raise exception 'Active staff required';end if;
  if not exists(select 1 from case_tasks where id=task and done_at is null) then raise exception 'Open task required';end if;
  insert into staff_assignments(task_id,assignee,brief) values(task,target,btrim(p_data->>'brief')) on conflict(task_id) do update set assignee=excluded.assignee,brief=excluded.brief,state='assigned',result='',candidate_name='',candidate_website='',feedback='',updated_at=now() where staff_assignments.state not in ('submitted','accepted');
  if not found then raise exception 'Review submitted work first';end if;
 elsif p_action in ('accept','return') then
  task:=(p_data->>'task_id')::uuid;
  update staff_assignments set state=case when p_action='accept' then 'accepted' else 'returned' end,feedback=coalesce(p_data->>'feedback',''),updated_at=now() where task_id=task and state='submitted' returning to_jsonb(staff_assignments.*) into d;
  if not found then raise exception 'Submission required';end if;
  if p_action='accept' then
   update case_tasks set done_at=now() where id=task returning job_id into jid;
   if jid is not null and coalesce(d->>'candidate_name','')<>'' then
    insert into case_candidates(job_id,name,website,notes,created_by) values(jid,d->>'candidate_name',coalesce(d->>'candidate_website',''),left(d->>'result',1000),p_actor);
   end if;
  end if;
 elsif p_action='notifications' then
  return jsonb_build_object('submissions',(select count(*) from staff_assignments where state='submitted'),'inactive_assignments',(select count(*) from staff_assignments a join staff_members s on s.user_id=a.assignee where not s.active and a.state<>'accepted'),'due_tasks',(select count(*) from case_tasks where done_at is null and due_on<=today),'due_cases',(select count(*) from case_work where stage<>'done' and followup_on<=today),'new_requests',(select count(*) from jobs j left join case_work w on w.job_id=j.id where j.kind in ('request','sos','direct') and j.status='pending' and coalesce(w.stage,'new')='new'));
 elsif p_action='customers' then
  q:=lower(left(coalesce(p_data->>'query',''),100));p:=greatest(1,least(10000,coalesce((p_data->>'page')::int,1)));
  return (with matched as(select j.id job_id,j.title,j.region,j.kind,j.status,j.created_at,r.contact_name,r.contact_email,r.contact_phone from request_contacts r join jobs j on j.id=r.job_id where j.kind in ('request','sos','direct') and (q='' or position(q in lower(coalesce(r.contact_name,'')||' '||coalesce(r.contact_email,'')||' '||j.title||' '||j.region))>0)),rows as(select * from matched order by created_at desc,job_id limit 40 offset (p-1)*40) select jsonb_build_object('total',(select count(*) from matched),'page',p,'items',coalesce((select jsonb_agg(to_jsonb(x)) from rows x),'[]')));
 elsif p_action='matches' then
  jid:=(p_data->>'job_id')::uuid;
  if not exists(select 1 from jobs where id=jid and kind in ('request','sos','direct')) then raise exception 'Not a case';end if;
  return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select c.id,c.name,c.sector,c.region,k.email,k.phone,(lower(btrim(c.region))=lower(btrim(j.region))) region_match from jobs j join companies c on c.sector=j.sector and c.review_status='approved' left join company_contacts k on k.company_id=c.id where j.id=jid and c.id is distinct from j.company_id order by (lower(btrim(c.region))=lower(btrim(j.region))) desc,c.name limit 50)x);
 elsif p_action='add_match' then
  jid:=(p_data->>'job_id')::uuid;target:=(p_data->>'company_id')::uuid;
  if not exists(select 1 from jobs where id=jid and kind in ('request','sos','direct')) then raise exception 'Not a case';end if;
  perform pg_advisory_xact_lock(hashtextextended(jid::text||target::text,0));
  insert into case_candidates(job_id,name,contact_hint,notes,created_by)
   select jid,c.name,left(concat_ws(' · ',k.email,k.phone),300),'Interner Branchenabgleich; Verfügbarkeit nicht bestätigt.',p_actor from companies c join jobs j on j.id=jid and j.sector=c.sector left join company_contacts k on k.company_id=c.id where c.id=target and c.review_status='approved' and c.id is distinct from j.company_id and not exists(select 1 from case_candidates z where z.job_id=jid and lower(z.name)=lower(c.name));
  if not found then return jsonb_build_object('ok',true,'added',false);end if;
 else raise exception 'Unknown team action';end if;
 insert into audit_log(actor,action,entity_id) values(p_actor,'team.'||p_action,coalesce(task,jid,target));
 return jsonb_build_object('ok',true);
end $$;
revoke all on function public.gw_v37_team(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.gw_v37_team(uuid,text,jsonb) to service_role;
