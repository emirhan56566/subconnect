do $$
declare o uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); f uuid:=gen_random_uuid(); d jsonb; blocked boolean;
begin
 if exists(select 1 from gewerkora_v2.owner_identity) then raise exception 'Fixture requires empty owner';end if;
 begin
 insert into auth.users(id,email,email_confirmed_at) values(o,'owner-v34-pref@example.invalid',now()),(b,'basic-v34-pref@example.invalid',now()),(f,'free-v34-pref@example.invalid',now());
 insert into gewerkora_v2.owner_identity(user_id) values(o);
 insert into gewerkora_v2.cloud_testers(user_id) values(b),(f);
 insert into gewerkora_v2.basic_entitlements(user_id,valid_until,origin) values(b,now()+interval '1 day','staging_test');
 set local role service_role;
 d:=public.gw_v34_alert_preferences(b,'set_alert_preferences','{"email_digest_requested":true}');
 if d->>'email_digest_requested'<>'true' or d->>'email_delivery_enabled'<>'false' then raise exception 'Preference failed';end if;
 if public.gw_v34_alert_preferences(f,'alert_preferences','{}')->>'email_digest_requested'<>'false' then raise exception 'Preference isolation';end if;
 blocked:=false;begin perform public.gw_v34_alert_preferences(f,'set_alert_preferences','{"email_digest_requested":true}');exception when others then blocked:=true;end;if not blocked then raise exception 'Free preference';end if;
 d:=public.gw_v34_alert_preferences(b,'set_alert_preferences','{"email_digest_requested":false}');
 if d->>'email_digest_requested'<>'false' then raise exception 'Opt-out failed';end if;
 if jsonb_array_length(public.gw_v34_quality(o))<5 then raise exception 'Quality summary';end if;
 blocked:=false;begin perform public.gw_v34_quality(b);exception when others then blocked:=true;end;if not blocked then raise exception 'Quality access';end if;
 reset role;
 raise sqlstate 'PZ001' using message='rollback fixture';
 exception when sqlstate 'PZ001' then null;
 end;
end $$;
select 'email_preference_isolation_optout_no_delivery_and_quality_owner_passed' as result;