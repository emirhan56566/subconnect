-- Test-only internal team channel, never an external message or a customer communication.
create table gewerkora_erp.team_messages(
 id bigint generated always as identity primary key,
 actor_id uuid not null references auth.users(id),
 actor_label text not null check(length(btrim(actor_label)) between 1 and 160),
 body text not null check(length(btrim(body)) between 1 and 2000),
 request_key uuid not null unique,created_at timestamptz not null default now()
);
alter table gewerkora_erp.team_messages enable row level security;
revoke all on gewerkora_erp.team_messages from public,anon,authenticated,service_role;
revoke all on sequence gewerkora_erp.team_messages_id_seq from public,anon,authenticated,service_role;
create trigger immutable_team_messages before update or delete on gewerkora_erp.team_messages for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_erp.chat_actor() returns text language plpgsql stable security invoker set search_path=pg_catalog as $gw$
declare sid uuid; a uuid:=auth.uid(); label text;
begin
 if exists(select 1 from gewerkora_v2.owner_identity where singleton and user_id=a) then
 sid:=gewerkora_admin_security.owner_session();
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then raise exception 'Authenticator required' using errcode='42501';end if;
 return 'Inhaber';
 end if;
 a:=gewerkora_erp.staff_actor();
 select left(display_name,160) into strict label from gewerkora_v2.staff_members where user_id=a and active;
 return label;
end $gw$;
create function gewerkora_erp.chat_list() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare label text:=gewerkora_erp.chat_actor();
begin
 return coalesce((select jsonb_agg(to_jsonb(x) order by x.id) from (select id::text,actor_label,body,created_at,actor_id=auth.uid() as own from gewerkora_erp.team_messages order by id desc limit 100)x),'[]'::jsonb);
end $gw$;
create function gewerkora_erp.chat_send(p_body text,p_key uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare label text:=gewerkora_erp.chat_actor(); a uuid:=auth.uid(); old record;
begin
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or p_body is null or length(btrim(p_body)) not between 1 and 2000 or p_key is null then raise exception 'Invalid test message';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-team-chat:'||a::text,0));
 select actor_id,body into old from gewerkora_erp.team_messages where request_key=p_key;
 if found then
 if old.actor_id is distinct from a or old.body is distinct from btrim(p_body) then raise exception 'Message key conflict';end if;
 else
 if (select count(*) from gewerkora_erp.team_messages where actor_id=a and created_at>now()-interval '1 minute')>=12 then raise exception 'Message rate limit';end if;
 insert into gewerkora_erp.team_messages(actor_id,actor_label,body,request_key) values(a,label,btrim(p_body),p_key);
 end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.chat_actor(),gewerkora_erp.chat_list(),gewerkora_erp.chat_send(text,uuid) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.chat_list(),gewerkora_erp.chat_send(text,uuid) to authenticated;
create function public.gw_erp_chat_list() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.chat_list() $gw$;
create function public.gw_erp_chat_send(p_body text,p_key uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.chat_send(p_body,p_key) $gw$;
revoke all on function public.gw_erp_chat_list(),public.gw_erp_chat_send(text,uuid) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_chat_list(),public.gw_erp_chat_send(text,uuid) to authenticated;
