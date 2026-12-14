-- Department-scoped internal communication. No external delivery.
create table gewerkora_erp.department_messages(
 id uuid primary key default gen_random_uuid(),department_id uuid not null references gewerkora_erp.departments(id),
 sender uuid not null references auth.users(id),sender_label text not null check(length(sender_label) between 1 and 160),
 body text not null check(length(btrim(body)) between 1 and 2000),request_key uuid not null unique,created_at timestamptz not null default now()
);
create index department_messages_channel_idx on gewerkora_erp.department_messages(department_id,created_at desc);
alter table gewerkora_erp.department_messages enable row level security;
revoke all on gewerkora_erp.department_messages from public,anon,authenticated,service_role;
create trigger immutable_department_messages before update or delete on gewerkora_erp.department_messages for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_erp.department_chat_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare caller_label text:=gewerkora_erp.chat_actor(); a uuid:=auth.uid(); own boolean;
begin
 own:=exists(select 1 from gewerkora_v2.owner_identity where singleton and user_id=a);
 return jsonb_build_object('test_only',true,
 'channels',(select coalesce(jsonb_agg(to_jsonb(x) order by x.name),'[]'::jsonb) from (select d.id,d.name from gewerkora_erp.departments d where own or exists(select 1 from gewerkora_erp.staff_org o where o.staff_id=a and o.department_id=d.id) order by d.name limit 100)x),
 'messages',(select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id),'[]'::jsonb) from (select m.id,m.department_id,d.name channel,m.sender_label,m.body,m.created_at from gewerkora_erp.department_messages m join gewerkora_erp.departments d on d.id=m.department_id where own or exists(select 1 from gewerkora_erp.staff_org o where o.staff_id=a and o.department_id=m.department_id and m.created_at>=o.updated_at) order by m.created_at desc,m.id limit 100)x),
 'mail_status',case when own then (select jsonb_build_object('accepted',count(*) filter(where state='accepted'),'blocked',count(*) filter(where state='blocked'),'pending',count(*) filter(where state in ('pending','queued','processing')),'failed',count(*) filter(where state='failed'),'last_finished',max(finished_at),'mode','simulator','scheduler_active',exists(select 1 from cron.job where jobname='gw-mail-staging-simulator' and active),'contact_count',(select count(*) from gewerkora_v2.contact_inbox)) from gewerkora_mail.outbox) else null end);
end $gw$;
create function gewerkora_erp.department_chat_send(p_department uuid,p_body text,p_key uuid,p_test boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare caller_label text:=gewerkora_erp.chat_actor(); a uuid:=auth.uid(); old gewerkora_erp.department_messages%rowtype;
begin
 if p_test is distinct from true or not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or p_body is null or length(btrim(p_body)) not between 1 and 2000 or p_key is null then raise exception 'Invalid test message';end if;
 if not exists(select 1 from gewerkora_erp.departments where id=p_department) or not (exists(select 1 from gewerkora_v2.owner_identity where singleton and user_id=a) or exists(select 1 from gewerkora_erp.staff_org where staff_id=a and department_id=p_department)) then raise exception 'Department unavailable' using errcode='42501';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-department-chat:'||a::text,0));
 select * into old from gewerkora_erp.department_messages where request_key=p_key;
 if found then
 if old.sender is distinct from a or old.department_id is distinct from p_department or old.body is distinct from btrim(p_body) then raise exception 'Key conflict';end if;
 else
 if (select count(*) from gewerkora_erp.department_messages where sender=a and created_at>now()-interval '1 minute')>=12 then raise exception 'Rate limit';end if;
 insert into gewerkora_erp.department_messages(department_id,sender,sender_label,body,request_key) values(p_department,a,caller_label,btrim(p_body),p_key);
 end if;
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.department_chat_read(),gewerkora_erp.department_chat_send(uuid,text,uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.department_chat_read(),gewerkora_erp.department_chat_send(uuid,text,uuid,boolean) to authenticated;
create function public.gw_erp_department_chat_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.department_chat_read() $gw$;
create function public.gw_erp_department_chat_send(p_department uuid,p_body text,p_key uuid,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.department_chat_send(p_department,p_body,p_key,p_test) $gw$;
revoke all on function public.gw_erp_department_chat_read(),public.gw_erp_department_chat_send(uuid,text,uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_department_chat_read(),public.gw_erp_department_chat_send(uuid,text,uuid,boolean) to authenticated;
