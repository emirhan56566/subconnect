do $$
declare o uuid; a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); j uuid; s jsonb;
begin
 select user_id into strict o from gewerkora_v2.owner_identity;
 begin
 insert into auth.users(id,email,email_confirmed_at,is_anonymous) values(a,'gw310-customer-a@example.invalid',now(),false),(b,'gw310-customer-b@example.invalid',now(),false);
 set local role service_role;
 perform public.gw_v310_customer(o,'enable','{"email":"gw310-customer-a@example.invalid"}');
 perform public.gw_v310_customer(o,'enable','{"email":"gw310-customer-b@example.invalid"}');
 perform public.gw_v310_customer(a,'save_profile','{"display_name":"Fiktive Testkundin","phone":"+49 0000"}');
 j:=(public.gw_v35_test_request(a,'gw310-customer-a@example.invalid','{"kind":"sos","trade":"Elektro","zip":"56068","title":"Fiktiver SOS-Abnahmetest","description":"Synthetische Leistungsbeschreibung","name":"Fiktiv","phone":"+49 000000","urgency":"Innerhalb von 24 Stunden","deadline":"2027-01-01T10:00","budget_cents":null}')->>'id')::uuid;
 if (public.gw_v310_customer(a,'my_requests','{}')->>'total')::int<>1 then raise exception 'request missing';end if;
 if (public.gw_v310_customer(b,'my_requests','{}')->>'total')::int<>0 then raise exception 'request leaked';end if;
 begin perform public.gw_v310_customer(b,'request',jsonb_build_object('job_id',j));raise sqlstate 'PZ002' using message='cross read';exception when sqlstate 'PZ002' then raise;when others then null;end;
 begin perform public.gw_v310_customer(b,'send',jsonb_build_object('job_id',j,'body','Fiktiv'));raise sqlstate 'PZ002' using message='cross write';exception when sqlstate 'PZ002' then raise;when others then null;end;
 perform public.gw_v310_customer(a,'send',jsonb_build_object('job_id',j,'body','Fiktive Rückfrage'));
 perform public.gw_v310_customer(o,'send',jsonb_build_object('job_id',j,'body','Fiktive Antwort'));
 if public.gw_v310_customer(a,'my_requests','{}')->'items'->0->>'unread'<>'1' then raise exception 'unread failed';end if;
 s:=public.gw_v310_customer(a,'request',jsonb_build_object('job_id',j));
 if jsonb_array_length(s->'messages')<>2 or s->'job'->>'urgency'<>'Innerhalb von 24 Stunden' then raise exception 'SOS detail/thread failed';end if;
 if (public.gw_v310_customer(a,'my_requests','{}')->'items'->0->>'unread')::int<>0 then raise exception 'read failed';end if;
 perform public.gw_v32_account(o,'grant_test_basic',jsonb_build_object('user_id',a,'days',1));
 if not gewerkora_v2.basic_active(a) then raise exception 'Basic missing';end if;
 perform public.gw_v310_customer(o,'disable',jsonb_build_object('user_id',a));
 if public.gw_v2_cloud_allowed(a) or gewerkora_v2.basic_active(a) then raise exception 'revocation failed';end if;
 reset role;raise sqlstate 'PZ001' using message='rollback';
 exception when sqlstate 'PZ001' then null;
 end;
end $$;
select 'SOS customer intake, private request list, isolation, messaging, unread status, test Basic and revocation passed; rolled back' as result;