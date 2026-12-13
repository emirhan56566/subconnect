do $test$
declare owner_id uuid; sid uuid:=gen_random_uuid(); supplier uuid:=gen_random_uuid(); company uuid; scope uuid; r jsonb; i uuid; h text; cat text; d date:=(now() at time zone 'Europe/Berlin')::date; t bigint:=floor(extract(epoch from now())); denied boolean;
begin
 begin
 select user_id into strict owner_id from gewerkora_v2.owner_identity where singleton;
 insert into auth.users(id,email) values(supplier,'approval-quality-rollback@example.invalid');
 insert into gewerkora_v2.companies(user_id,name,sector,region,review_status) values(supplier,'TEST approval quality fixture','Elektro','DE','approved') returning id into company;
 scope:=gewerkora_quality.open_scope(owner_id,company,'Elektro','DE');
 insert into auth.sessions(id,user_id,created_at,updated_at,not_after,aal) values(sid,owner_id,now(),now(),now()+interval '10 minutes','aal2');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t-30)))::text,true);
 set local role authenticated;
 r:=public.gw_owner_actions_overview();
 if r->>'unlocked'<>'false' or jsonb_array_length(r->'test_invoices')<>0 or jsonb_array_length(r->'quality_scopes')<>0 then raise exception 'Locked overview disclosed records';end if;
 perform public.gw_owner_actions_unlock();
 denied:=false;begin perform public.gw_owner_approval_prepare('quality_clear',scope,'Synthetic owner decision');exception when others then if sqlerrm<>'Required evidence or company approval missing' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Incomplete scope accepted';end if;
 reset role;
 foreach cat in array array['identity','business_registration','commercial_register','trade_authorization','qualification','liability_insurance'] loop
 perform gewerkora_quality.record_evidence(owner_id,scope,cat,'verified','TEST synthetic reference','Synthetic check only',d+1,d+1);
 end loop;
 set local role authenticated;
 r:=public.gw_owner_approval_prepare('quality_clear',scope,'Synthetic owner decision');i:=(r->>'intent_id')::uuid;h:=r->>'hash';
 reset role;
 perform gewerkora_quality.record_evidence(owner_id,scope,'identity','verified','TEST updated reference','Synthetic replacement check',d+1,d+1);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t+2)))::text,true);
 set local role authenticated;
 denied:=false;begin perform public.gw_owner_approval_confirm(i,h);exception when insufficient_privilege then if sqlerrm<>'Approval payload changed' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Changed evidence approved';end if;
 r:=public.gw_owner_approval_prepare('quality_clear',scope,'Synthetic fresh decision');i:=(r->>'intent_id')::uuid;h:=r->>'hash';
 r:=public.gw_owner_approval_confirm(i,h);
 if r->>'outcome' is distinct from 'staging_quality_decision' or r->>'production_eligible' is distinct from 'false' then raise exception 'Unexpected clearance result';end if;
 reset role;
 if gewerkora_quality.assess(owner_id,scope)->>'status' is distinct from 'test_cleared' then raise exception 'Decision not applied';end if;
 set local role authenticated;
 r:=public.gw_owner_approval_prepare('quality_suspend',scope,'Synthetic suspension decision');i:=(r->>'intent_id')::uuid;h:=r->>'hash';
 r:=public.gw_owner_approval_confirm(i,h);
 reset role;
 if gewerkora_quality.assess(owner_id,scope)->>'status' is distinct from 'suspended' then raise exception 'Suspension not applied';end if;
 raise sqlstate 'P9901' using message='rollback successful assertions';
 exception when sqlstate 'P9901' then null;
 end;
end $test$;