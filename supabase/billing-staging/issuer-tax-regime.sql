-- Allow owner-declared standard taxation without enabling invoice issuance.
alter table gewerkora_billing.issuer_profile drop constraint issuer_profile_tax_regime_check;
alter table gewerkora_billing.issuer_profile add constraint issuer_profile_tax_regime_check check(tax_regime in ('de_small_business_19','de_standard'));
alter table gewerkora_billing.issuer_profile alter column tax_notice drop default;
-- Prevent accidental use of the small-business notice for standard taxation.
alter table gewerkora_billing.issuer_profile add constraint issuer_profile_tax_notice_consistency check((tax_regime='de_small_business_19' and length(btrim(tax_notice))>0) or (tax_regime='de_standard' and tax_notice=''));
-- No issuer-specific data, tax rate, effective date, or gross/net interpretation is set by this migration.
-- Invoice issuance remains disabled.
