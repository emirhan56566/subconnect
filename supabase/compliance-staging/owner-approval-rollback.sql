do $test$
declare owner_id uuid; sid uuid:=gen_random_uuid(); doc uuid; r jsonb; i uuid; h text; denied boolean; t bigint:=floor(extract(epoch from now())); n bigint;
begin
 begin
 select user_id into strict owner_id from gewerkora_v2.owner_identity where singleton;
 if not exists(select 1 from auth.mfa_factors where user_id=owner_id and status='verified' and factor_type='totp') then raise exception 'Owner TOTP enrollment needed for test';end if;
 select id into strict doc from gewerkora_billing.test_documents where request_key='invoice-demo-v1';
 insert into auth.sessions(id,user_id,created_at,updated_at,not_after,aal) values(sid,owner_id,now(),now(),now()+interval '10 minutes','aal2');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t-30)))::text,true);
 set local role authenticated;
 denied:=false;begin perform public.gw_owner_approval_prepare('test_invoice_review',doc,null);exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Unleased preparation accepted';end if;
 r:=public.gw_owner_actions_unlock();
 if r->>'unlocked'<>'true' then raise exception 'Unlock failed';end if;
 r:=public.gw_owner_approval_prepare('test_invoice_review',doc,null);i:=(r->>'intent_id')::uuid;h:=r->>'hash';
 if r#>>'{payload,gross_cents}'<>'50000' or r#>>'{payload,send_enabled}'<>'false' then raise exception 'Wrong preview';end if;
 denied:=false;begin perform public.gw_owner_approval_confirm(i,h);exception when insufficient_privilege then if sqlerrm<>'Verify TOTP after preview' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Old TOTP accepted';end if;
 -- Simulated claims only: t+2 within the server's 5-second clock skew allowance.
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t+2)))::text,true);
 denied:=false;begin perform public.gw_owner_approval_confirm(i,repeat('0',64));exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Wrong hash accepted';end if;
 r:=public.gw_owner_approval_confirm(i,h);
 if r->>'outcome' is distinct from 'test_review_only' or r->>'invoice_sent' is distinct from 'false' then raise exception 'Unexpected result';end if;
 denied:=false;begin perform public.gw_owner_approval_confirm(i,h);exception when unique_violation then denied:=true;end;
 if not denied then raise exception 'Replay accepted';end if;
 perform public.gw_owner_actions_lock();
 denied:=false;begin perform public.gw_owner_approval_prepare('test_invoice_review',doc,null);exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Locked session accepted';end if;
 perform public.gw_owner_actions_unlock();
 reset role;
 update gewerkora_admin_security.action_leases set last_activity=now()-interval '16 minutes' where session_id=sid;
 set local role authenticated;
 denied:=false;begin perform public.gw_owner_approval_prepare('test_invoice_review',doc,null);exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Idle lease accepted';end if;
 denied:=false;begin perform count(*) from gewerkora_admin_security.approval_events;exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Direct audit access allowed';end if;
 reset role;
 select count(*) into n from gewerkora_admin_security.approval_events where intent_id=i;
 if n<>1 then raise exception 'Audit event missing';end if;
 raise sqlstate 'P9901' using message='rollback successful assertions';
 exception when sqlstate 'P9901' then null;
 end;
end $test$;