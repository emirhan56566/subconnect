-- Independent inquiry and order numbering; legacy GW case references remain unchanged.
create table gewerkora_erp.case_number_counters(
 kind text not null check(kind in ('inquiry','order')),
 number_year integer not null check(number_year between 2000 and 9999),
 last_number bigint not null check(last_number>0),
 primary key(kind,number_year)
);
create table gewerkora_erp.case_numbers(
 job_id uuid not null references gewerkora_v2.jobs(id),
 kind text not null check(kind in ('inquiry','order')),
 number_year integer not null check(number_year between 2000 and 9999),
 serial bigint not null check(serial>0),
 code text generated always as ((case when kind='inquiry' then 'AN-' else 'AU-' end)||number_year::text||'-'||lpad(serial::text,greatest(6,length(serial::text)),'0')) stored,
 assigned_at timestamptz not null default now(),
 source text not null check(source in ('intake','confirmed_status','owner_conversion','backfill')),
 primary key(job_id,kind),
 unique(kind,number_year,serial),unique(code)
);
alter table gewerkora_erp.case_number_counters enable row level security;
alter table gewerkora_erp.case_numbers enable row level security;
revoke all on gewerkora_erp.case_number_counters,gewerkora_erp.case_numbers from public,anon,authenticated,service_role;
create trigger gw_case_number_immutable before update or delete on gewerkora_erp.case_numbers for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_erp.issue_case_number(p_job uuid,p_kind text,p_source text) returns text
language plpgsql set search_path=pg_catalog as $gw$
declare j gewerkora_v2.jobs%rowtype; code_value text; yr int; seq bigint;
begin
 if p_kind not in ('inquiry','order') or p_kind is null then raise exception 'Invalid number kind';end if;
 select * into strict j from gewerkora_v2.jobs where id=p_job for update;
 if j.kind not in ('request','sos','direct') then raise exception 'Not a mediation case';end if;
 select code into code_value from gewerkora_erp.case_numbers where job_id=p_job and kind=p_kind;
 if found then return code_value;end if;
 if p_kind='order' and not exists(select 1 from gewerkora_erp.case_numbers where job_id=p_job and kind='inquiry') then raise exception 'Inquiry number required first';end if;
 yr:=extract(year from ((case when p_kind='inquiry' then j.created_at else now() end) at time zone 'Europe/Berlin'))::int;
 insert into gewerkora_erp.case_number_counters(kind,number_year,last_number) values(p_kind,yr,1)
 on conflict(kind,number_year) do update set last_number=gewerkora_erp.case_number_counters.last_number+1 returning last_number into seq;
 insert into gewerkora_erp.case_numbers(job_id,kind,number_year,serial,source) values(p_job,p_kind,yr,seq,p_source) returning code into code_value;
 return code_value;
end $gw$;
revoke all on function gewerkora_erp.issue_case_number(uuid,text,text) from public,anon,authenticated,service_role;
create function gewerkora_erp.case_number_trigger() returns trigger
language plpgsql security definer set search_path=pg_catalog as $gw$
begin
 if new.kind in ('request','sos','direct') then
  perform gewerkora_erp.issue_case_number(new.id,'inquiry','intake');
  if new.status in ('contracted','paid','released') then perform gewerkora_erp.issue_case_number(new.id,'order','confirmed_status');end if;
 end if;
 return new;
end $gw$;
revoke all on function gewerkora_erp.case_number_trigger() from public,anon,authenticated,service_role;
create trigger gw_case_number_assign after insert or update of kind,status on gewerkora_v2.jobs for each row execute function gewerkora_erp.case_number_trigger();
-- Existing records in chronological order. Internal completion alone is not order confirmation.
do $gw$ declare j record;begin
 for j in select id,status from gewerkora_v2.jobs where kind in ('request','sos','direct') order by created_at,id loop
  perform gewerkora_erp.issue_case_number(j.id,'inquiry','backfill');
  if j.status in ('contracted','paid','released') then perform gewerkora_erp.issue_case_number(j.id,'order','backfill');end if;
 end loop;
end $gw$;
create function gewerkora_erp.case_number_info(p_job uuid) returns jsonb
language sql stable security definer set search_path=pg_catalog as $gw$
select jsonb_build_object('inquiry_number',max(code) filter(where kind='inquiry'),'order_number',max(code) filter(where kind='order')) from gewerkora_erp.case_numbers where job_id=p_job
$gw$;
revoke all on function gewerkora_erp.case_number_info(uuid) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.case_number_info(uuid) to service_role;
create function gewerkora_erp.numbered_receipt(p_data jsonb) returns jsonb
language sql stable set search_path=pg_catalog as $gw$
select p_data||gewerkora_erp.case_number_info((p_data->>'id')::uuid)
$gw$;
revoke all on function gewerkora_erp.numbered_receipt(jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.numbered_receipt(jsonb) to service_role;
create function gewerkora_erp.case_numbers_read(p_ids uuid[]) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 if p_ids is null or cardinality(p_ids)>100 then raise exception 'Invalid selection';end if;
 return coalesce((select jsonb_object_agg(j.id::text,gewerkora_erp.case_number_info(j.id)) from gewerkora_v2.jobs j where j.id=any(p_ids) and j.kind in ('request','sos','direct')),'{}'::jsonb);
end $gw$;
create function gewerkora_erp.case_order_convert(p_job uuid,p_confirm boolean) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); j gewerkora_v2.jobs%rowtype; existing text;
begin
 if p_confirm is distinct from true then raise exception 'Explicit internal order confirmation required';end if;
 select * into strict j from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if j.status in ('rejected','expired','disputed') then raise exception 'Case not eligible';end if;
 select code into existing from gewerkora_erp.case_numbers where job_id=p_job and kind='order';
 if existing is null then
  perform gewerkora_erp.issue_case_number(p_job,'inquiry','intake');
  perform gewerkora_erp.issue_case_number(p_job,'order','owner_conversion');
  insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),'erp.order.number_assigned',p_job);
 end if;
 return gewerkora_erp.case_number_info(p_job)||jsonb_build_object('recorded',true,'external_action',false,'internal_only',true);
end $gw$;
revoke all on function gewerkora_erp.case_numbers_read(uuid[]),gewerkora_erp.case_order_convert(uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.case_numbers_read(uuid[]),gewerkora_erp.case_order_convert(uuid,boolean) to authenticated;
create function public.gw_erp_case_numbers(p_ids uuid[]) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.case_numbers_read(p_ids) $gw$;
create function public.gw_erp_case_order_convert(p_job uuid,p_confirm boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.case_order_convert(p_job,p_confirm) $gw$;
revoke all on function public.gw_erp_case_numbers(uuid[]),public.gw_erp_case_order_convert(uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_case_numbers(uuid[]),public.gw_erp_case_order_convert(uuid,boolean) to authenticated;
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
 if f not in ('all','sos','due','new','active','done','red','yellow','green','grey') then raise exception 'Invalid filter';end if;
 return (with base as (
 select j.id,j.title,j.kind,j.sector,j.region,j.status,j.budget_cents,j.fee_bps,j.created_at,gewerkora_erp.is_pilot_case(j.id) pilot,coalesce(w.stage,'new') stage,coalesce(w.priority,case when j.kind='sos' then 'urgent' else 'normal' end) priority,w.next_action,w.followup_on,
 (select count(*) from case_tasks t where t.job_id=j.id and t.done_at is null) open_tasks,
 (select count(*) from case_tasks t where t.job_id=j.id and t.done_at is null and t.due_on<=today) due_tasks
 from jobs j left join case_work w on w.job_id=j.id
 where j.kind in ('request','sos','direct') and (q='' or position(q in lower(j.title||' '||j.region||' '||j.sector))>0 or position(q in lower(gewerkora_erp.case_number_info(j.id)::text))>0 or exists(select 1 from request_contacts rc where rc.job_id=j.id and position(q in lower(coalesce(rc.contact_name,'')||' '||coalesce(rc.contact_email,'')))>0))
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
CREATE OR REPLACE FUNCTION public.gw_v311_intake(p_actor uuid, p_action text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare own boolean; code text; g guest_test_codes%rowtype; j uuid; tr text; sec text; z text; em text; ph text; n text; b text; k text; budget bigint; purpose_name text; target uuid;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Invalid data';end if;
 own:=exists(select 1 from owner_identity where user_id=p_actor);
 if p_action in ('create_code','codes','revoke_code','contacts','close_contact','link_legacy') then
  perform require_owner(p_actor);
  if p_action='link_legacy' then
   j:=(p_data->>'job_id')::uuid;em:=lower(btrim(coalesce(p_data->>'email','')));
   if coalesce(length(btrim(p_data->>'evidence')),0) not between 10 and 500 then raise exception 'Documented ownership check required';end if;
   select u.id into strict target from auth.users u join cloud_testers t on t.user_id=u.id where lower(u.email)=em and u.email_confirmed_at is not null and not coalesce(u.is_anonymous,false);
   if not exists(select 1 from legacy_links l join jobs x on x.id=l.job_id join request_contacts c on c.job_id=x.id where l.job_id=j and l.reviewed_at is not null and x.kind in ('request','sos') and lower(btrim(c.contact_email))=em) then raise exception 'Reviewed legacy request and matching verified email required';end if;
   if exists(select 1 from test_request_details where job_id=j) then raise exception 'Already linked';end if;
   insert into test_request_details(job_id,actor,trade,postal_code) values(j,target,'','');
   insert into case_notes(job_id,body,actor) values(j,'Kontozuordnung geprüft: '||btrim(p_data->>'evidence'),p_actor);
   insert into audit_log(actor,action,entity_id) values(p_actor,'customer.legacy_link_verified',j);
   return '{"ok":true}';
  elsif p_action='create_code' then
   purpose_name:=p_data->>'purpose';
   if purpose_name is null or purpose_name not in ('request','contact') then raise exception 'Invalid purpose';end if;
   perform pg_advisory_xact_lock(hashtext('gw311_codes'));
   if (select count(*) from guest_test_codes where revoked_at is null and expires_at>now() and used_at is null)>=30 then raise exception 'Code limit';end if;
   code:=replace(gen_random_uuid()::text,'-','')||replace(gen_random_uuid()::text,'-','');
   insert into guest_test_codes(code_hash,purpose,created_by) values(sha256(convert_to(code,'UTF8')),purpose_name,p_actor);
   return jsonb_build_object('code',code,'purpose',purpose_name,'valid_days',7);
  elsif p_action='codes' then
   return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select id,purpose,created_at,expires_at,used_at,revoked_at,job_id from guest_test_codes order by created_at desc limit 100)x);
  elsif p_action='revoke_code' then
   update guest_test_codes set revoked_at=now() where id=(p_data->>'id')::uuid and revoked_at is null;return '{"ok":true}';
  elsif p_action='contacts' then
   return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select id,name,email,body,status,created_at from contact_inbox order by (status='done'),created_at desc limit 100)x);
  else
   update contact_inbox set status='done' where id=(p_data->>'id')::uuid;return '{"ok":true}';
  end if;
 end if;
 if p_action is null or p_action not in ('submit_guest','guest_status','contact') then raise exception 'Unknown action';end if;
 if p_action='submit_guest' and p_actor is null and p_data->'public_test'='true'::jsonb then return gewerkora_erp.numbered_receipt(gewerkora_v2.public_test_intake(p_data));end if;
 if p_action='contact' and p_actor is not null then
  if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Test access required';end if;
  select email into em from auth.users where id=p_actor and email_confirmed_at is not null;
  if em is null then raise exception 'Verified email required';end if;
  if (select count(*) from contact_inbox where sender=p_actor and created_at>now()-interval '1 day')>=10 then raise exception 'Contact limit';end if;
 else
  code:=lower(btrim(coalesce(p_data->>'code','')));
  if code !~ '^[0-9a-f]{64}$' then raise exception 'Invalid or expired test code';end if;
  select * into g from guest_test_codes where code_hash=sha256(convert_to(code,'UTF8')) and revoked_at is null and expires_at>now() for update;
  if not found then raise exception 'Invalid or expired test code';end if;
  if p_action='guest_status' then
   if g.purpose<>'request' or g.used_at is null or g.job_id is null then raise exception 'Invalid or expired test code';end if;
   return (select jsonb_build_object('id',j.id,'status',j.status,'pilot',gewerkora_erp.is_pilot_case(j.id),'stage',case when gewerkora_erp.is_pilot_case(j.id) then coalesce(w.stage,'new') else null end)||gewerkora_erp.case_number_info(j.id) from jobs j left join case_work w on w.job_id=j.id where j.id=g.job_id);
  end if;
  if g.used_at is not null or g.purpose<>(case when p_action='contact' then 'contact' else 'request' end) then raise exception 'Invalid or expired test code';end if;
  em:=btrim(coalesce(p_data->>'email',''));
 end if;
 n:=btrim(coalesce(p_data->>'name',''));b:=btrim(coalesce(p_data->>'description',''));
 if length(n) not between 1 and 120 or length(em) not between 3 and 254 or em !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or length(b) not between 1 and 1600 then raise exception 'Invalid fields';end if;
 if p_action='contact' then
  insert into contact_inbox(sender,name,email,body) values(p_actor,n,em,b) returning id into j;
  if p_actor is null then update guest_test_codes set used_at=now() where id=g.id;end if;
  return jsonb_build_object('id',j,'contact',true);
 end if;
 tr:=p_data->>'trade';z:=p_data->>'zip';k:=p_data->>'kind';
 if not exists(select 1 from research_terms where trade=tr) or coalesce(z,'')!~'^[0-9]{5}$' or k is null or k not in ('request','sos') or coalesce(length(btrim(p_data->>'title')),0) not between 1 and 120 then raise exception 'Invalid request';end if;
 ph:=nullif(btrim(p_data->>'phone'),'');
 if ph is not null and (length(ph)>40 or ph!~'^[0-9+() /.-]{3,40}$') then raise exception 'Invalid phone';end if;
 if k='sos' and (ph is null or coalesce(p_data->>'urgency','') not in ('Heute','Innerhalb von 24 Stunden','Innerhalb von 48 Stunden','Innerhalb einer Woche')) then raise exception 'Invalid SOS';end if;
 budget:=(p_data->>'budget_cents')::bigint;
 select sector into sec from research_terms where trade=tr;
 j:=submit_guest(k,p_data->>'title',sec,'PLZ '||z,'Gewerk: '||tr||E'\n'||b,budget,n,em);
 update request_contacts set contact_phone=ph where job_id=j;
 insert into test_request_details(job_id,actor,trade,postal_code,customer_type,requested_start,urgency,latest_start_local) values(j,null,tr,z,left(coalesce(p_data->>'customer_type',''),80),left(coalesce(p_data->>'start',''),80),left(coalesce(p_data->>'urgency',''),80),left(coalesce(p_data->>'deadline',''),40));
 update guest_test_codes set used_at=now(),job_id=j,expires_at=now()+interval '30 days' where id=g.id;
 return gewerkora_erp.numbered_receipt(jsonb_build_object('id',j,'guest',true));
end $function$;
CREATE OR REPLACE FUNCTION gewerkora_erp.pilot_intake_public(p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r gewerkora_erp.pilot_intake_releases%rowtype; old gewerkora_erp.pilot_intake_log%rowtype; a uuid; j uuid; code text; h bytea; ph bytea; eh bytea; em text; result jsonb;
begin
 if current_setting('role',true) is distinct from 'service_role' then raise exception 'Service only' using errcode='42501';end if;
 select * into r from gewerkora_erp.pilot_intake_releases order by id desc limit 1;
 if p_action='status' then return jsonb_build_object('enabled',coalesce(r.enabled,false),'revision',coalesce(r.id,0)::text,'privacy_notice',case when r.enabled then r.privacy_notice else '' end,'nonbinding',true);end if;
 if p_action<>'submit' or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 or exists(select 1 from jsonb_object_keys(p_data) k where k not in ('privacy_ack','release_revision','code','kind','trade','zip','title','customer_type','start','urgency','deadline','description','budget_cents','name','email','phone','website_hp')) then raise exception 'Invalid inquiry';end if;
 if p_data->'privacy_ack' is distinct from 'true'::jsonb or coalesce(p_data->>'website_hp','')<>'' then raise exception 'Invalid inquiry';end if;
 code:=coalesce(p_data->>'code','');em:=lower(btrim(coalesce(p_data->>'email','')));
 if code !~ '^[a-f0-9]{64}$' or em !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or length(em)>254 or em ~ '\.invalid$' then raise exception 'Invalid contact';end if;
 h:=sha256(convert_to(code,'UTF8'));ph:=sha256(convert_to((p_data-'code')::text,'UTF8'));eh:=sha256(convert_to(em,'UTF8'));
 perform pg_advisory_xact_lock(hashtextextended('gw-pilot-intake',0));
 select * into old from gewerkora_erp.pilot_intake_log where code_hash=h;
 if found then
  if old.payload_hash is distinct from ph or not exists(select 1 from gewerkora_v2.guest_test_codes where code_hash=h and job_id=old.job_id and revoked_at is null and expires_at>now()) then raise exception 'Tracking key conflict';end if;
  return gewerkora_erp.numbered_receipt(jsonb_build_object('id',old.job_id,'guest',true,'pilot',true,'replayed',true));
 end if;
 select * into r from gewerkora_erp.pilot_intake_releases order by id desc limit 1;
 if r.enabled is distinct from true or r.id::text is distinct from p_data->>'release_revision' or not exists(select 1 from gewerkora_v2.settings s cross join gewerkora_billing.compliance_profile c cross join gewerkora_billing.issuer_profile i where s.singleton and s.staging_enabled and c.singleton and not c.legal_release_enabled and i.singleton and not i.issuance_enabled) then raise exception 'Intake unavailable or notice changed';end if;
 if (select count(*) from gewerkora_erp.pilot_intake_log where created_at>now()-interval '24 hours')>=100 or (select count(*) from gewerkora_erp.pilot_intake_log where email_hash=eh and created_at>now()-interval '24 hours')>=5 then raise exception 'Inquiry rate limit';end if;
 select o.user_id into strict a from gewerkora_v2.owner_identity o join auth.users u on u.id=o.user_id where o.singleton and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until<=now());
 insert into gewerkora_v2.guest_test_codes(code_hash,purpose,created_by) values(h,'request',a);
 result:=public.gw_v311_intake(null,'submit_guest',(p_data-'privacy_ack'-'release_revision'-'website_hp')||jsonb_build_object('email',em));
 j:=(result->>'id')::uuid;
 if j is null or not exists(select 1 from gewerkora_v2.jobs where id=j and status='pending' and published_at is null and published_by is null) then raise exception 'Private pending inquiry expected';end if;
 insert into gewerkora_erp.pilot_intake_log(job_id,release_id,code_hash,payload_hash,email_hash) values(j,r.id,h,ph,eh);
 insert into gewerkora_v2.case_notes(job_id,body,actor) values(j,'Echte unverbindliche Anfrage im Pilotbetrieb. Nur interne Bearbeitung; keine Veröffentlichung, kein Vertragsabschluss oder Rechnungsversand.',a);
 return gewerkora_erp.numbered_receipt(jsonb_build_object('id',j,'guest',true,'pilot',true));
end $function$;
