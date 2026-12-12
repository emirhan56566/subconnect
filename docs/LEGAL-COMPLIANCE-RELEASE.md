# Gewerkora – Legal & Compliance release gates
Status: WORKING DRAFT. No live release. No final legal approval. No real customer data, payments or contracts in staging. Do not store private issuer details, credentials or customer information in this public repository.

## Business model and non-negotiable safeguards
- Independent intermediary only. No own construction work, general contractor role, site management, acceptance, technical advice or guaranteed success, availability, pricing, timing or workmanship. No unauthorized representation. Own legal duties and mandatory liability remain.
- Direct principal contract between clearly identified customer and independent contractor; no customer project funds. Supplier fee is gross inclusive of VAT. The timing and legal basis of fee, contract formation, identity disclosure and any contact release gate require legal review; do not treat a platform status alone as proof of contract.
- No automatic invoice sending. All invoice types and reminders require separate owner approval bound to exact document, recipient and attachments; no automatic retry.
- Target product scope: B2B and B2C, Germany and selected EU markets, individually agreed gross-inclusive fees for both customer and contractor where applicable, paid memberships. No optional tracking at launch. Separate legal, tax, consumer and country release gates remain closed. A domestic pilot before cross-border rollout is a recommendation, not an owner-approved restriction on the business model.
- Consumer, EU and membership requirements: separate customer/supplier agreements, individualized written quote and express acceptance by the actual debtor, distinguish inquiry from paid contract, no implicit or retroactive fee; review potential dual remuneration and conflicts. Document exact tax treatment per transaction; domestic 19% prototype is not a general EU rule. Before cross-border billing verify VAT IDs, place of supply, possible property-related rules, reverse charge and reporting with tax adviser.
- Obtain and verify registered firm, court, number and trade activity before release. Commercial register declaration is not verified. Do not publish private tax number or personal contact data in source control. Obtain insurance appropriate for actual intermediary activity; review employee count and dispute-resolution policy.
- Define membership audience, entitlements, gross prices, billing interval, term/renewal, termination, refunds and consumer withdrawal. No subscription purchase before review and testing.

## P0 – before accepting real data
- [ ] Owner confirms legal identity, deliverable business address, contact channel, trade registration and any applicable register/authorization, actual service geography, permitted user groups, prices and fee basis.
- [ ] Review applicable DDG, BGB/EGBGB, DSGVO, TDDDG, VSBG, PAngV, UWG, DSA/P2B, BFSG, PStTG/DAC7, tax/GoBD and trade law with adviser. No blanket liability disclaimer; validate insurance and role.
- [ ] Full German provider notice; separate B2B customer and supplier agreements; separate B2C terms and withdrawal materials if applicable. Define fee triggering event, cancellation, refunds, complaint, ranking, suspension, data access, no retroactive terms.
- [ ] Actual data flow inventory (browser storage/network, hosting, DB, logs, mail, payment, search/registry, support). Processor agreements, international transfers, retention schedule, lawful bases, data-subject request handling, breach plan and security controls. Verify controller identity and supervisory authority; publish privacy notice. No optional tracking by default. If introduced, block before consent, granular choices and withdrawal; no fake CMP.
- [ ] Publish immutable reviewed terms versions, exact content hashes, acceptance evidence with actor/action/time, separate privacy notice acknowledgement and optional consent. Server verifies active accepted version; version changes do not silently rewrite old contracts. Test bypass and stale version.
- [ ] Verify contractor identity, business registration, applicable craft register/qualifications, insurance validity and actual check scope; no unsupported certification. For construction, review unauthorized labor supply and sham self-employment risk; no direction of workers.
- [ ] If consumers supported: required precontract information, seller identity, ordering/contract confirmation, withdrawal function and durable medium acknowledgement where applicable, cancellation button for relevant subscriptions, complaint procedure. No old EU ODR link. DSA applicability/exemptions and report mechanism; P2B scope; accessibility review.

## P0 – technical and financial release
- [ ] Separate production infrastructure and secrets; no staging allowlist bypass. Review RLS, JWT, owner MFA, rate limits, session revocation, logging without secrets/PII, backups and restoration; independent penetration test.
- [ ] Auth email templates deferred; registration, verified mail, reset and guest verification tested before launch. No production SMTP/recipient changes until test results.
- [ ] Legal acceptance, verified recipients, message privacy, incident/report moderation, retention/deletion requests, support access controls.
- [ ] Finance cockpit: draft only, review and manual owner-only dispatch, no scheduler. Stripe sandbox with signed webhook, amount/currency/account/ownership checks and idempotency; reversals/disputes, reconciliation. No real charge before approval.
- [ ] Legal invoice issuance and archiving, recipient data, service date, correct tax treatment, gross-inclusive fee, numbering, correction, export, backup. Validate XRechnung and ZUGFeRD/PDF-A-3 using current validators; E-invoice receipt.
- [ ] Test end-to-end on mobile and desktop, both sides, invalid input, unauthorized access, duplicate sends/charges, guest opt-out and outage recovery. Never simulate paid status in actual customer records.
- [ ] Confirm legal and tax professional review, insurance and explicit owner release decision. Production remains closed until gates passed.

## P1 – after P0
- [ ] Closed pilot with reviewed partner network; limited service scope, human handling, escalation contacts, no promised turnaround.
- [ ] Capacity, costs, support/complaint workflows, recruitment, sourcing rights, trademark research and marketing compliance; analytics only after separate lawful configuration.
- [ ] Monitor release and review regularly; no invented completion percentages.

## Primary legal sources
https://www.gesetze-im-internet.de/ddg/__5.html
https://www.gesetze-im-internet.de/bgb/__276.html
https://www.gesetze-im-internet.de/bgb/__307.html
https://www.gesetze-im-internet.de/bgb/__309.html
https://www.gesetze-im-internet.de/bgb/__652.html
https://www.gesetze-im-internet.de/bgb/__312l.html
https://www.gesetze-im-internet.de/bgb/__312j.html
https://www.gesetze-im-internet.de/bgb/__356a.html
https://www.gesetze-im-internet.de/bgb/__312k.html
https://www.gesetze-im-internet.de/vsbg/__36.html
https://eur-lex.europa.eu/eli/reg/2022/2065
https://eur-lex.europa.eu/eli/reg/2016/679
https://eur-lex.europa.eu/eli/reg/2019/1150
