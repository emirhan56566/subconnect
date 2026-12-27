-- R481–520. Existing journals are authoritative. No new copies of documents or contact data.
-- A wake-up has no business payload and must never prevent an ERP transaction.
create function gewerkora_erp.wake520() returns trigger
language plpgsql security definer set search_path=pg_catalog as $$
declare a uuid;
begin
 if tg_table_name='audit350' then if new.op='scheduled' then return null; end if; end if;
 a:=gewerkora_erp.owner350();
 if a is not null then perform realtime.send('{}'::jsonb,'refresh','gw520:'||a::text,true); end if;
 return null;
exception when others then return null;
end $$;
revoke all on function gewerkora_erp.wake520() from public,anon,authenticated,service_role;

create policy gw520_notice on realtime.messages for select to authenticated
 using (extension='broadcast' and (select auth.jwt()->>'aal')='aal2'
 and (select realtime.topic())='gw520:'||(select auth.uid())::text);

do $$ declare t text;
begin
 foreach t in array array['case_numbers','pilot_intake_log','process_events','log26','lots55','trail29',
 'case_file_events','workflow_runs','audit350','events100','watch480','case_list_disposition'] loop
  execute format('create trigger wake520 after insert on gewerkora_erp.%I for each row execute function gewerkora_erp.wake520()',t);
 end loop;
end $$;
create trigger wake520_tasks after insert or update of done_at on gewerkora_v2.case_tasks for each row execute function gewerkora_erp.wake520();

-- Read the existing lease without extending it. Idle TV screens expire, too.
create function public.gw_live520(known text default '') returns jsonb
language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=auth.uid(); sid uuid; result jsonb; stamp text; since520 timestamptz:=now()-interval '7 days';
begin
 if a is null or a is distinct from owner350() then raise exception 'R520 access' using errcode='42501';end if;
 sid:=gewerkora_admin_security.owner_session();
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true'
 or not exists(select from gewerkora_admin_security.action_leases where session_id=sid and actor_id=a
 and last_activity>now()-interval '15 minutes' and opened_at>now()-interval '8 hours')
 then raise exception 'R520 access' using errcode='42501';end if;

 with events(eid,ts,job,area,op,who,cents,alarm) as (
 select 'n/'||job_id||'/'||kind,assigned_at,job_id,
 case when kind='order' then 'order' else 'intake' end,
 case when source='backfill' then 'backfill' else kind end,null::uuid,null::bigint,false
 from case_numbers where assigned_at>=since520
 union all select 'i/'||md5(job_id::text),created_at,job_id,'intake','pilot',null,null,false from pilot_intake_log where created_at>=since520
 union all select 'p/'||id,created_at,job_id,'process',action,actor_id,null,false from process_events where created_at>=since520
 union all select 't/'||id,created_at,job_id,'team','task',created_by,null,false from gewerkora_v2.case_tasks where created_at>=since520
 union all select 'd/'||id||'/'||extract(epoch from done_at),done_at,job_id,'team','done',null,null,false from gewerkora_v2.case_tasks where done_at>=since520
 union all select 'l/'||id,created,job,'team',op,actor,null,false from log26 where created>=since520 and op in ('assign','decide','write') and job is not null
 union all select 'b/'||id,created,job,'bid','lot',actor,null,false from lots55 where created>=since520 and actor=a
 union all select 'm/'||t.id,t.created,m.job,'mail',t.state,t.actor,null,t.state='Testfehler' from trail29 t join post29 m on m.id=t.msg where t.created>=since520
 union all select 'f/'||id,created_at,job_id,'file',kind,actor_id,null,false from case_file_events where created_at>=since520
 union all select 'r/'||id,created_at,job_id,'auto','workflow',actor_id,null,false from workflow_runs where created_at>=since520
 union all select 'w/'||w.id,w.at,i.job,'auto',w.op,w.actor,null,w.op in ('error','engine_error','escalated','stop')
 from audit350 w left join inbox350 i on i.id=w.item where w.at>=since520 and w.op<>'scheduled'
 union all select 'a/'||item||'/'||extract(epoch from since),since,job,'alert',split_part(item,'/',1),null,null,true from watch480 where actor=a and since>=since520
 union all select 'c/'||e.id,e.at,b.job,'money',e.op,e.actor,
 case when e.op in ('pay','refund') and e.payload->>'amount' ~ '^[0-9]{1,12}$'
 then (e.payload->>'amount')::bigint*case when e.op='pay' then 1 else -1 end end,
 e.op in ('reject','remind')
 from events100 e join bills100 b on b.id=e.bill where b.actor=a and e.at>=since520
 ), visible as materialized (
 select e.*,is_pilot_case(e.job) as pilot,j.kind as category,substring(j.region from '\m[0-9]{5}\M') as postal
 from events e left join gewerkora_v2.jobs j on j.id=e.job
 where (e.job is null and e.area='auto') or
 (j.kind in ('request','direct','sos') and not exists(select from case_list_disposition d where d.job_id=j.id and d.state<>'active')
 and ((e.area='intake' and e.op='pilot') or e.area='order' or not is_pilot_case(e.job)))
 order by ts desc,eid desc limit 501
 ), recent as (select * from visible order by ts desc,eid desc limit 500),
 places as (
 select p.postal_code,round(avg(p.lat)::numeric,1) lat,round(avg(p.lon)::numeric,1) lon
 from gewerkora_v2.postal_places p join (select distinct postal from recent where postal is not null) k on k.postal=p.postal_code
 group by p.postal_code
 ), rows520 as (
 select case when r.pilot then md5(r.eid) else r.eid end as id,md5(r.job::text) as track,r.ts,r.area,r.op,r.cents,r.alarm,r.category,
 case when r.pilot then 'pilot' else 'test' end as mode,
 case when not r.pilot then r.job end as job,
 case when not r.pilot then coalesce(o.code,q.code) end as code,
 case when r.who=a then 'Inhaber' when s.user_id is not null then left(s.display_name,48)
 when r.who is not null then 'Intern' when r.area='auto' then 'Automatik' end as person,
 p.lat,p.lon
 from recent r left join places p on p.postal_code=r.postal
 left join gewerkora_v2.staff_members s on s.user_id=r.who and s.active
 left join case_numbers o on o.job_id=r.job and o.kind='order'
 left join case_numbers q on q.job_id=r.job and q.kind='inquiry'
 )
 select jsonb_build_object('events',coalesce((select jsonb_agg(to_jsonb(x) order by ts desc,id desc) from rows520 x),'[]'::jsonb),
 'limited',(select count(*)>500 from visible),
 'clock',(select jsonb_build_object('stopped',stopped,'last',last_tick) from switch350 where singleton)) into result;
 stamp:=md5(result::text);
 return jsonb_build_object('version',stamp,'server',now(),'topic','gw520:'||a::text,'staging',true)
 ||case when stamp=known then '{"unchanged":true}'::jsonb else result end;
end $$;
revoke all on function public.gw_live520(text) from public,anon,authenticated,service_role;
grant execute on function public.gw_live520(text) to authenticated;
