-- Isolated security setup and synthetic confirmation exercise.
-- Existing owner login and legacy endpoints remain unchanged pending enrollment.
create schema gewerkora_admin_security;
revoke all on schema gewerkora_admin_security from public,anon,authenticated,service_role;
create table gewerkora_admin_security.test_confirmations (
 id uuid primary key default gen_random_uuid(),
 request_key uuid not null unique,
 actor_id uuid not null references auth.users(id),
 action text not null check(action='test_confirmation_only'),
 recorded_at timestamptz not null default now(),
 check(request_key<>id)
);
alter table gewerkora_admin_security.test_confirmations enable row level security;
revoke all on gewerkora_admin_security.test_confirmations from public,anon,authenticated,service_role;
create function gewerkora_admin_security.reject_mutation() returns trigger language plpgsql security invoker set search_path=pg_catalog as $gw$
begin raise exception 'Security confirmation history is append-only';end $gw$;
create trigger immutable_test_confirmation before update or delete on gewerkora_admin_security.test_confirmations for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_admin_security.owner_session() returns uuid language plpgsql stable security invoker set search_path=pg_catalog as $gw$
declare actor uuid:=auth.uid(); sid_text text:=auth.jwt()->>'session_id'; sid uuid;
begin
 if actor is null or auth.jwt()->>'role' is distinct from 'authenticated' or sid_text is null or sid_text !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then raise exception 'Owner session required' using errcode='42501';end if;
 sid:=sid_text::uuid;
 if not exists(select 1 from gewerkora_v2.owner_identity o join auth.users u on u.id=o.user_id join auth.sessions s on s.user_id=u.id and s.id=sid where o.singleton and o.user_id=actor and u.email_confirmed_at is not null and not coalesce(u.is_anonymous,false) and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now()) and (s.not_after is null or s.not_after>now()) and s.oauth_client_id is null) then raise exception 'Owner session required' using errcode='42501';end if;
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled) then raise exception 'Staging gate closed' using errcode='42501';end if;
 return sid;
end $gw$;
-- Called only within the privileged functions below. Validate signed JWT claims,
-- live session AAL, current verified TOTP factor and freshness of TOTP evidence.
create function gewerkora_admin_security.mfa_state(p_sid uuid) returns jsonb language plpgsql stable security invoker set search_path=pg_catalog as $gw$
declare verified boolean; strong boolean; fresh boolean:=false; last_totp numeric; amr jsonb:=auth.jwt()->'amr'; epoch_now numeric:=extract(epoch from now());
begin
 select exists(select 1 from auth.mfa_factors where user_id=auth.uid() and status='verified' and factor_type='totp') into verified;
 select verified and auth.jwt()->>'aal'='aal2' and exists(select 1 from auth.sessions s where s.id=p_sid and s.user_id=auth.uid() and s.aal='aal2') into strong;
 if coalesce(strong,false) and jsonb_typeof(amr)='array' then
 select max(case when jsonb_typeof(x->'timestamp')='number' and (x->>'timestamp') ~ '^[0-9]{1,12}$' then (x->>'timestamp')::numeric end) into last_totp from jsonb_array_elements(amr) x where x->>'method'='totp';
 fresh:=coalesce(last_totp between epoch_now-300 and epoch_now+5,false);
 end if;
 return jsonb_build_object('totp_enrolled',verified,'aal2',coalesce(strong,false),'fresh_totp',fresh,'freshness_seconds',300);
end $gw$;
create function gewerkora_admin_security.owner_status() returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $gw$
declare sid uuid; m jsonb;
begin
 sid:=gewerkora_admin_security.owner_session();
 m:=gewerkora_admin_security.mfa_state(sid);
 return m||jsonb_build_object('mode','staging_security','legacy_enforcement',false,'real_approvals_enabled',false,'test_confirmation_count',(select count(*) from gewerkora_admin_security.test_confirmations),'recent_test_confirmations',(select coalesce(jsonb_agg(to_jsonb(t) order by t.recorded_at desc),'[]'::jsonb) from (select action,recorded_at from gewerkora_admin_security.test_confirmations order by recorded_at desc limit 10)t));
end $gw$;
create function gewerkora_admin_security.confirm_test(p_request uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid; m jsonb; v_id uuid;
begin
 sid:=gewerkora_admin_security.owner_session();
 m:=gewerkora_admin_security.mfa_state(sid);
 if m->>'fresh_totp' is distinct from 'true' then raise exception 'Fresh TOTP verification required' using errcode='42501';end if;
 if p_request is null then raise exception 'Test request required';end if;
 insert into gewerkora_admin_security.test_confirmations(request_key,actor_id,action) values(p_request,auth.uid(),'test_confirmation_only') on conflict(request_key) do nothing returning id into v_id;
 if v_id is null then raise exception 'Test confirmation already used' using errcode='23505';end if;
 return jsonb_build_object('accepted',true,'mode','synthetic_only','real_action',false);
end $gw$;
revoke all on all functions in schema gewerkora_admin_security from public,anon,authenticated,service_role;
grant usage on schema gewerkora_admin_security to authenticated;
grant execute on function gewerkora_admin_security.owner_status(),gewerkora_admin_security.confirm_test(uuid) to authenticated;
create function public.gw_owner_security_status() returns jsonb language sql stable security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.owner_status() $gw$;
create function public.gw_owner_security_confirm_test(p_request uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.confirm_test(p_request) $gw$;
revoke all on function public.gw_owner_security_status(),public.gw_owner_security_confirm_test(uuid) from public,anon,authenticated,service_role;
grant execute on function public.gw_owner_security_status(),public.gw_owner_security_confirm_test(uuid) to authenticated;
-- Never store TOTP secrets, codes, session tokens or full JWTs in this audit.
-- Test action is not an invoice, payment, contract, or partner decision.
