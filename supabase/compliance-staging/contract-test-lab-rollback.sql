do $test$
declare t gewerkora_contract_test.terms%rowtype; s gewerkora_contract_test.terms%rowtype; mterms gewerkora_contract_test.terms%rowtype; b gewerkora_contract_test.proposals%rowtype; f gewerkora_contract_test.proposals%rowtype; a gewerkora_contract_test.acceptances%rowtype; a2 gewerkora_contract_test.acceptances%rowtype; m gewerkora_contract_test.memberships%rowtype; r gewerkora_contract_test.rights_receipts%rowtype; r2 gewerkora_contract_test.rights_receipts%rowtype; h text; denied boolean;
begin
 begin
 insert into gewerkora_contract_test.terms(audience,version,body) values('buyer_consumer','TEST-v1','TEST: synthetic buyer consumer agreement') returning * into t;
 insert into gewerkora_contract_test.terms(audience,version,body) values('supplier','TEST-v1','TEST: synthetic supplier agreement') returning * into s;
 insert into gewerkora_contract_test.terms(audience,version,body) values('membership_consumer','TEST-v1','TEST: synthetic membership agreement') returning * into mterms;
 if t.content_hash<>encode(sha256(convert_to(t.body,'UTF8')),'hex') then raise exception 'Hash mismatch';end if;
 insert into gewerkora_contract_test.proposals(case_key,buyer_key,supplier_key,buyer_kind,payer_side,gross_cents,terms_id,scope,success_condition,due_condition)
 values('TEST-BUYERCASE','TEST-BUYER-A','TEST-SUPPLIER-B','consumer','buyer',50000,t.id,'Synthetic mediation only','Synthetic principal contract','Synthetic agreed fee due') returning * into b;
 h:=gewerkora_contract_test.proposal_digest(b,t.content_hash);
 denied:=false;begin perform gewerkora_contract_test.accept_proposal(b.id,b.supplier_key,t.content_hash,h,true);exception when others then if sqlerrm<>'Explicit sole payer acceptance required' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Wrong payer accepted';end if;
 denied:=false;begin perform gewerkora_contract_test.accept_proposal(b.id,b.buyer_key,t.content_hash,h,false);exception when others then if sqlerrm<>'Explicit sole payer acceptance required' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Implicit acceptance allowed';end if;
 denied:=false;begin perform gewerkora_contract_test.accept_proposal(b.id,b.buyer_key,t.content_hash,repeat('0',64),true);exception when others then if sqlerrm<>'Exact version mismatch' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Incorrect proposal hash accepted';end if;
 denied:=false;begin perform gewerkora_contract_test.accept_proposal(b.id,b.buyer_key,repeat('0',64),h,true);exception when others then if sqlerrm<>'Exact version mismatch' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Incorrect terms hash accepted';end if;
 a:=gewerkora_contract_test.accept_proposal(b.id,b.buyer_key,t.content_hash,h,true);
 a2:=gewerkora_contract_test.accept_proposal(b.id,b.buyer_key,t.content_hash,h,true);
 if a.accepted_at is distinct from a2.accepted_at or (select count(*) from gewerkora_contract_test.acceptances where proposal_id=b.id)<>1 then raise exception 'Duplicate acceptance';end if;
 denied:=false;begin update gewerkora_contract_test.proposals set gross_cents=60000 where id=b.id;exception when others then if sqlerrm<>'Test contract evidence is immutable' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Price changed';end if;
 denied:=false;begin update gewerkora_contract_test.terms set body='TEST: changed body after acceptance' where id=t.id;exception when others then if sqlerrm<>'Test contract evidence is immutable' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Terms changed';end if;
 denied:=false;begin insert into gewerkora_contract_test.proposals(case_key,buyer_key,supplier_key,buyer_kind,payer_side,gross_cents,terms_id,scope,success_condition,due_condition) values(b.case_key,b.buyer_key,b.supplier_key,b.buyer_kind,'supplier',50000,s.id,b.scope,b.success_condition,b.due_condition);exception when unique_violation then denied:=true;end;
 if not denied then raise exception 'Second payer proposal accepted';end if;
 denied:=false;begin perform gewerkora_contract_test.record_right('TEST-WRONG-ACTOR',b.supplier_key,'withdrawal',b.id,null,null);exception when others then if sqlerrm<>'Test consumer contract not found' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Wrong actor withdrawal accepted';end if;
 r:=gewerkora_contract_test.record_right('TEST-WITHDRAWAL',b.buyer_key,'withdrawal',b.id,null,null);
 r2:=gewerkora_contract_test.record_right('TEST-WITHDRAWAL',b.buyer_key,'withdrawal',b.id,null,null);
 if r.id<>r2.id then raise exception 'Duplicate rights receipt';end if;
 denied:=false;begin perform gewerkora_contract_test.accept_proposal(b.id,b.buyer_key,t.content_hash,h,true);exception when others then if sqlerrm<>'Withdrawal recorded' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Reacceptance after withdrawal';end if;
 insert into gewerkora_contract_test.proposals(case_key,buyer_key,supplier_key,buyer_kind,payer_side,gross_cents,terms_id,scope,success_condition,due_condition)
 values('TEST-SUPPLIERCASE','TEST-BUYER-C','TEST-SUPPLIER-D','business','supplier',10000,s.id,'Synthetic mediation only','Synthetic principal contract','Synthetic agreed fee due') returning * into f;
 a:=gewerkora_contract_test.accept_proposal(f.id,f.supplier_key,s.content_hash,gewerkora_contract_test.proposal_digest(f,s.content_hash),true);
 if a.actor_key<>f.supplier_key then raise exception 'Supplier acceptance failed';end if;
 insert into gewerkora_contract_test.memberships(member_key,terms_id,label) values('TEST-BUYER-A',mterms.id,'TEST: membership fixture') returning * into m;
 denied:=false;begin perform gewerkora_contract_test.record_right('TEST-WRONG-MEMBER','TEST-BUYER-C','termination',null,m.id,null);exception when others then if sqlerrm<>'Wrong test member' then raise;end if;denied:=true;end;
 if not denied then raise exception 'Wrong member termination accepted';end if;
 r:=gewerkora_contract_test.record_right('TEST-TERMINATION',m.member_key,'termination',null,m.id,null);
 if r.kind<>'termination' or r.received_at is null then raise exception 'Termination receipt missing';end if;
 raise sqlstate 'P9901' using message='rollback successful assertions';
 exception when sqlstate 'P9901' then null;
 end;
end $test$;