do $test$
declare owner_id uuid; sid uuid:=gen_random_uuid(); outsider uuid:=gen_random_uuid(); osid uuid:=gen_random_uuid(); r jsonb; denied boolean;
begin
 begin
 select user_id into strict owner_id from gewerkora_v2.owner_identity where singleton;
 insert into auth.users(id,email,email_confirmed_at,is_anonymous) values(outsider,'security-rollback@example.invalid',now(),false);
 insert into auth.sessions(id,user_id,created_at,updated_at,not_after,aal) values(sid,owner_id,now(),now(),now()+interval '10 minutes','aal1'),(osid,outsider,now(),now(),now()+interval '10 minutes','aal1');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',sid,'aal','aal1')::text,true);
 set local role authenticated;
 r:=public.gw_owner_security_status();
 if r->>'mode' is distinct from 'staging_security' or r->>'fresh_totp' is distinct from 'false' or r->>'real_approvals_enabled' is distinct from 'false' then raise exception 'Incorrect status';end if;
 denied:=false;begin perform public.gw_owner_security_confirm_test(gen_random_uuid());exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'AAL1 confirmation accepted';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',floor(extract(epoch from now())))))::text,true);
 denied:=false;begin perform public.gw_owner_security_confirm_test(gen_random_uuid());exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Token AAL inconsistent with live session accepted';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',outsider,'role','authenticated','session_id',osid,'aal','aal1')::text,true);
 denied:=false;begin perform public.gw_owner_security_status();exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Outsider status allowed';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',osid,'aal','aal1')::text,true);
 denied:=false;begin perform public.gw_owner_security_status();exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Mismatched session allowed';end if;
 denied:=false;begin perform count(*) from gewerkora_admin_security.test_confirmations;exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Direct audit access allowed';end if;
 reset role;
 update auth.sessions set not_after=now()-interval '1 second' where id=sid;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',sid,'aal','aal1')::text,true);
 set local role authenticated;
 denied:=false;begin perform public.gw_owner_security_status();exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Expired session allowed';end if;
 reset role;
 raise sqlstate 'P9901' using message='rollback successful assertions';
 exception when sqlstate 'P9901' then null;
 end;
end $test$;