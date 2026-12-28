-- Additive owner workspace: saved views, safe internal phase transitions, CRM contacts and aggregate reports.
create table gewerkora_erp.saved_views(
 id uuid primary key default gen_random_uuid(),actor_id uuid not null references auth.users(id),
 label text not null check(length(btrim(label)) between 1 and 80),settings jsonb not null check(jsonb_typeof(settings)='object' and length(settings::text)<=2000),
 created_at timestamptz not null default now(),unique(actor_id,label)
);
create table gewerkora_erp.company_people(
 id uuid primary key default gen_random_uuid(),company_id uuid not null references gewerkora_v2.companies(id),
 actor_id uuid not null references auth.users(id),name text not null check(length(btrim(name)) between 1 and 160),
 role_label text not null check(length(role_label)<=100),email text not null check(length(email)<=254),phone text not null check(length(phone)<=80),
 active boolean not null default true,revision bigint not null default 1,updated_at timestamptz not null default now()
);
create index erp_company_people_company on gewerkora_erp.company_people(company_id);
create table gewerkora_erp.workspace_events(
 id bigint generated always as identity primary key, actor_id uuid not null references auth.users(id),entity_id uuid,
 action text not null check(action in ('phase','work_autosave','company_person','saved_view','delete_view','opportunity')),
 before_data jsonb,after_data jsonb,created_at timestamptz not null default now()
);
create table gewerkora_erp.opportunities(
 id bigint generated always as identity primary key,job_id uuid not null references gewerkora_v2.jobs(id),
 actor_id uuid not null references auth.users(id),probability int not null check(probability between 0 and 100),
 reason text not null check(length(btrim(reason)) between 3 and 1000),created_at timestamptz not null default now()
);
create index erp_opportunity_job on gewerkora_erp.opportunities(job_id,id desc);
do $gw$ declare t text;begin
 foreach t in array array['saved_views','company_people','workspace_events','opportunities'] loop
 execute format('alter table gewerkora_erp.%I enable row level security',t);
 execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated,service_role',t);
 end loop;
end $gw$;
revoke all on all sequences in schema gewerkora_erp from public,anon,authenticated,service_role;
create trigger immutable_workspace_events before update or delete on gewerkora_erp.workspace_events for each row execute function gewerkora_admin_security.reject_mutation();
create trigger immutable_opportunities before update or delete on gewerkora_erp.opportunities for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_erp.work_snapshot(p_job uuid) returns jsonb language sql stable security invoker set search_path=pg_catalog as $gw$
select jsonb_build_object('stage',coalesce(w.stage,'new'),'priority',coalesce(w.priority,case when j.kind='sos' then 'urgent' else 'normal' end),'next_action',coalesce(w.next_action,''),'followup_on',w.followup_on,'revision',w.updated_at) from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id where j.id=p_job and j.kind in ('request','sos','direct')
$gw$;
create function gewerkora_erp.workspace_read(p_mode text,p_data jsonb default '{}'::jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); q text:=lower(left(btrim(coalesce(p_data->>'query','')),100)); j uuid; c uuid; v jsonb; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 if p_mode='views' then
 v:=(select coalesce(jsonb_agg(to_jsonb(x) order by x.label),'[]'::jsonb) from (select id,label,settings from gewerkora_erp.saved_views where actor_id=auth.uid() order by label limit 50)x);
 elsif p_mode='search' then
 if length(q)<2 then return jsonb_build_object('locked',false,'data','[]'::jsonb);end if;
 v:=(with items as (
 select 'case' kind,j.id,gewerkora_erp.ref_code(r.kind,r.serial) ref,j.title label,j.region detail,concat_ws(' ',j.title,j.region,j.sector,rc.contact_name,rc.contact_email) search_text
 from gewerkora_v2.jobs j join gewerkora_erp.references r on r.kind='case' and r.entity_id=j.id left join gewerkora_v2.request_contacts rc on rc.job_id=j.id where j.kind in ('request','sos','direct')
 union all select 'company',c.id,gewerkora_erp.ref_code(r.kind,r.serial),c.name,c.region,concat_ws(' ',c.name,c.region,c.sector,cc.email) from gewerkora_v2.companies c join gewerkora_erp.references r on r.kind='company' and r.entity_id=c.id left join gewerkora_v2.company_contacts cc on cc.company_id=c.id
 union all select 'customer',c.user_id,gewerkora_erp.ref_code(r.kind,r.serial),c.display_name,'Kundenkonto',concat_ws(' ',c.display_name,c.phone) from gewerkora_v2.customer_profiles c join gewerkora_erp.references r on r.kind='customer' and r.entity_id=c.user_id
 union all select 'invoice',d.id,d.document_number,d.document_number,'Testrechnung',d.document_number from gewerkora_billing.test_documents d
 ) select coalesce(jsonb_agg(to_jsonb(x) order by x.kind,x.ref),'[]'::jsonb) from (select kind,id,ref,label,detail from items where position(q in lower(concat_ws(' ',ref,search_text)))>0 order by kind,ref limit 60)x);
 elsif p_mode='case' then
 j:=(p_data->>'job_id')::uuid;
 if gewerkora_erp.work_snapshot(j) is null then raise exception 'Case not found' using errcode='42501';end if;
 v:=jsonb_build_object('work',gewerkora_erp.work_snapshot(j),
 'opportunity',(select to_jsonb(x) from (select id::text revision,probability,reason,created_at from gewerkora_erp.opportunities where job_id=j order by id desc limit 1)x),
 'counts',jsonb_build_object('tasks',(select count(*) from gewerkora_v2.case_tasks where job_id=j and done_at is null),'offers',(select count(*) from gewerkora_v2.offers where job_id=j),'documents',(select count(*) from gewerkora_erp.documents where job_id=j),'invoices',(select count(*) from gewerkora_erp.case_invoices where job_id=j),'support',(select count(*) from gewerkora_erp.support_tickets where job_id=j),'journal',(select count(*) from gewerkora_erp.case_entries where job_id=j)),
 'offers',(select coalesce(jsonb_agg(to_jsonb(x) order by x.amount_cents::bigint,x.name),'[]'::jsonb) from (select o.id,c.name,o.amount_cents::text amount_cents,o.fee_cents::text fee_cents,c.review_status,c.region,(a.offer_id=o.id) selected,(select cc.status from gewerkora_v2.capacity_checks cc where cc.company_id=c.id and cc.job_id=j order by cc.created_at desc limit 1) capacity_status from gewerkora_v2.offers o join gewerkora_v2.companies c on c.id=o.company_id left join gewerkora_v2.awards a on a.job_id=o.job_id where o.job_id=j order by o.amount_cents,o.id limit 100)x),
 'events',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select id,action,before_data,after_data,created_at from gewerkora_erp.workspace_events where entity_id=j order by id desc limit 50)x));
 elsif p_mode='company' then
 c:=(p_data->>'company_id')::uuid;
 if not exists(select 1 from gewerkora_v2.companies where id=c) then raise exception 'Company not found' using errcode='42501';end if;
 v:=jsonb_build_object('company',(select jsonb_build_object('id',x.id,'name',x.name,'sector',x.sector,'region',x.region,'review_status',x.review_status,'email',cc.email,'phone',cc.phone,'reference',gewerkora_erp.ref_code(r.kind,r.serial)) from gewerkora_v2.companies x left join gewerkora_v2.company_contacts cc on cc.company_id=x.id left join gewerkora_erp.references r on r.kind='company' and r.entity_id=x.id where x.id=c),'people',(select coalesce(jsonb_agg(to_jsonb(x) order by x.name),'[]'::jsonb) from (select id,name,role_label,email,phone,active,revision::text from gewerkora_erp.company_people where company_id=c order by name,id limit 100)x),'cases',(select coalesce(jsonb_agg(to_jsonb(x) order by x.title),'[]'::jsonb) from (select distinct j.id,j.title,j.status from gewerkora_v2.jobs j where j.kind in ('request','sos','direct') and (j.company_id=c or exists(select 1 from gewerkora_v2.offers where job_id=j.id and company_id=c)) order by j.title,j.id limit 100)x));
 elsif p_mode='customer' then
 c:=(p_data->>'customer_id')::uuid;
 select jsonb_build_object('id',x.user_id,'name',x.display_name,'phone',x.phone,'reference',gewerkora_erp.ref_code(r.kind,r.serial)) into v from gewerkora_v2.customer_profiles x join gewerkora_erp.references r on r.kind='customer' and r.entity_id=x.user_id where x.user_id=c;
 if v is null then raise exception 'Customer not found' using errcode='42501';end if;
 elsif p_mode='duplicates' then
 v:=jsonb_build_object('companies',(select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (select lower(btrim(name)) normalized_name,count(*) n,array_agg(id order by id) ids from gewerkora_v2.companies group by lower(btrim(name)) having count(*)>1 order by count(*) desc limit 50)x),
 'contacts',(select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (select lower(btrim(contact_email)) normalized_email,count(*) n,array_agg(job_id order by job_id) ids from gewerkora_v2.request_contacts where nullif(btrim(contact_email),'') is not null group by lower(btrim(contact_email)) having count(*)>1 order by count(*) desc limit 50)x));
 elsif p_mode='reports' then
 v:=jsonb_build_object('pipeline',(select coalesce(jsonb_agg(to_jsonb(x) order by x.period,x.stage,x.kind),'[]'::jsonb) from (select to_char(j.created_at at time zone 'Europe/Berlin','YYYY-MM') as period,coalesce(w.stage,'new') stage,j.kind,count(*) n from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id where j.kind in ('request','sos','direct') and j.created_at>=date_trunc('month',now() at time zone 'Europe/Berlin')-interval '11 months' group by 1,2,3)x),
 'monthly',(select coalesce(jsonb_agg(to_jsonb(x) order by x.period),'[]'::jsonb) from (select to_char(m,'YYYY-MM') as period,coalesce((select sum(d.gross_cents) from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id where d.issue_date>=m and d.issue_date<m+interval '1 month'),0)::text invoiced_gross,coalesce((select sum(p.cents) from gewerkora_erp.payment_entries p where p.effective_on>=m and p.effective_on<m+interval '1 month'),0)::text paid,coalesce((select sum(e.gross_cents) from gewerkora_erp.expenses e where e.expense_on>=m and e.expense_on<m+interval '1 month'),0)::text expenses from generate_series(date_trunc('month',today::timestamp)-interval '11 months',date_trunc('month',today::timestamp),interval '1 month') m)x),
 'totals',jsonb_build_object('cases',(select count(*) from gewerkora_v2.jobs where kind in ('request','sos','direct')),'confirmed',(select count(*) from gewerkora_v2.awards a join gewerkora_v2.jobs j on j.id=a.job_id where j.kind in ('request','sos','direct') and a.buyer_confirmed_at is not null and a.supplier_confirmed_at is not null),'released',(select count(*) from gewerkora_v2.awards a join gewerkora_v2.jobs j on j.id=a.job_id where j.kind in ('request','sos','direct') and a.released_at is not null)));
 elsif p_mode='locations' then
 v:=(select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (select j.id,j.title,j.region,j.lat,j.lon,j.location_quality,coalesce(w.stage,'new') stage from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id where j.kind in ('request','sos','direct') and j.lat between -90 and 90 and j.lon between -180 and 180 order by j.created_at desc limit 200)x);
 elsif p_mode='timeline' then
 v:=(select coalesce(jsonb_agg(to_jsonb(x) order by x.start_on,x.title),'[]'::jsonb) from (select j.id,j.title,(j.created_at at time zone 'Europe/Berlin')::date start_on,w.followup_on end_on,coalesce(w.stage,'new') stage from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id where j.kind in ('request','sos','direct') and w.followup_on is not null order by w.followup_on,j.id limit 100)x);
 else raise exception 'Unknown workspace mode';end if;
 return jsonb_build_object('locked',false,'test_only',true,'data',v);
end $gw$;
create function gewerkora_erp.workspace_write(p_mode text,p_data jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); j uuid; target uuid; c uuid; w jsonb; after_w jsonb; stage text; priority text; next_action text; followup date; person gewerkora_erp.company_people%rowtype; settings jsonb; v_label text; n bigint;
begin
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Invalid data';end if;
 if p_mode in ('phase','work_autosave') then
 j:=(p_data->>'job_id')::uuid;
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case not found' using errcode='42501';end if;
 perform 1 from gewerkora_v2.case_work where job_id=j for update;
 w:=gewerkora_erp.work_snapshot(j);
 if w is distinct from p_data->'expected' then raise exception 'Work state changed; refresh' using errcode='40001';end if;
 stage:=case when p_mode='phase' then p_data->>'stage' else w->>'stage' end;
 priority:=w->>'priority';
 next_action:=case when p_mode='work_autosave' then p_data->>'next_action' else w->>'next_action' end;
 followup:=case when p_mode='work_autosave' then nullif(p_data->>'followup_on','')::date else (w->>'followup_on')::date end;
 if stage is null or stage not in ('new','clarify','research','contact','offer_review','followup','done') or next_action is null or length(next_action)>300 then raise exception 'Invalid internal state';end if;
 if p_mode='phase' and stage='done' and exists(select 1 from gewerkora_v2.case_tasks where job_id=j and done_at is null) then raise exception 'Open tasks remain';end if;
 if stage is distinct from w->>'stage' or next_action is distinct from w->>'next_action' or followup is distinct from (w->>'followup_on')::date then
 insert into gewerkora_v2.case_work(job_id,stage,priority,next_action,followup_on,updated_by) values(j,stage,priority,next_action,followup,auth.uid())
 on conflict(job_id) do update set stage=excluded.stage,priority=excluded.priority,next_action=excluded.next_action,followup_on=excluded.followup_on,updated_at=clock_timestamp(),updated_by=excluded.updated_by
 where gewerkora_v2.case_work.updated_at is not distinct from (w->>'revision')::timestamptz;
 if not found then raise exception 'Concurrent update' using errcode='40001';end if;
 after_w:=gewerkora_erp.work_snapshot(j);
 insert into gewerkora_erp.workspace_events(actor_id,entity_id,action,before_data,after_data) values(auth.uid(),j,p_mode,w,after_w);
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),'erp.'||p_mode,j);
 else after_w:=w;end if;
 return jsonb_build_object('recorded',true,'external_action',false,'work',after_w);
 elsif p_mode='saved_view' then
 v_label:=btrim(p_data->>'label');settings:=p_data->'settings';
 if settings is null or settings->>'filter' is null or settings->>'view' is null or settings->>'sort' is null or settings->>'filter' not in ('all','red','yellow','green','grey','new','sos','due','active','done') or settings->>'view' not in ('list','kanban','table') or settings->>'sort' not in ('priority','title','date','region','stage') or length(coalesce(settings->>'query',''))>100 or jsonb_typeof(settings->'columns') is distinct from 'array' or jsonb_array_length(settings->'columns') not between 1 and 6 or exists(select 1 from jsonb_array_elements_text(settings->'columns') x where x not in ('ref','title','region','stage','traffic','date')) then raise exception 'Invalid view';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-views:'||auth.uid()::text,0));
 if (select count(*) from gewerkora_erp.saved_views where actor_id=auth.uid())>=50 and not exists(select 1 from gewerkora_erp.saved_views where actor_id=auth.uid() and saved_views.label=v_label) then raise exception 'Saved view limit';end if;
 insert into gewerkora_erp.saved_views(actor_id,label,settings) values(auth.uid(),v_label,settings) on conflict(actor_id,label) do update set settings=excluded.settings returning id into target;
 insert into gewerkora_erp.workspace_events(actor_id,entity_id,action,after_data) values(auth.uid(),target,'saved_view',jsonb_build_object('label',v_label));
 elsif p_mode='delete_view' then
 target:=(p_data->>'id')::uuid;
 delete from gewerkora_erp.saved_views where id=target and actor_id=auth.uid();
 if not found then raise exception 'View not found' using errcode='42501';end if;
 insert into gewerkora_erp.workspace_events(actor_id,entity_id,action) values(auth.uid(),target,'delete_view');
 elsif p_mode='company_person' then
 perform gewerkora_admin_security.require_fresh();
 c:=(p_data->>'company_id')::uuid;target:=nullif(p_data->>'id','')::uuid;
 if not exists(select 1 from gewerkora_v2.companies where id=c) then raise exception 'Company not found' using errcode='42501';end if;
 if length(coalesce(p_data->>'email',''))>0 and p_data->>'email' !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' then raise exception 'Invalid email';end if;
 if target is null then
 insert into gewerkora_erp.company_people(company_id,actor_id,name,role_label,email,phone) values(c,auth.uid(),btrim(p_data->>'name'),coalesce(p_data->>'role_label',''),coalesce(p_data->>'email',''),coalesce(p_data->>'phone','')) returning id into target;
 else
 select * into strict person from gewerkora_erp.company_people where id=target and company_id=c for update;
 if person.revision is distinct from (p_data->>'expected')::bigint then raise exception 'Contact changed' using errcode='40001';end if;
 update gewerkora_erp.company_people set name=btrim(p_data->>'name'),role_label=coalesce(p_data->>'role_label',''),email=coalesce(p_data->>'email',''),phone=coalesce(p_data->>'phone',''),active=coalesce((p_data->>'active')::boolean,true),revision=revision+1,updated_at=now(),actor_id=auth.uid() where id=target;
 end if;
 insert into gewerkora_erp.workspace_events(actor_id,entity_id,action,after_data) values(auth.uid(),c,'company_person',jsonb_build_object('contact_id',target));
 elsif p_mode='opportunity' then
 j:=(p_data->>'job_id')::uuid;
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case not found' using errcode='42501';end if;
 select coalesce(max(id),0) into n from gewerkora_erp.opportunities where job_id=j;
 if n is distinct from (p_data->>'expected')::bigint then raise exception 'Opportunity changed' using errcode='40001';end if;
 insert into gewerkora_erp.opportunities(job_id,actor_id,probability,reason) values(j,auth.uid(),(p_data->>'probability')::int,btrim(p_data->>'reason'));
 insert into gewerkora_erp.workspace_events(actor_id,entity_id,action,after_data) values(auth.uid(),j,'opportunity',jsonb_build_object('probability',(p_data->>'probability')::int));
 else raise exception 'Unknown workspace write';end if;
 return jsonb_build_object('recorded',true,'external_action',false,'id',target);
end $gw$;
revoke all on function gewerkora_erp.work_snapshot(uuid),gewerkora_erp.workspace_read(text,jsonb),gewerkora_erp.workspace_write(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.workspace_read(text,jsonb),gewerkora_erp.workspace_write(text,jsonb) to authenticated;
create function public.gw_erp_workspace_read(p_mode text,p_data jsonb default '{}'::jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.workspace_read(p_mode,p_data) $gw$;
create function public.gw_erp_workspace_write(p_mode text,p_data jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.workspace_write(p_mode,p_data) $gw$;
revoke all on function public.gw_erp_workspace_read(text,jsonb),public.gw_erp_workspace_write(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_workspace_read(text,jsonb),public.gw_erp_workspace_write(text,jsonb) to authenticated;
