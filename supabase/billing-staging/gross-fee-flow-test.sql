-- Rollback-only integration test. NEVER use synthetic provider references to settle a real commission.
do $$
declare j uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); x uuid:=gen_random_uuid(); bc uuid:=gen_random_uuid(); sc uuid:=gen_random_uuid(); owner_id uuid; oid uuid; cid uuid; ver text; quote jsonb; blocked boolean;
begin
 begin
 select user_id into strict owner_id from gewerkora_v2.owner_identity limit 1;
 select terms_version into strict ver from gewerkora_v2.settings where singleton and staging_enabled;
 insert into auth.users(id,email,email_confirmed_at) values(b,'billing-buyer-'||b||'@example.invalid',now()),(s,'billing-supplier-'||s||'@example.invalid',now()),(x,'billing-outsider-'||x||'@example.invalid',now());
 insert into gewerkora_v2.cloud_testers(user_id) values(b),(s);
 insert into gewerkora_v2.companies(id,user_id,name,sector,region,review_status) values(bc,b,'Synthetic buyer','Test','Test','approved'),(sc,s,'Synthetic supplier','Test','Test','approved');
 insert into gewerkora_v2.jobs(id,kind,company_id,title,sector,region,public_description,fee_bps,budget_cents,status) values(j,'direct',bc,'Synthetic billing flow','Test','Test','Synthetic only',1000,100000,'open');
 oid:=gewerkora_v2.submit_offer(s,j,100000,'Synthetic offer',ver,true);
 perform gewerkora_v2.select_offer(b,j,oid,'Synthetic selection');
 perform gewerkora_v2.approve_award(owner_id,j);
 perform gewerkora_v2.confirm_contract(b,j,'buyer','Synthetic confirmation');
 if exists(select 1 from gewerkora_v2.commissions where job_id=j) or exists(select 1 from gewerkora_billing.fee_drafts where job_id=j) then raise exception 'Premature billing';end if;
 perform gewerkora_v2.confirm_contract(s,j,'supplier','Synthetic confirmation');
 select id into strict cid from gewerkora_v2.commissions where job_id=j and status='unpaid' and amount_cents=10000 and debtor_company_id=sc;
 if (select count(*) from gewerkora_billing.fee_drafts where commission_id=cid and state='draft' and fee_amount_cents=10000 and currency='EUR')<>1 then raise exception 'Fee draft mismatch';end if;
 quote:=public.gw_billing_fee_quote(s,cid);
 if quote is null or quote->>'fee_amount_cents' is distinct from '10000' or quote->>'checkout_enabled' is distinct from 'false' or quote->>'tax_review_required' is distinct from 'true' then raise exception 'Quote mismatch';end if;
 if quote->>'price_basis' is distinct from 'gross_inclusive' or quote->>'gross_amount_cents' is distinct from '10000' or quote->>'net_amount_cents' is distinct from '8403' or quote->>'vat_amount_cents' is distinct from '1597' or quote->>'vat_rate_bps' is distinct from '1900' then raise exception 'Gross fee split mismatch';end if;
 if public.gw_billing_fee_quote(b,cid) is not null or public.gw_billing_fee_quote(x,cid) is not null or public.gw_billing_fee_quote(owner_id,cid) is not null then raise exception 'Unauthorized fee quote';end if;
 update gewerkora_v2.companies set review_status='suspended' where id=sc;
 if public.gw_billing_fee_quote(s,cid) is not null then raise exception 'Suspended supplier accepted';end if;
 update gewerkora_v2.companies set review_status='approved' where id=sc;
 blocked:=false;
 begin perform gewerkora_v2.release_contacts(owner_id,j);exception when others then blocked:=true;end;
 if not blocked then raise exception 'Contact release without payment';end if;
 blocked:=false;
 begin update gewerkora_v2.commissions set status='paid' where id=cid;exception when check_violation then blocked:=true;end;
 if not blocked then raise exception 'Missing payment evidence accepted';end if;
 -- Simulate a provider-confirmed result only inside the rollback subtransaction.
 -- This is a state-machine test, not a provider signature/transaction test.
 update gewerkora_v2.commissions set status='paid',paid_at=now(),payment_provider_ref='synthetic-rollback-'||cid,verified_event_ref='synthetic-rollback-event-'||cid where id=cid;
 update gewerkora_v2.jobs set status='paid' where id=j;
 if public.gw_billing_fee_quote(s,cid) is not null then raise exception 'Paid commission offered for checkout';end if;
 perform gewerkora_v2.release_contacts(owner_id,j);
 if (select status from gewerkora_v2.jobs where id=j) is distinct from 'released' then raise exception 'Post-payment release failed';end if;
 if not exists(select 1 from gewerkora_v2.awards where job_id=j and released_at is not null and released_by=owner_id) then raise exception 'Release evidence absent';end if;
 if exists(select 1 from gewerkora_mail.outbox where job_id=j and event_kind in('invoice_issued','payment_confirmed')) then raise exception 'Premature financial email';end if;
 raise sqlstate 'P9901' using message='rollback successful assertions';
 exception when sqlstate 'P9901' then null;
 end;
end $$;