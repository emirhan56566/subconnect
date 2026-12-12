-- User-selected gross fee model. Domestic standard-rated scenario only.
-- Existing commission amount remains the gross payable fee; no surcharge.
-- Draft tax amounts are provisional until place of supply and tax treatment are reviewed.
alter table gewerkora_billing.fee_drafts
 add column fee_price_basis text not null default 'gross_inclusive' check(fee_price_basis='gross_inclusive'),
 add column vat_rate_bps integer not null default 1900 check(vat_rate_bps=1900),
 add column net_amount_cents bigint generated always as (round(fee_amount_cents::numeric*10000/(10000+vat_rate_bps))::bigint) stored,
 add column vat_amount_cents bigint generated always as (fee_amount_cents-round(fee_amount_cents::numeric*10000/(10000+vat_rate_bps))::bigint) stored,
 add constraint fee_drafts_tax_sum check(net_amount_cents>=0 and vat_amount_cents>=0 and net_amount_cents+vat_amount_cents=fee_amount_cents);
create or replace function public.gw_billing_fee_quote(p_actor uuid,p_commission uuid) returns jsonb
language sql stable security invoker set search_path=pg_catalog as $$
 select jsonb_build_object('commission_id',c.id,'job_id',c.job_id,'fee_amount_cents',c.amount_cents,'gross_amount_cents',d.fee_amount_cents,'currency',c.currency,'invoice_state','draft','checkout_enabled',false,'tax_review_required',true,'price_basis',d.fee_price_basis,'tax_scenario','de_domestic_standard_provisional','vat_rate_bps',d.vat_rate_bps,'net_amount_cents',d.net_amount_cents,'vat_amount_cents',d.vat_amount_cents)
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
-- Do not infer applicable VAT from region labels. Final tax treatment, service date,
-- business identity and billing address must be checked before invoice issuance.
-- Existing checkout and issuance blocks are unchanged.
