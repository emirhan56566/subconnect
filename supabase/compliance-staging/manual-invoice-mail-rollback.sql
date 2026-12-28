do $test$
declare actor uuid; sid uuid:=gen_random_uuid(); doc uuid; r jsonb; pid uuid; h text; aid uuid; denied boolean; t bigint:=floor(extract(epoch from now())); expected text;
begin
 begin
 select user_id into strict actor from gewerkora_v2.owner_identity where singleton;
 select id into strict doc from gewerkora_billing.test_documents where request_key='invoice-demo-v1';
 select sha256_hex into strict expected from gewerkora_billing.test_artifacts where document_id=doc and format='pdf_preview';
 insert into auth.sessions(id,user_id,created_at,updated_at,not_after,aal) values(sid,actor,now(),now(),now()+interval '10 minutes','aal2');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',actor,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t-30)))::text,true);
 set local role authenticated;
 denied:=false;begin perform public.gw_invoice_mail_prepare(doc);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Unleased preview accepted';end if;
 perform public.gw_owner_actions_unlock();
 r:=public.gw_invoice_mail_prepare(doc);pid:=(r->>'id')::uuid;h:=r->>'hash';
 if r#>>'{payload,to}' is distinct from 'delivered@resend.dev' or r#>>'{payload,pdf_sha256}' is distinct from expected or r#>>'{payload,test_only}' is distinct from 'true' then raise exception 'Wrong preview';end if;
 denied:=false;begin perform public.gw_invoice_mail_consume(pid,h);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Old TOTP allowed';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',actor,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t+2)))::text,true);
 denied:=false;begin perform public.gw_invoice_mail_consume(pid,repeat('0',64));exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Wrong hash allowed';end if;
 r:=public.gw_invoice_mail_consume(pid,h);aid:=(r->>'attempt_id')::uuid;
 if encode(sha256(decode(r->>'pdf_base64','base64')),'hex') is distinct from expected then raise exception 'Incorrect attachment';end if;
 denied:=false;begin perform public.gw_invoice_mail_consume(pid,h);exception when unique_violation then denied:=true;end;if not denied then raise exception 'Replay allowed';end if;
 denied:=false;begin perform public.gw_invoice_mail_prepare(doc);exception when unique_violation then denied:=true;end;if not denied then raise exception 'Second send allowed';end if;
 denied:=false;begin perform public.gw_invoice_mail_record(aid,'accepted',gen_random_uuid(),200,null);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Owner forged status';end if;
 r:=public.gw_invoice_mail_status();if r->0->>'send_status' is distinct from 'uncertain' then raise exception 'Unconfirmed provider result not marked uncertain';end if;
 reset role;
 perform set_config('request.jwt.claims','{"role":"service_role"}',true);
 set local role service_role;
 perform public.gw_invoice_mail_record(aid,'accepted','12345678-1234-1234-1234-123456789abc',200,null);
 perform public.gw_invoice_mail_record(aid,'status_checked',null,200,'delivered');
 reset role;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',actor,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t+2)))::text,true);
 set local role authenticated;
 r:=public.gw_invoice_mail_status();if r->0->>'delivery_status' is distinct from 'delivered' or r->0->>'send_status' is distinct from 'accepted' then raise exception 'Status not reported';end if;
 reset role;
 raise sqlstate 'P9901' using message='rollback successful assertions';
 exception when sqlstate 'P9901' then null;
 end;
end $test$;