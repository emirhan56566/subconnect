-- Private issuer configuration; populate only through an authorized administrative session.
-- No actual issuer personal data belongs in migrations or public source control.
create table gewerkora_billing.issuer_profile (
 singleton boolean primary key default true check(singleton),
 legal_name text not null check(length(btrim(legal_name)) between 1 and 200),
 trade_name text not null check(length(btrim(trade_name)) between 1 and 200),
 legal_form text not null check(legal_form in ('sole_proprietor')),
 street_address text not null check(length(btrim(street_address)) between 1 and 200),
 postal_code text not null check(postal_code ~ '^[0-9]{5}$'),
 city text not null check(length(btrim(city)) between 1 and 120),
 country_code text not null check(country_code='DE'),
 tax_number text not null check(length(btrim(tax_number)) between 1 and 40),
 vat_id text check(vat_id is null or vat_id ~ '^DE[0-9]{9}$'),
 tax_regime text not null check(tax_regime='de_small_business_19'),
 billing_email text not null,
 website text not null,
 tax_notice text not null default 'Für diese Leistung gilt die Steuerbefreiung für Kleinunternehmer gemäß § 19 UStG.',
 tax_basis text not null default 'owner_declared' check(tax_basis='owner_declared'),
 issuance_enabled boolean not null default false check(not issuance_enabled),
 updated_at timestamptz not null default now()
);
alter table gewerkora_billing.issuer_profile enable row level security;
revoke all on gewerkora_billing.issuer_profile from public,anon,authenticated,service_role;
-- No API functions, no grants to client or service roles. Access only by database administrator.
-- Tax regime is owner-declared, not independently validated. No tax calculation,
-- finalized invoice, production checkout or new authorization is enabled here.
