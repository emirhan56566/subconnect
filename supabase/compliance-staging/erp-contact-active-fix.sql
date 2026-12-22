create or replace function gewerkora_erp.workspace_write(p_mode text,p_data jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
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
 insert into gewerkora_erp.company_people(company_id,actor_id,name,role_label,email,phone,active) values(c,auth.uid(),btrim(p_data->>'name'),coalesce(p_data->>'role_label',''),coalesce(p_data->>'email',''),coalesce(p_data->>'phone',''),coalesce((p_data->>'active')::boolean,true)) returning id into target;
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
