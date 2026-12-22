do $test$
declare owner_id uuid; outsider uuid:=gen_random_uuid(); supplier uuid:=gen_random_uuid(); company uuid; scope uuid; a jsonb; d date:=(now() at time zone 'Europe/Berlin')::date; cat text; denied boolean;
begin
 begin
 select user_id into strict owner_id from gewerkora_v2.owner_identity where singleton;
 insert into auth.users(id,email) values(outsider,'quality-outsider@example.invalid'),(supplier,'quality-supplier@example.invalid');
 insert into gewerkora_v2.companies(user_id,name,sector,region,review_status) values(supplier,'TEST quality fixture','Elektro','DE','approved') returning id into company;
 denied:=false;begin perform gewerkora_quality.open_scope(outsider,company,'Elektro','DE');exception when others then if sqlerrm<>'Owner approval required' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Outsider allowed';end if;
 denied:=false;begin perform gewerkora_quality.open_scope(owner_id,company,'Elektro','FR');exception when others then if sqlerrm<>'Country-specific review not configured' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Unconfigured country allowed';end if;
 scope:=gewerkora_quality.open_scope(owner_id,company,'Elektro','DE');
 a:=gewerkora_quality.assess(owner_id,scope);
 if jsonb_array_length(a->'missing_or_expired')<>6 then raise exception 'Missing evidence not detected';end if;
 denied:=false;begin perform gewerkora_quality.decide(owner_id,scope,'cleared','Synthetic owner review');exception when others then if sqlerrm<>'Required evidence or company approval missing' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Incomplete review cleared';end if;
 denied:=false;begin perform gewerkora_quality.record_evidence(owner_id,scope,'liability_insurance','not_applicable','TEST','Synthetic policy exception',null,d+1);exception when check_violation then denied:=true;end;
 if not denied then raise exception 'Insurance bypassed';end if;
 denied:=false;begin perform gewerkora_quality.record_evidence(owner_id,scope,'liability_insurance','verified','TEST','Synthetic policy expired',d-1,d-1);exception when others then if sqlerrm<>'Invalid review or validity date' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Expired evidence accepted';end if;
 foreach cat in array array['identity','business_registration','commercial_register','trade_authorization','qualification','liability_insurance'] loop
 perform gewerkora_quality.record_evidence(owner_id,scope,cat,'verified','TEST synthetic reference','Synthetic check only',d+1,d+1);
 end loop;
 a:=gewerkora_quality.assess(owner_id,scope);
 if a->>'status' is distinct from 'owner_review_required' then raise exception 'Premature clearance: %',a;end if;
 perform gewerkora_quality.decide(owner_id,scope,'cleared','Synthetic manual clearance');
 a:=gewerkora_quality.assess(owner_id,scope);
 if a->>'status' is distinct from 'test_cleared' or a->>'production_eligible' is distinct from 'false' then raise exception 'Test clearance failed';end if;
 a:=gewerkora_quality.assess(owner_id,scope,d+2);
 if a->>'status' is distinct from 'incomplete_or_expired' then raise exception 'Expiry not detected';end if;
 perform gewerkora_quality.record_evidence(owner_id,scope,'identity','verified','TEST replacement','Synthetic replacement check',d+1,d+1);
 if gewerkora_quality.assess(owner_id,scope)->>'status' is distinct from 'owner_review_required' then raise exception 'Old clearance remained active';end if;
 perform gewerkora_quality.decide(owner_id,scope,'cleared','Synthetic second clearance');
 perform gewerkora_quality.decide(owner_id,scope,'suspended','Synthetic manual suspension');
 if gewerkora_quality.assess(owner_id,scope)->>'status' is distinct from 'suspended' then raise exception 'Suspension failed';end if;
 perform gewerkora_quality.decide(owner_id,scope,'cleared','Synthetic reviewed restoration');
 update gewerkora_v2.companies set review_status='suspended' where id=company;
 if gewerkora_quality.assess(owner_id,scope)->>'status' is distinct from 'suspended' then raise exception 'Company suspension ignored';end if;
 denied:=false;begin update gewerkora_quality.evidence set reasoning='Changed history' where scope_id=scope;exception when others then if sqlerrm<>'Quality history is append-only' then raise;end if;denied:=true;end;
 if not denied then raise exception 'History changed';end if;
 raise sqlstate 'P9901' using message='rollback successful assertions';
 exception when sqlstate 'P9901' then null;
 end;
end $test$;