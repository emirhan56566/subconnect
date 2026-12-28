do $test$
declare owner_id uuid; sid uuid:=gen_random_uuid(); doc uuid; r jsonb; i uuid; h text; denied boolean; t bigint:=floor(extract(epoch from now())); expected text; other uuid:=gen_random_uuid();
begin
 begin
 select user_id into strict owner_id from gewerkora_v2.owner_identity where singleton;
 select id into strict doc from gewerkora_billing.test_documents where request_key='invoice-demo-v1';
 select sha256_hex into strict expected from gewerkora_billing.test_artifacts where document_id=doc and format='pdf_preview';
 insert into auth.sessions(id,user_id,created_at,updated_at,not_after,aal) values(sid,owner_id,now(),now(),now()+interval '10 minutes','aal2'),(other,owner_id,now(),now(),now()+interval '10 minutes','aal2');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t-30)))::text,true);
 set local role authenticated;
 perform public.gw_owner_actions_unlock();
 r:=public.gw_owner_approval_prepare('test_invoice_review',doc,null);i:=(r->>'intent_id')::uuid;h:=r->>'hash';
 r:=public.gw_owner_test_invoice_pdf(i,h);
 if r->>'sha256' is distinct from expected or encode(sha256(decode(r->>'pdf_base64','base64')),'hex') is distinct from expected or r->>'mime_type' is distinct from 'application/pdf' then raise exception 'Wrong archived file';end if;
 denied:=false;begin perform public.gw_owner_test_invoice_pdf(i,repeat('0',64));exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Wrong hash allowed';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',other,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t-30)))::text,true);
 perform public.gw_owner_actions_unlock();
 denied:=false;begin perform public.gw_owner_test_invoice_pdf(i,h);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Different session allowed';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t-30)))::text,true);
 perform public.gw_owner_actions_lock();
 denied:=false;begin perform public.gw_owner_test_invoice_pdf(i,h);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Locked lease allowed';end if;
 perform public.gw_owner_actions_unlock();
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t+2)))::text,true);
 r:=public.gw_owner_approval_confirm(i,h);
 denied:=false;begin perform public.gw_owner_test_invoice_pdf(i,h);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Consumed intent allowed';end if;
 denied:=false;begin perform count(*) from gewerkora_billing.test_artifacts;exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Direct archive read allowed';end if;
 reset role;
 raise sqlstate 'P9901' using message='rollback successful assertions';
 exception when sqlstate 'P9901' then null;
 end;
end $test$;