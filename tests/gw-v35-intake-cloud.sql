do $$
declare o uuid; m text; j uuid; s jsonb;
begin
 select user_id into strict o from gewerkora_v2.owner_identity;
 select email into strict m from auth.users where id=o;
 begin
 set local role service_role;
 s:=public.gw_v35_test_request(o,m,'{"kind":"sos","trade":"Elektro","zip":"56068","title":"Fiktiver V35 Test","description":"Synthetische Leistungsbeschreibung","name":"Fiktives Testunternehmen","phone":"+49 000 000000","urgency":"Innerhalb von 24 Stunden","deadline":"2027-01-01T10:00","budget_cents":null}');
 j:=(s->>'id')::uuid;
 if public.gw_v35_track_request(o,j)->>'status'<>'pending' then raise exception 'Tracking failed';end if;
 if not exists(select 1 from jsonb_array_elements(public.gw_v35_owner_request_details(o)) x where x->>'job_id'=j::text and x->>'contact_phone'='+49 000 000000' and x->>'urgency'='Innerhalb von 24 Stunden') then raise exception 'Owner metadata failed';end if;
 if exists(select 1 from gewerkora_v2.jobs where id=j and public_description like '%+49%') then raise exception 'Phone leak';end if;
 reset role;
 raise sqlstate 'PZ001' using message='rollback fixture';
 exception when sqlstate 'PZ001' then null;
 end;
end $$;
select 'SOS intake owner tracking private contact and rollback passed' as result;