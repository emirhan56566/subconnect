-- Gewerkora retention review and narrow, manually authorized deletion.
-- No automatic customer/financial deletion; no modification of existing immutable audit trails.
alter table gewerkora_v2.contact_inbox add column if not exists closed_at timestamptz;
-- A historical close date is not known: start the six-month review period conservatively now.
update gewerkora_v2.contact_inbox set closed_at=now() where status='done' and closed_at is null;
create function gewerkora_privacy.contact_retention_clock() returns trigger
language plpgsql set search_path=pg_catalog as $gw$
begin
 if new.status<>'done' then new.closed_at:=null;
 elsif tg_op='INSERT' then new.closed_at:=now();
 elsif old.status is distinct from new.status or old.closed_at is null or new.name is distinct from old.name or new.email is distinct from old.email or new.body is distinct from old.body or new.sender is distinct from old.sender then new.closed_at:=now();
 else new.closed_at:=old.closed_at;end if;
 return new;
end $gw$;
revoke all on function gewerkora_privacy.contact_retention_clock() from public,anon,authenticated,service_role;
create trigger gw_contact_retention_clock before insert or update on gewerkora_v2.contact_inbox for each row execute function gewerkora_privacy.contact_retention_clock();

create table gewerkora_privacy.retention_actions(
 id bigint generated always as identity primary key,
 subject_kind text not null check(subject_kind in ('case','contact','code')),
 subject_id uuid not null,
 state text not null check(state in ('hold','reviewed','released','erased')),
 reason_code text not null check(reason_code in ('statutory','claims','ongoing','identity','external','unclear','no_purpose','hold_cleared')),
 next_review_on date,
 actor_id uuid not null references auth.users(id),
 created_at timestamptz not null default now(),
 check((state in ('hold','reviewed') and next_review_on is not null) or (state in ('released','erased') and next_review_on is null))
);
create index gw_retention_latest on gewerkora_privacy.retention_actions(subject_kind,subject_id,id desc);
alter table gewerkora_privacy.retention_actions enable row level security;
revoke all on gewerkora_privacy.retention_actions from public,anon,authenticated,service_role;
create trigger gw_retention_history_immutable before update or delete on gewerkora_privacy.retention_actions for each row execute function gewerkora_admin_security.reject_mutation();
create table gewerkora_privacy.retention_scan(
 singleton boolean primary key default true check(singleton),
 checked_at timestamptz not null,
 due_count bigint not null,
 hold_count bigint not null,
 purge_ready_count bigint not null
);
alter table gewerkora_privacy.retention_scan enable row level security;
revoke all on gewerkora_privacy.retention_scan from public,anon,authenticated,service_role;

create function gewerkora_privacy.retention_candidates()
returns table(subject_kind text,subject_id uuid,label text,detail text,last_activity timestamptz,policy_due_on date,revision bigint,review_state text,reason_code text,next_review_on date,due boolean,can_erase boolean,blocker text)
language sql stable set search_path=pg_catalog as $gw$
with latest as (select distinct on(a.subject_kind,a.subject_id) a.* from gewerkora_privacy.retention_actions a order by a.subject_kind,a.subject_id,a.id desc),
cases as (
 select 'case'::text k,j.id,j.title label,coalesce(w.stage,'new')||' / '||j.status detail,
 greatest(j.created_at,w.updated_at,
 (select max(n.created_at) from gewerkora_v2.case_notes n where n.job_id=j.id),
 (select max(n.created_at) from gewerkora_v2.customer_messages n where n.job_id=j.id),
 (select max(n.created_at) from gewerkora_v2.messages n where n.job_id=j.id),
 (select max(greatest(n.created_at,n.done_at)) from gewerkora_v2.case_tasks n where n.job_id=j.id),
 (select max(n.recorded_at) from gewerkora_admin_security.case_contact_history n where n.job_id=j.id),
 (select max(n.recorded_at) from gewerkora_erp.case_entries n where n.job_id=j.id),
 (select max(n.created_at) from gewerkora_v2.audit_log n where n.entity_id=j.id)) activity,
 (w.stage='done' or j.status in ('rejected','expired')) and not exists(select 1 from gewerkora_v2.case_tasks t where t.job_id=j.id and t.done_at is null) closed
 from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id where j.kind in ('request','sos','direct')
),
base as (
 select k,id,label,detail,activity,case when closed then ((activity at time zone 'Europe/Berlin')::date+interval '6 months')::date end due_on,false erasable,
 case when not coalesce(closed,false) then 'active_case' else 'linked_case_manual' end blocker from cases
 union all select 'contact',c.id,c.name,c.status,c.closed_at,
 case when c.status='done' and c.closed_at is not null then ((c.closed_at at time zone 'Europe/Berlin')::date+interval '6 months')::date end,
 c.status='done' and c.closed_at is not null and c.sender is null,
 case when c.status<>'done' then 'active_contact' when c.sender is not null then 'account_contact_manual' when c.closed_at is null then 'missing_close_date' else null end
 from gewerkora_v2.contact_inbox c
 union all select 'code',g.id,'Status-/Gastcode',g.purpose,g.expires_at,
 ((g.expires_at at time zone 'Europe/Berlin')::date+30),
 g.used_at is null and g.job_id is null and not exists(select 1 from gewerkora_erp.pilot_intake_log l where l.code_hash=g.code_hash) and not exists(select 1 from gewerkora_erp.public_test_intake_log l where l.code_hash=g.code_hash),
 case when g.used_at is not null or g.job_id is not null or exists(select 1 from gewerkora_erp.pilot_intake_log l where l.code_hash=g.code_hash) or exists(select 1 from gewerkora_erp.public_test_intake_log l where l.code_hash=g.code_hash) then 'linked_code_manual' else null end
 from gewerkora_v2.guest_test_codes g where g.expires_at<=now() or exists(select 1 from latest a where a.subject_kind='code' and a.subject_id=g.id)
), dates as (
 select b.*,a.id rev,coalesce(a.state,'new') review_state,a.reason_code,a.next_review_on,
 (now() at time zone 'Europe/Berlin')::date today,
 case when a.state in ('hold','reviewed') then greatest(coalesce(b.due_on,a.next_review_on),a.next_review_on) else b.due_on end effective_due
 from base b left join latest a on a.subject_kind=b.k and a.subject_id=b.id
)
select k,id,label,detail,activity,due_on,coalesce(rev,0),review_state,reason_code,next_review_on,
 coalesce(effective_due<=today,false),coalesce(erasable and effective_due<=today and review_state not in ('hold','erased'),false),
 case when review_state='hold' then 'hold' else blocker end
from dates
$gw$;
revoke all on function gewerkora_privacy.retention_candidates() from public,anon,authenticated,service_role;

-- The only physical delete paths: closed guest contact messages and unused unlinked codes.
-- A case review is deliberately not a cascade deletion.
create function gewerkora_privacy.retention_erase_local(p_kind text,p_id uuid,p_expected bigint,p_actor uuid) returns void
language plpgsql set search_path=pg_catalog as $gw$
declare r record; g gewerkora_v2.guest_test_codes%rowtype; c gewerkora_v2.contact_inbox%rowtype;
begin
 if p_kind not in ('contact','code') or p_id is null or p_actor is null then raise exception 'Unsupported erasure scope' using errcode='23514';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-retention:'||p_kind||':'||p_id,0));
 if p_kind='contact' then select * into strict c from gewerkora_v2.contact_inbox where id=p_id for update;
 else select * into strict g from gewerkora_v2.guest_test_codes where id=p_id for update;end if;
 select * into strict r from gewerkora_privacy.retention_candidates() where subject_kind=p_kind and subject_id=p_id;
 if r.revision is distinct from p_expected then raise exception 'Review changed' using errcode='40001';end if;
 if not r.can_erase then raise exception 'Erasure blocked' using errcode='23514';end if;
 if p_kind='contact' then
  -- No FK references exist in the reviewed schema. Fail closed if future tables reference the inbox.
  if exists(select 1 from pg_constraint where contype='f' and confrelid='gewerkora_v2.contact_inbox'::regclass) then raise exception 'New contact dependency' using errcode='23514';end if;
  delete from gewerkora_v2.contact_inbox where id=p_id and status='done' and sender is null and closed_at+interval '6 months'<=now();
 else
  if exists(select 1 from pg_constraint where contype='f' and confrelid='gewerkora_v2.guest_test_codes'::regclass) then raise exception 'New code dependency' using errcode='23514';end if;
  delete from gewerkora_v2.guest_test_codes x where x.id=p_id and x.used_at is null and x.job_id is null and x.expires_at+interval '30 days'<=now() and not exists(select 1 from gewerkora_erp.pilot_intake_log l where l.code_hash=x.code_hash) and not exists(select 1 from gewerkora_erp.public_test_intake_log l where l.code_hash=x.code_hash);
 end if;
 if not found then raise exception 'Record no longer eligible' using errcode='40001';end if;
 insert into gewerkora_privacy.retention_actions(subject_kind,subject_id,state,reason_code,actor_id) values(p_kind,p_id,'erased','no_purpose',p_actor);
end $gw$;
revoke all on function gewerkora_privacy.retention_erase_local(text,uuid,bigint,uuid) from public,anon,authenticated,service_role;

create function gewerkora_privacy.retention_write(p_kind text,p_id uuid,p_expected bigint,p_action text,p_reason text,p_next date,p_confirm boolean)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); r record; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 if p_kind not in ('case','contact','code') or p_id is null or p_confirm is distinct from true then raise exception 'Explicit confirmation required';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-retention:'||p_kind||':'||p_id,0));
 select * into strict r from gewerkora_privacy.retention_candidates() where subject_kind=p_kind and subject_id=p_id;
 if r.revision is distinct from p_expected then raise exception 'Review changed' using errcode='40001';end if;
 if p_action='erase' then
  if p_reason is distinct from 'no_purpose' or p_next is not null then raise exception 'Explicit no-retention decision required';end if;
  perform gewerkora_privacy.retention_erase_local(p_kind,p_id,p_expected,auth.uid());
 elsif p_action='release' then
  if r.review_state<>'hold' or p_reason is distinct from 'hold_cleared' or p_next is not null then raise exception 'Active hold required';end if;
  insert into gewerkora_privacy.retention_actions(subject_kind,subject_id,state,reason_code,actor_id) values(p_kind,p_id,'released',p_reason,auth.uid());
 elsif p_action in ('hold','reviewed') then
  if p_reason not in ('statutory','claims','ongoing','identity','external','unclear','no_purpose') or p_reason is null or (p_action='hold' and p_reason='no_purpose') or (r.review_state='hold' and p_action<>'hold') or p_next is null or p_next<today+1 or p_next>today+365 then raise exception 'Invalid review or hold';end if;
  insert into gewerkora_privacy.retention_actions(subject_kind,subject_id,state,reason_code,next_review_on,actor_id) values(p_kind,p_id,p_action,p_reason,p_next,auth.uid());
 else raise exception 'Invalid action';end if;
 return jsonb_build_object('recorded',true,'erased',p_action='erase','scope','local_only','external_action',false);
end $gw$;
create function gewerkora_privacy.retention_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 return (with rows as materialized(select * from gewerkora_privacy.retention_candidates())
 select jsonb_build_object('scope','local_only','automatic_deletion',false,'total',count(*),'due_count',count(*) filter(where due),'hold_count',count(*) filter(where review_state='hold'),'purge_ready_count',count(*) filter(where can_erase),
 'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.due desc,x.policy_due_on nulls last,x.subject_kind,x.subject_id),'[]'::jsonb) from (select subject_kind,subject_id,label,detail,last_activity,policy_due_on,revision::text revision,review_state,reason_code,next_review_on,due,can_erase,blocker from rows order by due desc,policy_due_on nulls last,subject_kind,subject_id limit 100)x),
 'scan',(select to_jsonb(s)-'singleton' from gewerkora_privacy.retention_scan s where singleton),
 'history',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select id::text id,subject_kind,subject_id,state,reason_code,next_review_on,created_at from gewerkora_privacy.retention_actions order by id desc limit 50)x)) from rows);
end $gw$;
revoke all on function gewerkora_privacy.retention_read(),gewerkora_privacy.retention_write(text,uuid,bigint,text,text,date,boolean) from public,anon,authenticated,service_role;
grant usage on schema gewerkora_privacy to authenticated;
grant execute on function gewerkora_privacy.retention_read(),gewerkora_privacy.retention_write(text,uuid,bigint,text,text,date,boolean) to authenticated;
create function public.gw_retention_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_privacy.retention_read() $gw$;
create function public.gw_retention_write(p_kind text,p_id uuid,p_expected bigint,p_action text,p_reason text,p_next date,p_confirm boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_privacy.retention_write(p_kind,p_id,p_expected,p_action,p_reason,p_next,p_confirm) $gw$;
revoke all on function public.gw_retention_read(),public.gw_retention_write(text,uuid,bigint,text,text,date,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_retention_read(),public.gw_retention_write(text,uuid,bigint,text,text,date,boolean) to authenticated;
create function gewerkora_privacy.retention_scan_tick() returns void language sql set search_path=pg_catalog as $gw$
 insert into gewerkora_privacy.retention_scan(singleton,checked_at,due_count,hold_count,purge_ready_count)
 select true,now(),count(*) filter(where due),count(*) filter(where review_state='hold'),count(*) filter(where can_erase) from gewerkora_privacy.retention_candidates()
 on conflict(singleton) do update set checked_at=excluded.checked_at,due_count=excluded.due_count,hold_count=excluded.hold_count,purge_ready_count=excluded.purge_ready_count
$gw$;
revoke all on function gewerkora_privacy.retention_scan_tick() from public,anon,authenticated,service_role;
select cron.schedule('gw-privacy-retention-review','30 5 * * *','select gewerkora_privacy.retention_scan_tick()');
select gewerkora_privacy.retention_scan_tick();
