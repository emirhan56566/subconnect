# Contract implementation gates — draft 0.1 (2026-12-13)

Status: internal requirements, not approved terms. Do not publish, activate real contracts, or accept real customer data on this basis. A separate editable legal-review document contains proposed common terms, B2C/B2B/supplier addenda, an individual fee agreement, membership terms, SOS and platform rules, and withdrawal materials. No real personal identifiers or reviewed legal texts stored in this file.

## Contract model

- Independent mediation only; not contractor, general contractor, construction manager, employer, personnel supplier, or guarantor. Own legal duties and mandatory liability remain.
- Target groups consumers and businesses in DE/EU; country-specific legal/tax gates. No optional tracking at launch.
- Inquiry remains free and nonbinding. Proposed rule; confirm explicitly before release.
- Separate mediation contract and principal works/services contract. Reveal legally necessary party identities and material terms before binding declarations; do not make legally required disclosures contingent on payment. Existing contract-confirmation/contact-release model needs redesign/review before production.
- Individual gross-inclusive fee per mediation. Exactly one identified debtor (buyer OR supplier). No automatic charge from inquiry, offer selection, owner approval, job status or membership. If success-based commission, require actual valid principal contract and causation under the applicable legal model. Record separate evidence and all agreed conditions.
- Current commission schema has supplier-company debtor only. Implement buyer liability separately; no existing fee amounts or statuses changed. Do not enable a second fee on the same mediation.
- Membership is a separate agreement for actual defined benefits; no guaranteed leads/jobs. Monthly cancelable is a recommendation, not an accepted tariff or term. Both customer and supplier audiences planned; prices, billing interval, rights and renewal are unresolved.
- Owner alone confirms each actual invoice send; no cron, automatic reminders or retries. Mandatory consumer contract/withdrawal/cancellation confirmations are not invoices and must not be delayed for discretionary owner approval.

## Implementation and tests required

1. Approved immutable terms versions by audience, locale and effective date; render full version before consent; hash the exact version and fee offer; durable record with actor, authority, timestamps and acceptance evidence. No preselected acceptance, no retroactive terms changes.
2. Individual mediation proposal and acceptance, exact single debtor identity and amount or unambiguous calculation basis (net/gross principal contract value, tax, cap, rounding), performance scope, success criteria, due date; reject modifications after acceptance; new version requires fresh consent. Unique commission per mediation plus a DB invariant for sole debtor. Free inquiry remains distinct from paid booking.
3. B2C checkout: mandatory precontract details, input correction, total gross price, unambiguous payment-obligation button, durable contract confirmation. Separate express early-performance request and knowledge confirmation, no default selection. Implement statutory electronic withdrawal function and durable receipt with date/time/content; no owner discretion to reject receipt. Implement applicable consumer termination button for memberships.
4. Supplier review: identity and authority, country/sector registration and license, insurance evidence and status; describe actual checks, not guarantees. Document conflicts, ranking/paid placements, moderation, data access, reasons and review channels as applicable under DSA/P2B and market-place consumer rules.
5. No blanket liability exclusion, no automatic contractual penalty, no indefinite follow-up commission. No automatic charge on cancellation or dispute. Keep support and statutory remedies available.
6. Negative tests: wrong debtor, dual payer, fee changed after acceptance, duplicate and concurrent acceptance/charge, unauthorized party, missing identity, unverified contract, withdrawal and cancellation, failure/retry, EU tax not configured. Keep production off.
7. Legal-review gates: exact registered firm/court/number, trade activity, employee count, consumer ADR policy, professional liability insurance, VAT ID once issued, jurisdiction/languages, membership pricing and terms, country-specific consumer law and tax. Obtain counsel and tax adviser approval of actual business flow and documents.

References: https://www.gesetze-im-internet.de/bgb/__652.html ; https://www.gesetze-im-internet.de/bgb/__307.html ; https://www.gesetze-im-internet.de/bgb/__309.html ; https://www.gesetze-im-internet.de/bgb/__312j.html ; https://www.gesetze-im-internet.de/bgb/__312k.html ; https://www.gesetze-im-internet.de/bgb/__356a.html ; https://www.gesetze-im-internet.de/bgbeg/art_246d__1.html .