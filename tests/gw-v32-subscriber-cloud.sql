do $$
declare o uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); x uuid:=gen_random_uuid(); s uuid; j uuid; f jsonb; blocked boolean; n integer;
begin
 if exists(select 1 from gewerkora_v2.owner_identity) then raise exception 'Fixture requires empty owner table';end if;
 begin
 insert into auth.users(id,email,email_confirmed_at) values(o,'owner-v32-fixture@example.invalid',now()),(b,'basic-v32-fixture@example.invalid',now()),(x,'free-v32-fixture@example.invalid',now());
 insert into gewerkora_v2.owner_identity(user_id) values(o);
 insert into gewerkora_v2.cloud_testers(user_id) values(b),(x);
 perform public.gw_v32_account(o,'grant_test_basic',jsonb_build_object('user_id',b,'days',30));
 if not (public.gw_v32_account(b,'account','{}')->>'basic')::boolean then raise exception 'Basic grant failed';end if;
 blocked:=false;begin perform public.gw_v32_account(x,'grant_test_basic',jsonb_build_object('user_id',x,'days',30));exception when others then blocked:=true;end;if not blocked then raise exception 'Self-grant';end if;
 f:=public.gw_v32_account(o,'subscribers','{}');if jsonb_array_length(f)<>2 then raise exception 'Subscriber list';end if;
 perform public.gw_v32_account(b,'save_search','{"name":"fixture","filters":{"cpv":"4531","country":"DEU","radius":"100","center_country":"DEU","center_city":"Koblenz"}}');
 select id into s from gewerkora_v2.sources where name='TED';
 insert into gewerkora_v2.jobs(kind,source_id,external_id,source_url,title,sector,region,public_description,fee_bps,deadline,status,published_at,cpv_codes,country_codes,performance_city,lat,lon,location_quality)
 values('information',s,'999999995-2026','https://ted.europa.eu/en/notice/-/detail/999999995-2026','Synthetic filter fixture','construction','Koblenz','test',0,now()+interval '10 days','open',clock_timestamp()+interval '1 second',array['45310000'],array['DEU'],'Koblenz',50.3569,7.5889,'performance_city') returning id into j;
 f:=public.gw_v32_catalog(b,1,'{"cpv":"4531","country":"DEU","city":"Koblenz","radius":"10","center_country":"DEU","center_city":"Koblenz"}');
 if not exists(select 1 from jsonb_array_elements(f->'items') a where a->>'id'=j::text) then raise exception 'Combined filter failed';end if;
 f:=public.gw_v32_catalog(b,1,'{"radius":"10","center_country":"DEU","center_city":"Berlin"}');
 if exists(select 1 from jsonb_array_elements(f->'items') a where a->>'id'=j::text) then raise exception 'Distance failed';end if;
 n:=gewerkora_v2.generate_tender_alerts();
 if n<1 or jsonb_array_length(public.gw_v32_account(b,'tender_alerts','{}'))<>1 then raise exception 'Alert failed';end if;
 if gewerkora_v2.generate_tender_alerts()<>0 then raise exception 'Alert duplicate';end if;
 perform public.gw_v32_account(o,'revoke_test_basic',jsonb_build_object('user_id',b));
 blocked:=false;begin perform public.gw_v32_account(b,'tender_alerts','{}');exception when others then blocked:=true;end;if not blocked then raise exception 'Expired alert leak';end if;
 if (public.gw_v32_account(b,'account','{}')->>'basic')::boolean then raise exception 'Revoke failed';end if;
 raise sqlstate 'PZ001' using message='rollback fixture';
 exception when sqlstate 'PZ001' then null;
 end;
end $$;
select 'subscriber_grant_revoke_filters_radius_alert_dedup_and_expiry_passed' as result;