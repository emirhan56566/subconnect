do $test$
declare actor uuid; sid uuid:=gen_random_uuid(); doc uuid; job uuid; r jsonb; rev bigint; denied boolean; t bigint:=floor(extract(epoch from now())); today date:=(now() at time zone 'Europe/Berlin')::date; c jsonb;
begin
 begin
 select user_id into strict actor from gewerkora_v2.owner_identity where singleton;
 select id into strict doc from gewerkora_billing.test_documents where request_key='invoice-demo-v1';
 select id into strict job from gewerkora_v2.jobs where kind in ('request','sos','direct') order by created_at limit 1;
 c:=public.gw_v36_operations(actor,'cases','{"filter":"all"}');if not (c ? 'traffic_counts') or jsonb_array_length(c->'items')=0 then raise exception 'Traffic overview missing';end if;
 foreach r in array array[public.gw_v36_operations(actor,'cases','{"filter":"red"}'),public.gw_v36_operations(actor,'cases','{"filter":"yellow"}'),public.gw_v36_operations(actor,'cases','{"filter":"green"}'),public.gw_v36_operations(actor,'cases','{"filter":"grey"}')] loop
 if not (r ? 'traffic_counts') then raise exception 'Traffic filter missing';end if;
 end loop;
 insert into auth.sessions(id,user_id,created_at,updated_at,not_after,aal) values(sid,actor,now(),now(),now()+interval '10 minutes','aal2');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',actor,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t-30)))::text,true);
 set local role authenticated;
 denied:=false;begin perform public.gw_invoice_status_add(doc,'paid',today,'TEST manual note',0);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Unleased status accepted';end if;
 perform public.gw_owner_actions_unlock();
 r:=public.gw_invoice_status_add(doc,'paid',today,'TEST manual note',0);rev:=(r->>'revision')::bigint;
 if r->>'external_action' is distinct from 'false' then raise exception 'Unexpected external effect';end if;
 denied:=false;begin perform public.gw_invoice_status_add(doc,'reminder_1',today,'TEST stale update',0);exception when serialization_failure then denied:=true;end;if not denied then raise exception 'Stale update accepted';end if;
 r:=public.gw_invoice_status_add(doc,'disputed',today,'TEST correction',rev);
 if r->>'status' is distinct from 'disputed' then raise exception 'Correction failed';end if;
 r:=public.gw_invoice_status_list();if not exists(select 1 from jsonb_array_elements(r) x where x->>'id'=doc::text and x->>'status'='disputed' and jsonb_array_length(x->'history')=2) then raise exception 'Status history missing';end if;
 r:=public.gw_owner_case_dossier(job);
 if r->>'job_id' is distinct from job::text or r->>'invoice_linked' is distinct from 'false' or r->>'provider_verified_payment' is distinct from 'false' then raise exception 'Dossier mismatch';end if;
 r:=public.gw_owner_case_contact_add(job,'TEST name','TEST firm','TEST address','','test@example.invalid','TEST internal annotation',0);
 if r->>'verified_identity_changed' is distinct from 'false' or r->>'external_action' is distinct from 'false' then raise exception 'Contact side effect';end if;
 r:=public.gw_owner_case_dossier(job);
 if r#>>'{contact_annotation,name}' is distinct from 'TEST name' then raise exception 'Annotation not shown';end if;
 denied:=false;begin perform count(*) from gewerkora_admin_security.invoice_status_history;exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Direct history read allowed';end if;
 reset role;
 raise sqlstate 'P9901' using message='rollback successful assertions';
 exception when sqlstate 'P9901' then null;
 end;
end $test$;