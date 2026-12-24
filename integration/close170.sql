-- Only a display projection. Never set the business job status from a test bill.
create function gewerkora_erp.status170(j uuid,s jsonb,a170 uuid) returns jsonb
language plpgsql stable security invoker set search_path=pg_catalog as $$
declare
 t gewerkora_erp.bills100%rowtype;
 plan bigint:=(s->>'fee_gross_cents')::bigint; h text:=nullif(s->>'process_hash','');
 key100 text; eligible boolean; checked boolean; settled_ok boolean; blocked boolean;
 ready boolean; finished boolean; trail jsonb; label text; reason text;
begin
 if s is null or s->>'invoice' is not null or (s->>'closed')::boolean is true or not exists(select from gewerkora_billing.issuer_profile where singleton and not issuance_enabled)
 or not exists(select from gewerkora_v2.settings where singleton and staging_enabled)
 or not exists(select from gewerkora_v2.owner_identity where user_id=a170) then return s;end if;
 select * into t from gewerkora_erp.bills100 b where b.job=j and b.actor=a170 and b.state<>'discarded' order by b.id desc limit 1;
 select e->>'hash'||':'||plan::text into key100 from jsonb_array_elements(s->'steps') e where e->>'key'='success';
 eligible:=coalesce((s->>'accepted')::boolean and key100 is not null and
 (select count(*)=26 from jsonb_array_elements(s->'steps') e where (e->>'phase_no')::int<9 and (e->>'done')::boolean),false);
 blocked:=exists(select from gewerkora_erp.support_tickets k where k.job_id=j and
 coalesce((select state from gewerkora_erp.support_events where ticket_id=k.id order by id desc limit 1),'open')<>'resolved');
 checked:=coalesce(eligible and t.basis=key100 and t.state='sent' and t.paid=plan and t.gross-t.credit=plan and not t.dispute,false);
 settled_ok:=checked and coalesce(t.settled=key100,false);
 ready:=settled_ok and not blocked and h is not null and
 (select count(*)=2 from jsonb_array_elements(s->'steps') e where e->>'key' in ('tasks','report') and (e->>'done')::boolean);
 finished:=ready and coalesce(t.staged=h and t.finished=h,false);
 select coalesce(jsonb_agg(jsonb_build_object('op',e.op,'at',e.at,'actor',e.actor,'rev',e.rev,'num',b.num,
 'reason',case when e.op='reopen170' then e.payload->>'reason' end,'snapshot',e.payload->'snapshot170') order by e.id desc),'[]')
 into trail from gewerkora_erp.events100 e join gewerkora_erp.bills100 b on b.id=e.bill
 where b.job=j and b.actor=a170 and e.op in ('finish','reopen170');
 label:=case when finished then 'done' when blocked or t.dispute then 'blocked'
 when t.state='sent' and t.paid<t.gross-t.credit then 'payment'
 when trail->0->>'op'='reopen170' then 'reopened'
 when (s->'next'->>'waiting')::boolean and (s->'next'->>'phase_no')::int<9 then 'waiting'
 else 'active' end;
 reason:=case when blocked then 'Offenen Supportfall klären.' when t.dispute then 'Strittige Zahlung klären.'
 when t.state='sent' and t.paid>t.gross-t.credit then 'Überzahlung prüfen.'
 when t.state='sent' and t.gross-t.credit<>plan then 'Vergütung und Beleg abgleichen.'
 when t.state='cancelled' then 'Storno prüfen und bei Bedarf Ersatzrechnung erstellen.' end;
 return s||jsonb_build_object('finished170',finished,'label170',label,'reason170',reason,'trail170',trail,
 'ledger170',jsonb_build_object('job',j,'plan',plan,'eligible',eligible,'checked',checked,'settled',settled_ok,'ready',ready,
 'blocked',blocked,'staged',ready and coalesce(t.staged=h,false),'finished',finished,
 'bill',case when t.id is not null then jsonb_build_object('id',t.id,'rev',t.rev,'num',t.num,'state',t.state,'gross',t.gross,'credit',t.credit,'paid',t.paid,'dispute',t.dispute,'due',t.due) end));
end $$;
revoke all on function gewerkora_erp.status170(uuid,jsonb,uuid) from public,anon,authenticated,service_role;

create function gewerkora_erp.stage170(j uuid, prior text) returns text
language plpgsql stable security invoker set search_path=pg_catalog as $$
declare s jsonb;
begin
 if not exists(select from gewerkora_erp.case_numbers where job_id=j and kind='order') then return prior;end if;
 if coalesce(prior,'new')<>'done' and not exists(select from gewerkora_erp.bills100 where actor=auth.uid() and job=j and finished is not null)
 and not exists(select from gewerkora_erp.case_invoices where job_id=j) then return prior;end if;
 s:=gewerkora_erp.status170(j,gewerkora_erp.process_state(j),auth.uid());
 if s->>'closed'='true' or s->>'finished170'='true' then return 'done';end if;
 return nullif(prior,'done');
end $$;
revoke all on function gewerkora_erp.stage170(uuid,text) from public,anon,authenticated,service_role;

-- Preserve existing ACLs and checks. Fail atomically on incompatible older definitions.
do $patch$
declare src text;
begin
 src:=pg_get_functiondef('gewerkora_erp.case_worklist_record(text,text,text,integer)'::regprocedure);
 src:=replace(src,'gewerkora_erp.process_state(j.id) process','gewerkora_erp.status170(j.id,gewerkora_erp.process_state(j.id),auth.uid()) process');
 src:=replace(src, $a$coalesce((process->>'closed')::boolean,false)$a$, $a$(coalesce((process->>'closed')::boolean,false) or coalesce((process->>'finished170')::boolean,false))$a$);
 src:=replace(src,$a$'grey','archived','trash'$a$,$a$'grey','archived','trash','waiting','blocked','payment','cancelled','reopened'$a$);
 src:=replace(src,$a$AND NOT closed AND ($a$,$a$AND workflow_status='active' AND ($a$);
 src:=replace(src,$a$status IN ('rejected','expired')$a$,$a$status IN ('rejected','expired','cancelled')$a$);
 src:=replace(src,$a$p_filter='all' OR p_filter=traffic$a$,$a$p_filter='all' OR (workflow_status='active' AND p_filter IN ('waiting','blocked','payment','reopened') AND process->>'label170'=p_filter) OR (p_filter='cancelled' AND workflow_status='ended' AND status='cancelled') OR p_filter=traffic$a$);
 src:=replace(src,$a$'active',count(*) FILTER(WHERE workflow_status='active')$a$,$a$'active',count(*) FILTER(WHERE workflow_status='active'),
 'waiting',count(*) filter(where workflow_status='active' and process->>'label170'='waiting'),
 'blocked',count(*) filter(where workflow_status='active' and process->>'label170'='blocked'),
 'payment',count(*) filter(where workflow_status='active' and process->>'label170'='payment'),
 'reopened',count(*) filter(where workflow_status='active' and process->>'label170'='reopened'),
 'cancelled',count(*) filter(where workflow_status='ended' and status='cancelled')$a$);
 if src not like '%status170%finished170%finished170%finished170%label170%label170%' then raise exception 'worklist version';end if;
 execute src;
 src:=pg_get_functiondef('gewerkora_erp.work110(text,jsonb)'::regprocedure);
 src:=replace(src,$a$coalesce(w.stage,'new')<>'done'$a$,$a$coalesce(gewerkora_erp.stage170(j.id,w.stage::text),'new')<>'done'$a$);
 if src not like '%stage170%' then raise exception 'work110 version';end if;
 execute src;
 src:=pg_get_functiondef('gewerkora_erp.hub27(uuid,text,jsonb)'::regprocedure);
 src:=replace(src,'b.created_at,w.stage,w.followup_on','b.created_at,gewerkora_erp.stage170(b.id,w.stage::text) as stage,w.followup_on');
 if src not like '%stage170%' then raise exception 'hub27 version';end if;
 execute src;
 src:=pg_get_functiondef('gewerkora_erp.finance100(uuid,text,bigint,integer,jsonb)'::regprocedure);
 src:=replace(src,$a$then t.finished:=h;$a$,$a$then t.finished:=h;
 p:=jsonb_build_object('confirm','yes','snapshot170',jsonb_build_object('gross',t.gross-t.credit,'paid',t.paid,'number',t.num,'amount',coalesce(s->'schedule'->>'agreed_amount_cents',s->>'selected_amount_cents'),'hash',h));
 elsif op='reopen170' and own and ready and t.staged=h and t.finished=h and length(trim(p->>'reason')) between 4 and 500 then
 t.finished:=null;t.staged:=null;p:=jsonb_build_object('confirm','yes','reason',trim(p->>'reason'));$a$);
 if src not like '%reopen170%' then raise exception 'finance100 version';end if;
 execute src;
end $patch$;
notify pgrst,'reload schema';
