CREATE OR REPLACE FUNCTION public.gw_v36_operations(p_actor uuid, p_action text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare jid uuid; tid uuid; out jsonb; d date; st text; pr text; q text; p integer; f text; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 perform require_owner(p_actor);
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>16000 then raise exception 'Invalid data';end if;
 if p_action='summary' then
 return jsonb_build_object('cases',(select count(*) from jobs where kind in ('request','sos','direct')),
 'new',(select count(*) from jobs j left join case_work w on w.job_id=j.id where j.kind in ('request','sos','direct') and j.status='pending' and coalesce(w.stage,'new')='new'),
 'sos',(select count(*) from jobs j left join case_work w on w.job_id=j.id where j.kind='sos' and j.status in ('pending','open','selection','approved') and coalesce(w.stage,'new')<>'done'),
 'due',(select count(*) from case_work w join jobs j on j.id=w.job_id where w.followup_on<=today and w.stage<>'done' and j.status not in ('rejected','expired')),
 'tasks',(select count(*) from case_tasks where done_at is null),
 'overdue_tasks',(select count(*) from case_tasks where done_at is null and due_on<today),
 'candidates',(select count(*) from case_candidates),
 'companies',(select count(*) from companies),
 'guest_requests',(select count(*) from request_contacts));
 elsif p_action='cases' then
 q:=lower(left(coalesce(p_data->>'query',''),100));f:=coalesce(p_data->>'filter','all');p:=greatest(1,least(10000,coalesce((p_data->>'page')::int,1)));
 if f not in ('all','sos','due','new','active','done','red','yellow','green','grey') or coalesce(p_data->>'scope','all') not in ('all','inquiries','orders','converted') then raise exception 'Invalid filter';end if;
 return (with base as (
 select j.id,j.title,j.kind,j.sector,j.region,j.status,j.budget_cents,j.fee_bps,j.created_at,gewerkora_erp.case_number_info(j.id) numbers,gewerkora_erp.is_pilot_case(j.id) pilot,coalesce(w.stage,'new') stage,coalesce(w.priority,case when j.kind='sos' then 'urgent' else 'normal' end) priority,w.next_action,w.followup_on,
 (select count(*) from case_tasks t where t.job_id=j.id and t.done_at is null) open_tasks,
 (select count(*) from case_tasks t where t.job_id=j.id and t.done_at is null and t.due_on<=today) due_tasks
 from jobs j left join case_work w on w.job_id=j.id
 where j.kind in ('request','sos','direct') and (coalesce(p_data->>'scope','all')='all' or (p_data->>'scope'='inquiries' and gewerkora_erp.case_number_info(j.id)->>'order_number' is null) or (p_data->>'scope' in ('orders','converted') and gewerkora_erp.case_number_info(j.id)->>'order_number' is not null)) and (q='' or position(q in lower(j.title||' '||j.region||' '||j.sector))>0 or position(q in lower(gewerkora_erp.case_number_info(j.id)::text))>0 or exists(select 1 from request_contacts rc where rc.job_id=j.id and position(q in lower(coalesce(rc.contact_name,'')||' '||coalesce(rc.contact_email,'')))>0))
 ), classified as (select b.*,case when status='disputed' or due_tasks>0 then 'red' when status in ('rejected','expired') and open_tasks=0 then 'grey' when stage='done' and open_tasks=0 then 'green' when (followup_on<=today and stage<>'done') or (stage<>'done' and (priority='urgent' or (kind='sos' and status in ('pending','open','selection','approved')))) then 'red' else 'yellow' end as traffic from base b),
 matched as (select * from classified where f='all' or f=traffic or f='sos' and kind='sos' or f='due' and (due_tasks>0 or followup_on<=today and stage<>'done') or f='new' and stage='new' and status='pending' or f='active' and traffic in ('red','yellow') or f='done' and traffic in ('green','grey')),
 page_rows as (select * from matched order by case traffic when 'red' then 0 when 'yellow' then 1 when 'green' then 2 else 3 end, (followup_on<=today and stage<>'done') desc nulls last,due_tasks desc,case priority when 'urgent' then 0 when 'high' then 1 when 'normal' then 2 else 3 end,created_at desc,id limit 40 offset (p-1)*40)
 select jsonb_build_object('total',(select count(*) from matched),'page',p,'traffic_counts',(select jsonb_build_object('red',count(*) filter(where traffic='red'),'yellow',count(*) filter(where traffic='yellow'),'green',count(*) filter(where traffic='green'),'grey',count(*) filter(where traffic='grey')) from classified),'items',coalesce((select jsonb_agg(to_jsonb(x)) from page_rows x),'[]')));
 elsif p_action='tasks' then
 return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select t.id,t.job_id,t.title,t.due_on,t.done_at,t.created_at,j.title job_title,a.state assignment_state from case_tasks t left join jobs j on j.id=t.job_id left join staff_assignments a on a.task_id=t.id order by (t.done_at is not null),t.due_on nulls last,t.created_at desc limit 200)x);
 elsif p_action='companies' then
 q:=lower(left(coalesce(p_data->>'query',''),100));p:=greatest(1,least(10000,coalesce((p_data->>'page')::int,1)));
 return (with matched as(select c.id,c.name,c.sector,c.region,c.review_status,c.created_at,k.email,k.phone from companies c left join company_contacts k on k.company_id=c.id where q='' or position(q in lower(c.name||' '||c.region||' '||c.sector))>0),rows as(select * from matched order by created_at desc,id limit 40 offset (p-1)*40) select jsonb_build_object('total',(select count(*) from matched),'page',p,'items',coalesce((select jsonb_agg(to_jsonb(x)) from rows x),'[]')));
 elsif p_action='finance' then
 return (select jsonb_build_object('commissions',coalesce((select jsonb_agg(to_jsonb(x)) from (select status,currency,count(*) count,sum(amount_cents) cents from commissions group by status,currency)x),'[]'),'recent',coalesce((select jsonb_agg(to_jsonb(x)) from(select c.id,c.job_id,j.title,c.amount_cents,c.currency,c.status,c.paid_at from commissions c join jobs j on j.id=c.job_id order by c.created_at desc limit 100)x),'[]'),'verified_billing',false));
 elsif p_action in ('task_done','task_reopen','candidate_status') then
 tid:=(p_data->>'id')::uuid;
 if p_action='candidate_status' then
 update case_candidates set status=p_data->>'status' where id=tid returning job_id into jid;
 else update case_tasks set done_at=case when p_action='task_done' then now() else null end where id=tid returning job_id into jid;end if;
 if not found then raise exception 'Not found';end if;
 insert into audit_log(actor,action,entity_id) values(p_actor,'ops.'||p_action,tid);
 return jsonb_build_object('ok',true);
 end if;
 jid:=nullif(p_data->>'job_id','')::uuid;
 if jid is not null and not exists(select 1 from jobs where id=jid and kind in ('request','sos','direct')) then raise exception 'Not a case';end if;
 if jid is null and p_action<>'task_add' then raise exception 'Case required';end if;
 if p_action='case' then
 return (select jsonb_build_object('job',jsonb_build_object('id',j.id,'title',j.title,'kind',j.kind,'region',j.region,'sector',j.sector,'status',j.status,'description',j.public_description,'budget_cents',j.budget_cents,'fee_bps',j.fee_bps,'pilot',gewerkora_erp.is_pilot_case(j.id)),'work',jsonb_build_object('stage',coalesce(w.stage,'new'),'priority',coalesce(w.priority,case when j.kind='sos' then 'urgent' else 'normal' end),'next_action',coalesce(w.next_action,''),'followup_on',w.followup_on),'contact',jsonb_build_object('name',coalesce(r.contact_name,c.name),'email',coalesce(r.contact_email,k.email),'phone',coalesce(r.contact_phone,k.phone)),'notes',coalesce((select jsonb_agg(to_jsonb(x)) from(select id,body,created_at from case_notes where job_id=jid order by created_at desc limit 100)x),'[]'),'tasks',coalesce((select jsonb_agg(to_jsonb(x)) from(select t.id,t.title,t.due_on,t.done_at,a.state assignment_state from case_tasks t left join staff_assignments a on a.task_id=t.id where t.job_id=jid order by t.done_at nulls first,t.due_on nulls last,t.created_at desc limit 100)x),'[]'),'candidates',coalesce((select jsonb_agg(to_jsonb(x)) from(select id,name,website,contact_hint,status,notes from case_candidates where job_id=jid order by created_at desc limit 100)x),'[]'),'history',coalesce((select jsonb_agg(to_jsonb(x)) from(select action,created_at from audit_log where entity_id=jid order by created_at desc limit 50)x),'[]')) from jobs j left join case_work w on w.job_id=j.id left join request_contacts r on r.job_id=j.id left join companies c on c.id=j.company_id left join company_contacts k on k.company_id=c.id where j.id=jid);
 elsif p_action='case_save' then
 st:=p_data->>'stage';pr:=p_data->>'priority';d:=nullif(p_data->>'followup_on','')::date;
 insert into case_work(job_id,stage,priority,next_action,followup_on,updated_by) values(jid,st,pr,coalesce(p_data->>'next_action',''),d,p_actor) on conflict(job_id) do update set stage=excluded.stage,priority=excluded.priority,next_action=excluded.next_action,followup_on=excluded.followup_on,updated_at=now(),updated_by=p_actor;
 elsif p_action='note_add' then
 insert into case_notes(job_id,body,actor) values(jid,btrim(p_data->>'body'),p_actor);
 elsif p_action='task_add' then
 insert into case_tasks(job_id,title,due_on,created_by) values(jid,btrim(p_data->>'title'),nullif(p_data->>'due_on','')::date,p_actor);
 elsif p_action='candidate_add' then
 insert into case_candidates(job_id,name,website,contact_hint,notes,created_by) values(jid,btrim(p_data->>'name'),coalesce(p_data->>'website',''),coalesce(p_data->>'contact_hint',''),coalesce(p_data->>'notes',''),p_actor);
 else raise exception 'Unknown action';end if;
 insert into audit_log(actor,action,entity_id) values(p_actor,'ops.'||p_action,jid);
 return jsonb_build_object('ok',true);
end $function$;