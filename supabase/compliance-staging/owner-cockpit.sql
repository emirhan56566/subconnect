-- Read-only owner cockpit for the staging project. No write/send/charge endpoints.
-- Private SECURITY DEFINER is necessary to project narrowly selected aggregate
-- values from the otherwise admin-only schemas, without granting table access.
create schema gewerkora_cockpit;
revoke all on schema gewerkora_cockpit from public,anon,authenticated,service_role;
create function gewerkora_cockpit.owner_overview() returns jsonb
language plpgsql stable security definer set search_path=pg_catalog as $gw$
declare actor uuid:=auth.uid(); sid_text text:=auth.jwt()->>'session_id'; sid uuid; result jsonb;
begin
 if actor is null or sid_text is null or sid_text !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' or auth.jwt()->>'role' is distinct from 'authenticated' then raise exception 'Owner session required' using errcode='42501';end if;
 sid:=sid_text::uuid;
 if not exists(select 1 from gewerkora_v2.owner_identity o join auth.users u on u.id=o.user_id join auth.sessions s on s.user_id=u.id and s.id=sid where o.singleton and o.user_id=actor and u.email_confirmed_at is not null and not coalesce(u.is_anonymous,false) and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now()) and (s.not_after is null or s.not_after>now()) and s.oauth_client_id is null) then raise exception 'Owner session required' using errcode='42501';end if;
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled) then raise exception 'Cockpit staging gate closed' using errcode='42501';end if;
 select jsonb_build_object(
 'mode','staging_read_only','as_of',now(),
 'people',jsonb_build_object(
 'customer_profiles',(select count(*) from gewerkora_v2.customer_profiles),
 'company_accounts',(select count(*) from gewerkora_v2.companies),
 'pending_companies',(select count(*) from gewerkora_v2.companies where review_status='pending'),
 'approved_companies',(select count(*) from gewerkora_v2.companies where review_status='approved'),
 'suspended_companies',(select count(*) from gewerkora_v2.companies where review_status in ('suspended','rejected')),
 'mediation_cases',(select count(*) from gewerkora_v2.jobs where kind in ('request','sos','direct')),
 'due_tasks',(select count(*) from gewerkora_v2.case_tasks where done_at is null and due_on<=(now() at time zone 'Europe/Berlin')::date)),
 'quality',jsonb_build_object(
 'scopes',(select count(*) from gewerkora_quality.scopes),
 'evidence_records',(select count(*) from gewerkora_quality.evidence),
 'decisions',(select count(*) from gewerkora_quality.decisions),
 'due_reviews',(select count(*) from (select distinct on(scope_id,category) result,review_by,valid_until from gewerkora_quality.evidence order by scope_id,category,id desc) e where e.result in ('verified','not_applicable') and (e.review_by<=(now() at time zone 'Europe/Berlin')::date or e.valid_until<=(now() at time zone 'Europe/Berlin')::date))),
 'contracts',jsonb_build_object(
 'test_terms',(select count(*) from gewerkora_contract_test.terms),
 'test_proposals',(select count(*) from gewerkora_contract_test.proposals),
 'test_acceptances',(select count(*) from gewerkora_contract_test.acceptances),
 'test_memberships',(select count(*) from gewerkora_contract_test.memberships),
 'test_rights_receipts',(select count(*) from gewerkora_contract_test.rights_receipts)),
 'privacy',jsonb_build_object(
 'test_open',(select count(*) from gewerkora_privacy.test_requests where status<>'resolved'),
 'test_due',(select count(*) from gewerkora_privacy.test_requests where status<>'resolved' and internal_target_date<=(now() at time zone 'Europe/Berlin')::date)),
 'finance',jsonb_build_object(
 'fee_drafts',(select count(*) from gewerkora_billing.fee_drafts),
 'test_commission_unpaid_cents',(select coalesce(sum(amount_cents),0)::text from gewerkora_v2.commissions where status='unpaid' and currency='EUR'),
 'test_commission_marked_paid_cents',(select coalesce(sum(amount_cents),0)::text from gewerkora_v2.commissions where status='paid' and currency='EUR'),
 'provider_verified_billing',false,'manual_send_enabled',false,
 'test_document_count',(select count(*) from gewerkora_billing.test_documents),
 'test_artifact_count',(select count(*) from gewerkora_billing.test_artifacts),
 'test_documents',(select coalesce(jsonb_agg(to_jsonb(d) order by d.document_number desc),'[]'::jsonb) from (select document_number,kind,issue_date,net_cents::text,vat_cents::text,gross_cents::text from gewerkora_billing.test_documents order by document_number desc limit 20) d)),
 'mail',jsonb_build_object(
 'accepted_simulator',(select count(*) from gewerkora_mail.outbox where state='accepted'),
 'failed',(select count(*) from gewerkora_mail.outbox where state='failed'),
 'blocked',(select count(*) from gewerkora_mail.outbox where state='blocked'),
 'stale_processing',(select count(*) from gewerkora_mail.outbox where state='processing' and (claimed_at is null or claimed_at<now()-interval '15 minutes')),
 'active_invoice_mail',(select count(*) from gewerkora_mail.outbox where event_kind='invoice_issued' and state in ('pending','processing'))),
 'gates',jsonb_build_object(
 'issuer_profile_present',exists(select 1 from gewerkora_billing.issuer_profile where singleton),
 'register_fields_present',coalesce(nullif(btrim(c.registered_firm),'') is not null and nullif(btrim(c.register_court),'') is not null and nullif(btrim(c.register_number),'') is not null,false),
 'trade_activity_present',nullif(btrim(c.declared_activity),'') is not null,
 'insurance_status',c.liability_insurance_status,
 'vat_id_application_status',c.vat_id_application_status,
 'fee_policy',c.mediation_fee_policy,'membership_audience',c.membership_audience,
 'legal_release_enabled',c.legal_release_enabled,'consumer_release_enabled',c.consumer_release_enabled,'cross_border_release_enabled',c.cross_border_release_enabled,'subscription_release_enabled',c.subscription_release_enabled,'optional_tracking_enabled',c.optional_tracking_enabled,
 'invoice_issuance_enabled',coalesce((select issuance_enabled from gewerkora_billing.issuer_profile where singleton),false),
 'production_release',false))
 into result from gewerkora_billing.compliance_profile c where c.singleton;
 if result is null then raise exception 'Cockpit unavailable' using errcode='42501';end if;
 return result;
end $gw$;
revoke all on function gewerkora_cockpit.owner_overview() from public,anon,authenticated,service_role;
grant usage on schema gewerkora_cockpit to authenticated;
grant execute on function gewerkora_cockpit.owner_overview() to authenticated;
-- Public API entry is an invoker wrapper, not a definer function. No actor parameter.
create function public.gw_owner_cockpit_overview() returns jsonb
language sql stable security invoker set search_path=pg_catalog as $gw$
 select gewerkora_cockpit.owner_overview()
$gw$;
revoke all on function public.gw_owner_cockpit_overview() from public,anon,authenticated,service_role;
grant execute on function public.gw_owner_cockpit_overview() to authenticated;
-- No underlying customer/contact/tax/document bytes, session IDs, secrets, or
-- provider references in the result. Test figures are not real financial balances.
