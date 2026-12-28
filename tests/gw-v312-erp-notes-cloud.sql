do $$
declare o uuid; a uuid:=gen_random_uuid(); j uuid; j2 uuid; e text:='gw-note-'||a||'@example.invalid'; d jsonb; blocked boolean;
begin
 select user_id into strict o from gewerkora_v2.owner_identity;
 begin
  insert into auth.users(id,email,email_confirmed_at,is_anonymous) values(a,e,now(),false);
  set local role service_role;
  perform public.gw_v310_customer(o,'enable',jsonb_build_object('email',e));
  j:=(public.gw_v35_test_request(a,e,'{"kind":"sos","trade":"Elektro","zip":"56068","title":"Fiktiver ERP-Notiztest","description":"Synthetische Leistungsbeschreibung","name":"Fiktiv","phone":"+49 000000","urgency":"Innerhalb von 24 Stunden","deadline":"2027-01-01T10:00","budget_cents":null}')->>'id')::uuid;
  j2:=(public.gw_v35_test_request(a,e,'{"kind":"sos","trade":"Elektro","zip":"56068","title":"Zweiter fiktiver ERP-Notiztest","description":"Synthetische Leistungsbeschreibung","name":"Fiktiv","phone":"+49 000000","urgency":"Innerhalb von 24 Stunden","deadline":"2027-01-01T10:00","budget_cents":null}')->>'id')::uuid;
  perform public.gw_v36_operations(o,'case_save',jsonb_build_object('job_id',j,'stage','research','priority','urgent','next_action','Fiktive Recherche','followup_on',''));
  d:=public.gw_v36_operations(o,'note_add',jsonb_build_object('job_id',j,'body',' Fiktive interne Notiz '));
  if d->>'ok'<>'true' then raise exception 'Note write not acknowledged';end if;
  d:=public.gw_v36_operations(o,'case',jsonb_build_object('job_id',j));
  if d->'work'->>'stage'<>'research' or d->'work'->>'next_action'<>'Fiktive Recherche' or jsonb_array_length(d->'notes')<>1 or d->'notes'->0->>'body'<>'Fiktive interne Notiz' then raise exception 'Note/work persisted incorrectly';end if;
  if not exists(select 1 from jsonb_array_elements(d->'history') x where x->>'action'='ops.note_add') then raise exception 'Audit entry missing';end if;
  d:=public.gw_v36_operations(o,'case',jsonb_build_object('job_id',j2));
  if jsonb_array_length(d->'notes')<>0 then raise exception 'Cross-case note leak';end if;
  blocked:=false;begin perform public.gw_v36_operations(a,'case',jsonb_build_object('job_id',j));exception when others then blocked:=true;end;if not blocked then raise exception 'Customer can read private ERP notes';end if;
  blocked:=false;begin perform public.gw_v36_operations(a,'note_add',jsonb_build_object('job_id',j,'body','Unzulässige Notiz'));exception when others then blocked:=true;end;if not blocked then raise exception 'Customer can add private ERP notes';end if;
  d:=public.gw_v310_customer(a,'request',jsonb_build_object('job_id',j));
  if d::text like '%Fiktive interne Notiz%' then raise exception 'Internal note exposed in customer portal';end if;
  reset role;
  raise sqlstate 'PZ001' using message='rollback fixture';
 exception when sqlstate 'PZ001' then null;
 end;
end $$;
select 'Owner ERP note save, refresh, audit, case isolation, and customer access denial passed; rolled back' as result;