-- Internal test direct messages; never mail delivery. Only sender/recipient can read.
create table gewerkora_erp.direct_messages(
 id uuid primary key default gen_random_uuid(),sender uuid not null references auth.users(id),recipient uuid not null references auth.users(id),
 body text not null check(length(btrim(body)) between 1 and 2000),
 request_key uuid not null unique,created_at timestamptz not null default now(),check(sender<>recipient)
);
create index dm_sender_recent on gewerkora_erp.direct_messages(sender,created_at desc);
create index dm_recipient_recent on gewerkora_erp.direct_messages(recipient,created_at desc);
create table gewerkora_erp.direct_message_reads(
 message_id uuid primary key references gewerkora_erp.direct_messages(id),
 actor_id uuid not null references auth.users(id),read_at timestamptz not null default now()
);
do $gw$ declare t text;begin
 foreach t in array array['direct_messages','direct_message_reads'] loop
 execute format('alter table gewerkora_erp.%I enable row level security',t);
 execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated,service_role',t);
 execute format('create trigger immutable_dm_history before update or delete on gewerkora_erp.%I for each row execute function gewerkora_admin_security.reject_mutation()',t);
 end loop;
end $gw$;
create function gewerkora_erp.dm_peers() returns table(id uuid,label text) language sql stable security invoker set search_path=pg_catalog as $gw$
select u.id,'Inhaber'::text from gewerkora_v2.owner_identity o join auth.users u on u.id=o.user_id where o.singleton and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until<=now())
union select u.id,s.display_name from gewerkora_v2.staff_members s join auth.users u on u.id=s.user_id where s.active and s.role in ('researcher','coordinator') and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until<=now()) and not exists(select 1 from gewerkora_v2.owner_identity o where o.singleton and o.user_id=u.id)
$gw$;
create function gewerkora_erp.dm_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare caller_label text:=gewerkora_erp.chat_actor(); a uuid:=auth.uid();
begin
 return jsonb_build_object('test_only',true,
 'peers',(select coalesce(jsonb_agg(to_jsonb(x) order by x.label),'[]'::jsonb) from (select id,label from gewerkora_erp.dm_peers() where id<>a order by label limit 100)x),
 'unread',(select count(*) from gewerkora_erp.direct_messages d where recipient=a and not exists(select 1 from gewerkora_erp.direct_message_reads r where r.message_id=d.id)),
 'messages',(select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id),'[]'::jsonb) from (select d.id,d.sender=a own,coalesce(p.label,'Nicht aktives Konto') peer,d.body,d.created_at,r.read_at from gewerkora_erp.direct_messages d left join gewerkora_erp.dm_peers() p on p.id=case when d.sender=a then d.recipient else d.sender end left join gewerkora_erp.direct_message_reads r on r.message_id=d.id where d.sender=a or d.recipient=a order by d.created_at desc,d.id limit 100)x));
end $gw$;
create function gewerkora_erp.dm_send(p_recipient uuid,p_body text,p_key uuid,p_test boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare caller_label text:=gewerkora_erp.chat_actor(); a uuid:=auth.uid(); old gewerkora_erp.direct_messages%rowtype;
begin
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or p_recipient is null or p_recipient=a or p_body is null or length(btrim(p_body)) not between 1 and 2000 or p_key is null then raise exception 'Invalid test message';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-dm:'||a::text,0));
 if not exists(select 1 from gewerkora_erp.dm_peers() where id=p_recipient) then raise exception 'Recipient unavailable' using errcode='42501';end if;
 select * into old from gewerkora_erp.direct_messages where request_key=p_key;
 if found then
 if old.sender is distinct from a or old.recipient is distinct from p_recipient or old.body is distinct from btrim(p_body) then raise exception 'Key conflict';end if;
 else
 if (select count(*) from gewerkora_erp.direct_messages where sender=a and created_at>now()-interval '1 minute')>=12 then raise exception 'Rate limit';end if;
 insert into gewerkora_erp.direct_messages(sender,recipient,body,request_key) values(a,p_recipient,btrim(p_body),p_key);
 end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $gw$;
create function gewerkora_erp.dm_mark_read(p_id uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare caller_label text:=gewerkora_erp.chat_actor(); a uuid:=auth.uid();
begin
 if not exists(select 1 from gewerkora_erp.direct_messages where id=p_id and recipient=a) then raise exception 'Message unavailable' using errcode='42501';end if;
 insert into gewerkora_erp.direct_message_reads(message_id,actor_id) values(p_id,a) on conflict(message_id) do nothing;
 return jsonb_build_object('recorded',true,'test_only',true);
end $gw$;
revoke all on function gewerkora_erp.dm_peers(),gewerkora_erp.dm_read(),gewerkora_erp.dm_send(uuid,text,uuid,boolean),gewerkora_erp.dm_mark_read(uuid) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.dm_read(),gewerkora_erp.dm_send(uuid,text,uuid,boolean),gewerkora_erp.dm_mark_read(uuid) to authenticated;
create function public.gw_erp_dm_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.dm_read() $gw$;
create function public.gw_erp_dm_send(p_recipient uuid,p_body text,p_key uuid,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.dm_send(p_recipient,p_body,p_key,p_test) $gw$;
create function public.gw_erp_dm_mark_read(p_id uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.dm_mark_read(p_id) $gw$;
revoke all on function public.gw_erp_dm_read(),public.gw_erp_dm_send(uuid,text,uuid,boolean),public.gw_erp_dm_mark_read(uuid) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_dm_read(),public.gw_erp_dm_send(uuid,text,uuid,boolean),public.gw_erp_dm_mark_read(uuid) to authenticated;
