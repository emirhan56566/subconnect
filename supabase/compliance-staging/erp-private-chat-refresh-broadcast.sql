-- Private refresh signals for the existing department/direct message panels.
-- No message text, names, department or record identifiers in broadcast payloads.
create policy gw_private_message_refresh_receive on realtime.messages for select to authenticated
using (extension='broadcast' and (select realtime.topic())='gw-chat:'||(select auth.uid())::text);

create function gewerkora_erp.broadcast_chat_refresh() returns trigger
language plpgsql security definer set search_path=pg_catalog as $gw$
declare recipient_id uuid;
begin
 if tg_table_name='department_messages' then
  for recipient_id in
   select user_id from gewerkora_v2.owner_identity where singleton
   union
   select m.user_id from gewerkora_v2.staff_members m join gewerkora_erp.staff_org o on o.staff_id=m.user_id where m.active and o.department_id=new.department_id
  loop
   perform realtime.send('{"refresh":true}'::jsonb,'chat_refresh','gw-chat:'||recipient_id::text,true);
  end loop;
 elsif tg_table_name='direct_messages' then
  for recipient_id in select distinct x.id from unnest(array[new.sender,new.recipient]) x(id) where exists(select 1 from gewerkora_v2.owner_identity o where o.singleton and o.user_id=x.id) or exists(select 1 from gewerkora_v2.staff_members s where s.active and s.user_id=x.id)
  loop
   perform realtime.send('{"refresh":true}'::jsonb,'chat_refresh','gw-chat:'||recipient_id::text,true);
  end loop;
 end if;
 return new;
exception when others then
 -- Failure of optional refresh signalling must not lose a persisted message.
 raise warning 'Gewerkora chat refresh signalling failed: %',sqlstate;
 return new;
end $gw$;
revoke all on function gewerkora_erp.broadcast_chat_refresh() from public,anon,authenticated,service_role;
create trigger gw_department_refresh after insert on gewerkora_erp.department_messages for each row execute function gewerkora_erp.broadcast_chat_refresh();
create trigger gw_direct_refresh after insert on gewerkora_erp.direct_messages for each row execute function gewerkora_erp.broadcast_chat_refresh();
