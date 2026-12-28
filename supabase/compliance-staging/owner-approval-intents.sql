-- Staging only. No mail dispatch, invoice issuance, payment or production release.
create table gewerkora_admin_security.action_leases (
 session_id uuid primary key,
 actor_id uuid not null references auth.users(id),
 opened_at timestamptz not null default now(),
 last_activity timestamptz not null default now()
);
create table gewerkora_admin_security.approval_intents (
 id uuid primary key default gen_random_uuid(),
 actor_id uuid not null references auth.users(id),
 session_id uuid not null,
 kind text not null check(kind in ('test_invoice_review','quality_clear','quality_suspend')),
 target_id uuid not null,
 payload jsonb not null,
 payload_hash text not null check(payload_hash ~ '^[0-9a-f]{64}$'),
 created_at timestamptz not null default now(),
 expires_at timestamptz not null default now()+interval '5 minutes'
);
create table gewerkora_admin_security.approval_events (
 id uuid primary key default gen_random_uuid(),
 intent_id uuid not null unique references gewerkora_admin_security.approval_intents(id),
 actor_id uuid not null references auth.users(id),
 kind text not null,
 target_id uuid not null,
 payload_hash text not null,
 recorded_at timestamptz not null default now(),
 outcome text not null check(outcome in ('test_review_only','staging_quality_decision'))
);
alter table gewerkora_admin_security.action_leases enable row level security;
alter table gewerkora_admin_security.approval_intents enable row level security;
alter table gewerkora_admin_security.approval_events enable row level security;
revoke all on gewerkora_admin_security.action_leases,gewerkora_admin_security.approval_intents,gewerkora_admin_security.approval_events from public,anon,authenticated,service_role;
create trigger immutable_intent before update or delete on gewerkora_admin_security.approval_intents for each row execute function gewerkora_admin_security.reject_mutation();
create trigger immutable_event before update or delete on gewerkora_admin_security.approval_events for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_admin_security.require_fresh() returns uuid language plpgsql security invoker set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session();
begin
 if gewerkora_admin_security.mfa_state(sid)->>'fresh_totp' is distinct from 'true' then raise exception 'Fresh TOTP verification required' using errcode='42501';end if;
 return sid;
end $gw$;
create function gewerkora_admin_security.unlock_actions() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); v_opened timestamptz;
begin
 insert into gewerkora_admin_security.action_leases(session_id,actor_id) values(sid,auth.uid())
 on conflict(session_id) do update set last_activity=now(),opened_at=case when gewerkora_admin_security.action_leases.last_activity<=now()-interval '15 minutes' or gewerkora_admin_security.action_leases.opened_at<=now()-interval '8 hours' then now() else gewerkora_admin_security.action_leases.opened_at end
 where gewerkora_admin_security.action_leases.actor_id=auth.uid() returning opened_at into v_opened;
 if v_opened is null then raise exception 'Session mismatch' using errcode='42501';end if;
 return jsonb_build_object('unlocked',true,'idle_seconds',900,'maximum_seconds',28800);
end $gw$;
create function gewerkora_admin_security.require_lease() returns uuid language plpgsql security invoker set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session();
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then raise exception 'MFA required' using errcode='42501';end if;
 update gewerkora_admin_security.action_leases set last_activity=now() where session_id=sid and actor_id=auth.uid() and last_activity>now()-interval '15 minutes' and opened_at>now()-interval '8 hours';
 if not found then raise exception 'Action session locked' using errcode='42501';end if;
 return sid;
end $gw$;
create function gewerkora_admin_security.lock_actions() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session();
begin
 update gewerkora_admin_security.action_leases set last_activity=now()-interval '16 minutes' where session_id=sid and actor_id=auth.uid();
 return jsonb_build_object('locked',true);
end $gw$;
create function gewerkora_admin_security.approval_payload(p_kind text,p_target uuid,p_reason text) returns jsonb language plpgsql security invoker set search_path=pg_catalog as $gw$
declare payload jsonb; a jsonb;
begin
 if p_kind='test_invoice_review' then
 select jsonb_build_object('document_number',d.document_number,'kind',d.kind,'gross_cents',d.gross_cents::text,'net_cents',d.net_cents::text,'vat_cents',d.vat_cents::text,'issue_date',d.issue_date,'recipient',d.recipient_snapshot,'artifacts',(select coalesce(jsonb_agg(jsonb_build_object('format',t.format,'sha256',t.sha256_hex) order by t.format),'[]'::jsonb) from gewerkora_billing.test_artifacts t where t.document_id=d.id),'send_enabled',false) into strict payload from gewerkora_billing.test_documents d where d.id=p_target;
 if jsonb_array_length(payload->'artifacts')=0 then raise exception 'No archived test files';end if;
 elsif p_kind in ('quality_clear','quality_suspend') then
 if p_reason is null or length(btrim(p_reason)) not between 10 and 1000 then raise exception 'Decision reason required';end if;
 a:=gewerkora_quality.assess(auth.uid(),p_target);
 if p_kind='quality_clear' and (jsonb_array_length(a->'missing_or_expired')<>0 or a->>'company_status' is distinct from 'approved') then raise exception 'Required evidence or company approval missing';end if;
 select jsonb_build_object('company',c.name,'company_id',c.id,'trade',s.trade,'country',s.work_country,'assessment',a,'latest_decision',(select max(d.id) from gewerkora_quality.decisions d where d.scope_id=s.id),'reason',btrim(p_reason),'production_eligible',false) into strict payload from gewerkora_quality.scopes s join gewerkora_v2.companies c on c.id=s.company_id where s.id=p_target;
 else raise exception 'Unsupported action';end if;
 return payload;
end $gw$;
create function gewerkora_admin_security.prepare_approval(p_kind text,p_target uuid,p_reason text default null) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); v_payload jsonb; v_intent gewerkora_admin_security.approval_intents%rowtype;
begin
 v_payload:=gewerkora_admin_security.approval_payload(p_kind,p_target,p_reason);
 insert into gewerkora_admin_security.approval_intents(actor_id,session_id,kind,target_id,payload,payload_hash)
 values(auth.uid(),sid,p_kind,p_target,v_payload,encode(sha256(convert_to(v_payload::text,'UTF8')),'hex')) returning * into v_intent;
 return jsonb_build_object('intent_id',v_intent.id,'kind',p_kind,'payload',v_payload,'hash',v_intent.payload_hash,'expires_at',v_intent.expires_at);
end $gw$;
create function gewerkora_admin_security.confirm_approval(p_intent uuid,p_hash text) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); i gewerkora_admin_security.approval_intents%rowtype; cur jsonb; out_kind text; last_totp numeric;
begin
 perform gewerkora_admin_security.require_lease();
 select * into strict i from gewerkora_admin_security.approval_intents where id=p_intent for update;
 if i.actor_id is distinct from auth.uid() or i.session_id is distinct from sid or i.expires_at<=now() or i.payload_hash is distinct from p_hash then raise exception 'Invalid approval intent' using errcode='42501';end if;
 select max(case when jsonb_typeof(x->'timestamp')='number' and (x->>'timestamp') ~ '^[0-9]{1,12}$' then (x->>'timestamp')::numeric end) into last_totp from jsonb_array_elements(auth.jwt()->'amr') x where x->>'method'='totp';
 if last_totp is null or last_totp<=floor(extract(epoch from i.created_at)) then raise exception 'Verify TOTP after preview' using errcode='42501';end if;
 if exists(select 1 from gewerkora_admin_security.approval_events where intent_id=i.id) then raise exception 'Approval already consumed' using errcode='23505';end if;
 if i.kind in ('quality_clear','quality_suspend') then
 perform 1 from gewerkora_quality.scopes where id=i.target_id for update;
 perform 1 from gewerkora_v2.companies where id=(select company_id from gewerkora_quality.scopes where id=i.target_id) for update;
 end if;
 cur:=gewerkora_admin_security.approval_payload(i.kind,i.target_id,i.payload->>'reason');
 if cur is distinct from i.payload then raise exception 'Approval payload changed' using errcode='42501';end if;
 if i.kind='test_invoice_review' then out_kind:='test_review_only';
 else perform gewerkora_quality.decide(auth.uid(),i.target_id,case when i.kind='quality_clear' then 'cleared' else 'suspended' end,i.payload->>'reason');out_kind:='staging_quality_decision';end if;
 insert into gewerkora_admin_security.approval_events(intent_id,actor_id,kind,target_id,payload_hash,outcome) values(i.id,auth.uid(),i.kind,i.target_id,i.payload_hash,out_kind);
 return jsonb_build_object('accepted',true,'outcome',out_kind,'invoice_sent',false,'production_eligible',false);
end $gw$;
create function gewerkora_admin_security.approval_overview() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); active boolean;
begin
 select exists(select 1 from gewerkora_admin_security.action_leases where session_id=sid and actor_id=auth.uid() and last_activity>now()-interval '15 minutes' and opened_at>now()-interval '8 hours') and gewerkora_admin_security.mfa_state(sid)->>'aal2'='true' into active;
 return jsonb_build_object('unlocked',coalesce(active,false),'idle_seconds',900,'test_invoices',(select coalesce(jsonb_agg(to_jsonb(d)),'[]'::jsonb) from (select id,document_number,gross_cents::text,kind from gewerkora_billing.test_documents order by document_number desc limit 20)d),'quality_scopes',(select coalesce(jsonb_agg(to_jsonb(s)),'[]'::jsonb) from (select q.id,c.name,q.trade,q.work_country from gewerkora_quality.scopes q join gewerkora_v2.companies c on c.id=q.company_id order by q.created_at desc limit 20)s),'events',(select coalesce(jsonb_agg(to_jsonb(e)),'[]'::jsonb) from (select kind,outcome,recorded_at,payload_hash from gewerkora_admin_security.approval_events order by recorded_at desc limit 20)e));
end $gw$;
revoke all on all functions in schema gewerkora_admin_security from public,anon,authenticated,service_role;
grant execute on function gewerkora_admin_security.owner_status(),gewerkora_admin_security.confirm_test(uuid),gewerkora_admin_security.unlock_actions(),gewerkora_admin_security.lock_actions(),gewerkora_admin_security.prepare_approval(text,uuid,text),gewerkora_admin_security.confirm_approval(uuid,text),gewerkora_admin_security.approval_overview() to authenticated;
create function public.gw_owner_actions_unlock() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.unlock_actions() $gw$;
create function public.gw_owner_actions_lock() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.lock_actions() $gw$;
create function public.gw_owner_actions_overview() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.approval_overview() $gw$;
create function public.gw_owner_approval_prepare(p_kind text,p_target uuid,p_reason text default null) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.prepare_approval(p_kind,p_target,p_reason) $gw$;
create function public.gw_owner_approval_confirm(p_intent uuid,p_hash text) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.confirm_approval(p_intent,p_hash) $gw$;
revoke all on function public.gw_owner_actions_unlock(),public.gw_owner_actions_lock(),public.gw_owner_actions_overview(),public.gw_owner_approval_prepare(text,uuid,text),public.gw_owner_approval_confirm(uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.gw_owner_actions_unlock(),public.gw_owner_actions_lock(),public.gw_owner_actions_overview(),public.gw_owner_approval_prepare(text,uuid,text),public.gw_owner_approval_confirm(uuid,text) to authenticated;
-- Lease applies to new action endpoints only; legacy APIs are not covered.
-- Test invoice review is NOT dispatch authorization. No real invoice sender exists.
