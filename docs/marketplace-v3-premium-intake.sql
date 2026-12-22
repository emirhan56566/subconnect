create function public.gw_v3_premium_request(p_actor uuid,p_kind text,p_title text,p_sector text,p_region text,p_description text,p_budget bigint,p_name text,p_email text) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare jid uuid;
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 if not exists(select 1 from auth.users where id=p_actor and email=p_email and email_confirmed_at is not null) then raise exception 'Verified email required';end if;
 jid:=submit_guest(p_kind,p_title,p_sector,p_region,p_description,p_budget,p_name,p_email);
 insert into audit_log(actor,action,entity_id) values(p_actor,'premium.request',jid);
 return jsonb_build_object('id',jid);
end $$;
revoke all on function public.gw_v3_premium_request(uuid,text,text,text,text,text,bigint,text,text) from public,anon,authenticated;
grant execute on function public.gw_v3_premium_request(uuid,text,text,text,text,text,bigint,text,text) to service_role;
