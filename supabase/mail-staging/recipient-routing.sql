-- Resolve recipients from trusted relationships, never request payload or contact form addresses.
-- The result is only accessible to the service role. No real mail is sent.
alter table gewerkora_mail.outbox add column route_status text not null default 'not_checked' check(route_status in ('not_checked','fixture','resolved','blocked'));
alter table gewerkora_mail.outbox add column route_roles text[] not null default '{}' check(route_roles <@ array['buyer','supplier','tender_subscriber','team_sos','team_intake','team_support']::text[]);
alter table gewerkora_mail.outbox drop constraint outbox_state_check;
alter table gewerkora_mail.outbox add constraint outbox_state_check check(state in ('pending','processing','accepted','failed','blocked'));
create function public.gw_mail_route(p_id uuid) returns jsonb
language plpgsql stable security invoker set search_path=pg_catalog as $$
declare q gewerkora_mail.outbox%rowtype; j gewerkora_v2.jobs%rowtype; buyer uuid; buyer_company uuid; supplier uuid; actor uuid; msgid uuid; tuser uuid; roles jsonb:='[]'; k text;
begin
 select * into q from gewerkora_mail.outbox where id=p_id and state='processing';
 if not found or not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) then return jsonb_build_object('status','blocked');end if;
 if q.job_id is null then
  return jsonb_build_object('status',case when q.event_key like 'routing-smoke-v1/%' then 'fixture' else 'blocked' end);
 end if;
 select * into j from gewerkora_v2.jobs where id=q.job_id;
 if not found then return jsonb_build_object('status','blocked');end if;
 k:=q.event_kind;
 if k in ('internal_sos','internal_request') then
  if (k='internal_sos' and j.kind='sos') or (k='internal_request' and j.kind='request') then
   return jsonb_build_object('status','resolved','targets',jsonb_build_array(jsonb_build_object('role',case when k='internal_sos' then 'team_sos' else 'team_intake' end)));
  end if;
  return jsonb_build_object('status','blocked');
 end if;
 if k in ('invoice_issued','payment_confirmed') then return jsonb_build_object('status','blocked');end if;
 if k in ('customer_message','internal_message','company_message','offer_received','tender_alert') then
  if q.event_key !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return jsonb_build_object('status','blocked');end if;
  msgid:=q.event_key::uuid;
 end if;
 if k='tender_alert' then
  select a.user_id into tuser from gewerkora_v2.tender_alerts a join gewerkora_v2.alert_preferences p on p.user_id=a.user_id
   where a.id=msgid and a.job_id=j.id and p.email_digest_requested and j.kind='information' and j.status='open' and j.deadline>now()
   and gewerkora_v2.basic_active(a.user_id);
  if tuser is not null and public.gw_v2_cloud_allowed(tuser) then
   return jsonb_build_object('status','resolved','targets',jsonb_build_array(jsonb_build_object('role','tender_subscriber','user_id',tuser)));
  end if;return jsonb_build_object('status','blocked');
 end if;
 if k in ('internal_message','company_message') then
  if k='internal_message' and (exists(select 1 from gewerkora_v2.customer_messages m where m.id=msgid and m.job_id=j.id and not m.from_owner)
      or exists(select 1 from gewerkora_v2.messages m where m.id=msgid and m.job_id=j.id and m.recipient_company is null)) then
   return jsonb_build_object('status','resolved','targets',jsonb_build_array(jsonb_build_object('role','team_support')));
  elsif k='company_message' then
   select c.user_id into supplier from gewerkora_v2.messages m join gewerkora_v2.companies c on c.id=m.recipient_company
    where m.id=msgid and m.job_id=j.id and c.review_status='approved' and c.user_id<>m.sender
    and exists(select 1 from gewerkora_v2.owner_identity oi where oi.user_id=m.sender)
    and (c.id=j.company_id or exists(select 1 from gewerkora_v2.offers o where o.job_id=j.id and o.company_id=c.id));
   if supplier is not null and public.gw_v2_cloud_allowed(supplier) then
    return jsonb_build_object('status','resolved','targets',jsonb_build_array(jsonb_build_object('role','supplier','user_id',supplier)));
   end if;
  end if;return jsonb_build_object('status','blocked');
 end if;
 if j.kind not in ('request','sos','direct') then return jsonb_build_object('status','blocked');end if;
 select d.actor into actor from gewerkora_v2.test_request_details d where d.job_id=j.id;
 if j.company_id is not null then
  select c.user_id into buyer_company from gewerkora_v2.companies c where c.id=j.company_id and c.review_status='approved';
  if buyer_company is null or (actor is not null and actor<>buyer_company) then return jsonb_build_object('status','blocked');end if;
  buyer:=buyer_company;
 else buyer:=actor;end if;
 if buyer is null or not public.gw_v2_cloud_allowed(buyer) then return jsonb_build_object('status','blocked');end if;
 if (k='request_received' and j.kind<>'request') or (k='sos_received' and j.kind<>'sos') then return jsonb_build_object('status','blocked');end if;
 if k='customer_message' and not exists(select 1 from gewerkora_v2.customer_messages m where m.id=msgid and m.job_id=j.id and m.from_owner and m.sender<>buyer) then return jsonb_build_object('status','blocked');end if;
 if k='offer_received' and not exists(select 1 from gewerkora_v2.offers o where o.id=msgid and o.job_id=j.id) then return jsonb_build_object('status','blocked');end if;
 if k='case_completed' and not exists(select 1 from gewerkora_v2.case_work w where w.job_id=j.id and w.stage='done') then return jsonb_build_object('status','blocked');end if;
 if k not in ('request_received','sos_received','status_changed','customer_message','offer_received','case_completed','mediation_confirmed') then return jsonb_build_object('status','blocked');end if;
 roles:=jsonb_build_array(jsonb_build_object('role','buyer','user_id',buyer));
 if k='mediation_confirmed' then
  select c.user_id into supplier from gewerkora_v2.awards a join gewerkora_v2.offers o on o.id=a.offer_id and o.job_id=a.job_id join gewerkora_v2.companies c on c.id=o.company_id
  where a.job_id=j.id and a.approved_at is not null and a.buyer_confirmed_at is not null and a.supplier_confirmed_at is not null
   and j.status in ('contracted','paid','released') and c.review_status='approved' and c.user_id<>buyer;
  if supplier is null or not public.gw_v2_cloud_allowed(supplier) then return jsonb_build_object('status','blocked');end if;
  roles:=roles||jsonb_build_array(jsonb_build_object('role','supplier','user_id',supplier));
 end if;
 return jsonb_build_object('status','resolved','targets',roles);
end $$;
revoke all on function public.gw_mail_route(uuid) from public,anon,authenticated;
grant execute on function public.gw_mail_route(uuid) to service_role;
create function public.gw_mail_record_route(p_id uuid,p_status text,p_roles text[]) returns boolean
language plpgsql security invoker set search_path=pg_catalog as $$
begin
 if p_status not in ('fixture','resolved','blocked') or p_status is null or p_roles is null or cardinality(p_roles)>2
 or not p_roles <@ array['buyer','supplier','tender_subscriber','team_sos','team_intake','team_support']::text[]
 or (p_status='resolved' and cardinality(p_roles)=0) or (p_status<>'resolved' and cardinality(p_roles)<>0) then raise exception 'Invalid route outcome';end if;
 update gewerkora_mail.outbox set route_status=p_status,route_roles=p_roles,
 state=case when p_status='blocked' then 'blocked' else state end,
 finished_at=case when p_status='blocked' then now() else finished_at end
 where id=p_id and state='processing' and route_status='not_checked';
 return found;
end $$;
revoke all on function public.gw_mail_record_route(uuid,text,text[]) from public,anon,authenticated;
grant execute on function public.gw_mail_record_route(uuid,text,text[]) to service_role;
