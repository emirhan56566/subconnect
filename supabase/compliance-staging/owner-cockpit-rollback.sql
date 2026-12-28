do $test$
declare owner_id uuid; sid uuid:=gen_random_uuid(); outsider uuid:=gen_random_uuid(); osid uuid:=gen_random_uuid(); r jsonb; denied boolean;
begin
 begin
 select user_id into strict owner_id from gewerkora_v2.owner_identity where singleton;
 insert into auth.users(id,email,email_confirmed_at,is_anonymous) values(outsider,'cockpit-rollback@example.invalid',now(),false);
 insert into auth.sessions(id,user_id,created_at,updated_at,not_after) values(sid,owner_id,now(),now(),now()+interval '10 minutes'),(osid,outsider,now(),now(),now()+interval '10 minutes');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',sid)::text,true);
 set local role authenticated;
 r:=public.gw_owner_cockpit_overview();
 if r->>'mode' is distinct from 'staging_read_only' or r#>>'{finance,manual_send_enabled}' is distinct from 'false' or r#>>'{gates,production_release}' is distinct from 'false' or r#>>'{finance,test_document_count}' is null then raise exception 'Unexpected owner snapshot';end if;
 if r ? 'session_id' or r ? 'user_id' then raise exception 'Private identity leaked';end if;
 denied:=false;
 begin perform count(*) from gewerkora_billing.issuer_profile;exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Underlying tax profile accessible';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',outsider,'role','authenticated','session_id',osid)::text,true);
 denied:=false;begin perform public.gw_owner_cockpit_overview();exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Outsider received cockpit';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',osid)::text,true);
 denied:=false;begin perform public.gw_owner_cockpit_overview();exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Mismatched session allowed';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated')::text,true);
 denied:=false;begin perform public.gw_owner_cockpit_overview();exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Missing session allowed';end if;
 reset role;
 update auth.sessions set not_after=now()-interval '1 second' where id=sid;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',sid)::text,true);
 set local role authenticated;
 denied:=false;begin perform public.gw_owner_cockpit_overview();exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Expired session allowed';end if;
 reset role;
 raise sqlstate 'P9901' using message='rollback successful assertions';
 exception when sqlstate 'P9901' then null;
 end;
end $test$;