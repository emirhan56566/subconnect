-- Existing case invoice/payment register -> explicit test journal posting.
alter table gewerkora_erp.journal_document_links add column source_key text;
create unique index gw_journal_source_once on gewerkora_erp.journal_document_links(source_key) where source_key is not null;
alter table gewerkora_erp.journal_document_links add constraint gw_journal_source_format check(source_key is null or (document_id is not null and length(source_key) between 1 and 150));
create function gewerkora_erp.case_journal_proposals(p_job uuid)
returns table(source_key text,document_id uuid,document_number text,booked_on date,description text,debit text,credit text,cents bigint,posted boolean)
language sql stable set search_path=pg_catalog as $gw$
with doc as (
 select d.* from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id
 where l.job_id=p_job and d.kind='invoice' and not exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation')
), proposed as (
 select 'invoice:'||d.id||':net' source_key,d.id document_id,d.document_number,d.issue_date booked_on,'Test-Vermittlungserlös'::text description,'receivable'::text debit,'income'::text credit,d.net_cents cents from doc d where d.net_cents>0
 union all select 'invoice:'||d.id||':vat',d.id,d.document_number,d.issue_date,'Test-Ausgangssteuer','receivable','tax_test',d.vat_cents from doc d where d.vat_cents>0
 union all select 'payment:'||p.id::text,d.id,d.document_number,p.effective_on,'Testzahlung / Zahlungskorrektur',case when p.cents>0 then 'cash_test' else 'receivable' end,case when p.cents>0 then 'receivable' else 'cash_test' end,abs(p.cents)::bigint from doc d join gewerkora_erp.payment_entries p on p.document_id=d.id
)
select x.*,exists(select 1 from gewerkora_erp.journal_document_links l where l.source_key=x.source_key) from proposed x
$gw$;
revoke all on function gewerkora_erp.case_journal_proposals(uuid) from public,anon,authenticated,service_role;

create function gewerkora_erp.case_journal_preview(p_job uuid) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); doc uuid; manual boolean;
begin
 if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Unknown case' using errcode='42501';end if;
 select document_id into doc from gewerkora_erp.case_invoices where job_id=p_job;
 manual:=exists(select 1 from gewerkora_erp.journal_document_links where document_id=doc and source_key is null)
 or exists(select 1 from gewerkora_erp.lab_journal j join gewerkora_billing.test_documents d on d.document_number=j.reference and d.id=doc where not exists(select 1 from gewerkora_erp.journal_document_links l where l.journal_id=j.id));
 return jsonb_build_object('test_only',true,'document',doc,'manual_conflict',manual,
 'cancelled',exists(select 1 from gewerkora_billing.test_documents where original_id=doc and kind='cancellation'),
 'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.booked_on,x.source_key),'[]'::jsonb) from (select source_key,document_number,booked_on,description,debit,credit,cents::text cents,posted from gewerkora_erp.case_journal_proposals(p_job))x));
end $gw$;
create function gewerkora_erp.case_journal_post(p_job uuid,p_sources jsonb,p_test boolean) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); doc uuid; item record; jid bigint; n int:=0; actual jsonb; preview jsonb;
begin
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or jsonb_typeof(p_sources) is distinct from 'array' or jsonb_array_length(p_sources)>200 then raise exception 'Test-only guard';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Unknown case';end if;
 select document_id into strict doc from gewerkora_erp.case_invoices where job_id=p_job;
 perform pg_advisory_xact_lock(hashtextextended('gw-journal-document:'||doc::text,0));
 preview:=gewerkora_erp.case_journal_preview(p_job);
 if preview->>'manual_conflict'='true' or preview->>'cancelled'='true' then raise exception 'Manual or cancelled document requires individual reconciliation';end if;
 select coalesce(jsonb_agg(source_key order by source_key),'[]'::jsonb) into actual from gewerkora_erp.case_journal_proposals(p_job) where not posted;
 if actual is distinct from p_sources then raise exception 'Journal preview changed; refresh required' using errcode='40001';end if;
 for item in select * from gewerkora_erp.case_journal_proposals(p_job) where not posted order by booked_on,source_key loop
  insert into gewerkora_erp.lab_journal(actor_id,booked_on,reference,description,debit,credit,cents,request_key) values(auth.uid(),item.booked_on,item.document_number,item.description,item.debit,item.credit,item.cents,gen_random_uuid()) returning id into jid;
  insert into gewerkora_erp.journal_document_links(journal_id,actor_id,document_id,source_key) values(jid,auth.uid(),doc,item.source_key);
  n:=n+1;
 end loop;
 if n>0 then insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),'erp.journal.case_post',p_job);end if;
 return jsonb_build_object('recorded',true,'created',n,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.case_journal_preview(uuid),gewerkora_erp.case_journal_post(uuid,jsonb,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.case_journal_preview(uuid),gewerkora_erp.case_journal_post(uuid,jsonb,boolean) to authenticated;
create function public.gw_erp_case_journal_preview(p_job uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.case_journal_preview(p_job) $gw$;
create function public.gw_erp_case_journal_post(p_job uuid,p_sources jsonb,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.case_journal_post(p_job,p_sources,p_test) $gw$;
revoke all on function public.gw_erp_case_journal_preview(uuid),public.gw_erp_case_journal_post(uuid,jsonb,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_case_journal_preview(uuid),public.gw_erp_case_journal_post(uuid,jsonb,boolean) to authenticated;
-- Keep manual links and automated-source postings mutually exclusive.
create function gewerkora_erp.guard_journal_source_link() returns trigger
language plpgsql security definer set search_path=pg_catalog as $gw$
begin
 if new.document_id is null then return new;end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-journal-document:'||new.document_id::text,0));
 if exists(select 1 from gewerkora_erp.journal_document_links x where x.document_id=new.document_id and (x.source_key is null)<>(new.source_key is null)) then raise exception 'Manual and source-linked posting conflict' using errcode='23514';end if;
 return new;
end $gw$;
revoke all on function gewerkora_erp.guard_journal_source_link() from public,anon,authenticated,service_role;
create trigger gw_journal_source_link_guard before insert on gewerkora_erp.journal_document_links for each row execute function gewerkora_erp.guard_journal_source_link();
create function gewerkora_erp.guard_journal_source_reversal() returns trigger
language plpgsql security definer set search_path=pg_catalog as $gw$
begin
 if new.reversal_of is not null and exists(select 1 from gewerkora_erp.journal_document_links where journal_id=new.reversal_of and source_key is not null) then raise exception 'Correct source payment or document, not individual linked posting' using errcode='23514';end if;
 return new;
end $gw$;
revoke all on function gewerkora_erp.guard_journal_source_reversal() from public,anon,authenticated,service_role;
create trigger gw_journal_source_reversal_guard before insert on gewerkora_erp.lab_journal for each row execute function gewerkora_erp.guard_journal_source_reversal();
