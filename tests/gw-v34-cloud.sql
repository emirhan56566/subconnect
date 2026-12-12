do $$
declare o uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); f uuid:=gen_random_uuid(); j uuid; d jsonb; blocked boolean;
begin
 if exists(select 1 from gewerkora_v2.owner_identity) then raise exception 'Fixture requires empty owner';end if;
 begin
 insert into auth.users(id,email,email_confirmed_at) values(o,'owner-v34-fixture@example.invalid',now()),(b,'basic-v34-fixture@example.invalid',now()),(f,'free-v34-fixture@example.invalid',now());
 insert into gewerkora_v2.owner_identity(user_id) values(o);
 insert into gewerkora_v2.cloud_testers(user_id) values(b),(f);
 insert into gewerkora_v2.basic_entitlements(user_id,valid_until,origin) values(b,now()+interval '1 day','staging_test');
 select id into j from gewerkora_v2.jobs where kind='information' and status='open' and deadline>now() order by id limit 1;
 set local role service_role;
 d:=public.gw_v34_cockpit(o);
 if (d->>'catalog')::int<1 or (d->>'centers')::int<75 then raise exception 'Cockpit metrics';end if;
 if jsonb_array_length(public.gw_v34_owner_premium(o))<1 then raise exception 'Premium queue empty';end if;
 if jsonb_array_length(public.gw_v34_source_runs(o))<1 then raise exception 'Source runs empty';end if;
 blocked:=false;begin perform public.gw_v34_cockpit(f);exception when others then blocked:=true;end;if not blocked then raise exception 'Owner leak';end if;
 perform public.gw_v34_customer(b,'add_favorite',jsonb_build_object('id',j));
 perform public.gw_v34_customer(b,'add_favorite',jsonb_build_object('id',j));
 if jsonb_array_length(public.gw_v34_customer(b,'favorites','{}'))<>1 then raise exception 'Duplicate favorite';end if;
 blocked:=false;begin perform public.gw_v34_customer(f,'favorites','{}');exception when others then blocked:=true;end;if not blocked then raise exception 'Free leak';end if;
 perform public.gw_v34_customer(b,'remove_favorite',jsonb_build_object('id',j));
 if jsonb_array_length(public.gw_v34_customer(b,'favorites','{}'))<>0 then raise exception 'Remove failed';end if;
 reset role;
 raise sqlstate 'PZ001' using message='rollback fixture';
 exception when sqlstate 'PZ001' then null;
 end;
end $$;
select 'owner_metrics_premium_queue_sources_favorites_access_and_rollback_passed' as result;