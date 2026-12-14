-- Test-document linkage and signed monthly tax register summary.
create table gewerkora_erp.journal_document_links(
 journal_id bigint primary key references gewerkora_erp.lab_journal(id),actor_id uuid not null references auth.users(id),
 document_id uuid references gewerkora_billing.test_documents(id),bill_id uuid references gewerkora_erp.incoming_bills(id),
 created_at timestamptz not null default now(),check(num_nonnulls(document_id,bill_id)=1)
);
alter table gewerkora_erp.journal_document_links enable row level security;
revoke all on gewerkora_erp.journal_document_links from public,anon,authenticated,service_role;
create trigger immutable_journal_document_links before update or delete on gewerkora_erp.journal_document_links for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_erp.journal_documents_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session();
begin
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 return jsonb_build_object('locked',false,'test_only',true,
 'documents',(select coalesce(jsonb_agg(to_jsonb(x) order by x.dt desc,x.id),'[]'::jsonb) from (select id,document_number label,issue_date dt,'outgoing' direction,gross_cents::text cents from gewerkora_billing.test_documents union all select id,invoice_ref,issue_on,'incoming',gross_cents::text from gewerkora_erp.incoming_bills order by dt desc,id limit 200)x),
 'links',(select coalesce(jsonb_agg(to_jsonb(x) order by x.seq desc),'[]'::jsonb) from (select l.journal_id seq,l.journal_id::text journal_id,coalesce(l.document_id,l.bill_id) document_id,case when l.document_id is not null then 'outgoing' else 'incoming' end direction,coalesce(d.document_number,b.invoice_ref) label from gewerkora_erp.journal_document_links l left join gewerkora_billing.test_documents d on d.id=l.document_id left join gewerkora_erp.incoming_bills b on b.id=l.bill_id order by l.journal_id desc limit 200)x),
 'tax_months',(select coalesce(jsonb_agg(to_jsonb(x) order by x.period_key desc),'[]'::jsonb) from (select period_key,sum(out_vat)::text outgoing_vat,sum(in_vat)::text incoming_tax,(sum(out_vat)-sum(in_vat))::text difference from (select to_char(issue_date,'YYYY-MM') as period_key,vat_cents out_vat,0::bigint in_vat from gewerkora_billing.test_documents union all select to_char(issue_on,'YYYY-MM'),0::bigint,tax_cents from gewerkora_erp.incoming_bills)y group by period_key order by period_key desc limit 36)x));
end $gw$;
create function gewerkora_erp.journal_document_link(p_journal bigint,p_direction text,p_document uuid,p_test boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh();
begin
 perform gewerkora_admin_security.require_lease();
 if p_test is distinct from true or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) or p_direction is null or p_direction not in ('outgoing','incoming') then raise exception 'Test-only guard';end if;
 if not exists(select 1 from gewerkora_erp.lab_journal where id=p_journal) then raise exception 'Unknown journal entry';end if;
 if p_direction='outgoing' and not exists(select 1 from gewerkora_billing.test_documents where id=p_document) then raise exception 'Unknown test document';end if;
 if p_direction='incoming' and not exists(select 1 from gewerkora_erp.incoming_bills where id=p_document) then raise exception 'Unknown test bill';end if;
 insert into gewerkora_erp.journal_document_links(journal_id,actor_id,document_id,bill_id) values(p_journal,auth.uid(),case when p_direction='outgoing' then p_document end,case when p_direction='incoming' then p_document end);
 return jsonb_build_object('recorded',true,'test_only',true,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.journal_documents_read(),gewerkora_erp.journal_document_link(bigint,text,uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.journal_documents_read(),gewerkora_erp.journal_document_link(bigint,text,uuid,boolean) to authenticated;
create function public.gw_erp_journal_documents_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.journal_documents_read() $gw$;
create function public.gw_erp_journal_document_link(p_journal bigint,p_direction text,p_document uuid,p_test boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.journal_document_link(p_journal,p_direction,p_document,p_test) $gw$;
revoke all on function public.gw_erp_journal_documents_read(),public.gw_erp_journal_document_link(bigint,text,uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_journal_documents_read(),public.gw_erp_journal_document_link(bigint,text,uuid,boolean) to authenticated;
