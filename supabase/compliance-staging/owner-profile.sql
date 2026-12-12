-- Owner-declared planning data only; never authorizes production.
create table gewerkora_billing.compliance_profile (
 singleton boolean primary key default true check(singleton),
 trade_registered boolean not null,
 commercial_register_declared boolean not null,
 registered_firm text,
 register_court text,
 register_number text,
 declared_activity text,
 business_phone text not null check(length(business_phone) between 5 and 40),
 customer_scope text not null check(customer_scope in ('b2b','b2c_and_b2b')),
 geography text not null check(geography in ('DE','DE_EU')),
 customer_fee_model text not null check(customer_fee_model in ('case_specific')),
 supplier_fee_model text not null check(supplier_fee_model in ('case_specific')),
 paid_memberships_planned boolean not null,
 liability_insurance_status text not null check(liability_insurance_status in ('not_yet','review_pending','verified')),
 consumer_mediation_status text not null check(consumer_mediation_status in ('review_pending','declined','participating')),
 optional_tracking_enabled boolean not null default false check(not optional_tracking_enabled),
 legal_release_enabled boolean not null default false check(not legal_release_enabled),
 cross_border_release_enabled boolean not null default false check(not cross_border_release_enabled),
 consumer_release_enabled boolean not null default false check(not consumer_release_enabled),
 subscription_release_enabled boolean not null default false check(not subscription_release_enabled),
 updated_at timestamptz not null default now()
);
alter table gewerkora_billing.compliance_profile enable row level security;
revoke all on gewerkora_billing.compliance_profile from public,anon,authenticated,service_role;
-- No personal data in migration; no exposure, API or release mechanism.
-- These flags document non-release; existing staging controls must stay in force.
