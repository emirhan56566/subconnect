-- Planning only; no new charges, subscriptions or production permissions.
alter table gewerkora_billing.compliance_profile
 add column membership_audience text check(membership_audience in ('buyer','supplier','both')),
 add column vat_id_application_status text check(vat_id_application_status in ('not_applied','applied','issued','unknown')),
 add column mediation_fee_policy text check(mediation_fee_policy in ('one_party_only','review_pending'));
-- Actual payer selection, immutable consent and a single charge per mediation
-- must be enforced by the future contract and billing workflow.
-- Do not infer the VAT ID or release EU billing from an application status.
