-- Billing preparation only. No invoice issuance, charging or settlement endpoint.
create schema gewerkora_billing;
revoke all on schema gewerkora_billing from public,anon,authenticated;
grant usage on schema gewerkora_billing to service_role;
create table gewerkora_billing.fee_drafts (
 id uuid primary key default gen_random_uuid(),
 commission_id uuid not null unique references gewerkora_v2.commissions(id),
 job_id uuid not null unique references gewerkora_v2.jobs(id),
 debtor_company_id uuid not null references gewerkora_v2.companies(id),
 fee_amount_cents bigint not null check(fee_amount_cents>=0),
 currency text not null check(currency='EUR'),
 state text not null default 'draft' check(state='draft'),
 created_at timestamptz not null default now()
);
alter table gewerkora_billing.fee_drafts enable row level security;
revoke all on gewerkora_billing.fee_drafts from public,anon,authenticated;
grant select,insert on gewerkora_billing.fee_drafts to service_role;
create function gewerkora_billing.prepare_fee_draft() returns trigger
language plpgsql security invoker set search_path=pg_catalog as $$
begin
 if new.status<>'unpaid' or not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) then return new;end if;
 if not exists(
 select 1 from gewerkora_v2.awards a join gewerkora_v2.offers o on o.job_id=a.job_id and o.id=a.offer_id
 where a.job_id=new.job_id and a.approved_at is not null and a.buyer_confirmed_at is not null and a.supplier_confirmed_at is not null
 and o.company_id=new.debtor_company_id and o.fee_cents=new.amount_cents
 ) then return new;end if;
 insert into gewerkora_billing.fee_drafts(commission_id,job_id,debtor_company_id,fee_amount_cents,currency)
 values(new.id,new.job_id,new.debtor_company_id,new.amount_cents,new.currency)
 on conflict(commission_id) do nothing;
 return new;
end $$;
revoke all on function gewerkora_billing.prepare_fee_draft() from public,anon,authenticated;
grant execute on function gewerkora_billing.prepare_fee_draft() to service_role;
create trigger gw_billing_fee_draft after insert on gewerkora_v2.commissions for each row execute function gewerkora_billing.prepare_fee_draft();
-- Server-only quote lookup. The caller must independently verify the actor's JWT.
-- Never use a client-supplied amount, tax rate, role or debtor id.
create function public.gw_billing_fee_quote(p_actor uuid,p_commission uuid) returns jsonb
language sql stable security invoker set search_path=pg_catalog as $$
 select jsonb_build_object('commission_id',c.id,'job_id',c.job_id,'fee_amount_cents',c.amount_cents,'currency',c.currency,'invoice_state','draft','checkout_enabled',false,'tax_review_required',true)
 from gewerkora_v2.commissions c
 join gewerkora_billing.fee_drafts d on d.commission_id=c.id and d.job_id=c.job_id and d.debtor_company_id=c.debtor_company_id and d.fee_amount_cents=c.amount_cents and d.currency=c.currency
 join gewerkora_v2.jobs j on j.id=c.job_id
 join gewerkora_v2.companies f on f.id=c.debtor_company_id
 join gewerkora_v2.awards a on a.job_id=j.id
 join gewerkora_v2.offers o on o.id=a.offer_id and o.job_id=j.id and o.company_id=f.id and o.fee_cents=c.amount_cents
 where c.id=p_commission and c.status='unpaid' and j.status='contracted' and c.payment_provider_ref is null and c.verified_event_ref is null and c.paid_at is null
 and a.approved_at is not null and a.buyer_confirmed_at is not null and a.supplier_confirmed_at is not null
 and f.user_id=p_actor and f.review_status='approved' and public.gw_v2_cloud_allowed(p_actor);
$$;
revoke all on function public.gw_billing_fee_quote(uuid,uuid) from public,anon,authenticated;
grant execute on function public.gw_billing_fee_quote(uuid,uuid) to service_role;
-- Do not treat a draft ID as an invoice number. No VAT or gross amount is inferred.
-- Production payment provider credentials, signed webhook verification, refunds,
-- tax/accounting approval and finalized invoice generation remain separate gates.
