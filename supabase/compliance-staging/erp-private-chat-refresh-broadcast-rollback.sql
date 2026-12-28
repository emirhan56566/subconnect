-- Roll back unverified realtime provider integration; retain existing polling.
drop trigger if exists gw_department_refresh on gewerkora_erp.department_messages;
drop trigger if exists gw_direct_refresh on gewerkora_erp.direct_messages;
drop function if exists gewerkora_erp.broadcast_chat_refresh();
drop policy if exists gw_private_message_refresh_receive on realtime.messages;