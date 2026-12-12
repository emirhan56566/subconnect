# Gewerkora billing staging

Status: draft creation and scoped fee lookup deployed; rollback-only full lifecycle test passed. No provider connected, no actual checkout, no webhook settlement, no issued invoice, no payment or invoice email enabled.

Current rule: the selected supplier owes the existing server-calculated fee when both parties have confirmed the contract. Do not change the fee rate, tax treatment, price inclusivity, or contract model without approval. The draft ID is not a legal invoice number. No VAT amount is inferred.

Files:
- fee-drafts.sql — private RLS-protected fee drafts, server-only quote lookup, checkout hard-disabled
- rollback-flow-test.sql — synthetic data only; nested subtransaction rolls back even on success. Never copy synthetic payment references into actual commission records.

Next:
1. Connect the owner's Stripe account; use only a separate sandbox, no real card or funds. Confirm payment method and debtor model. Do not collect customer project funds.
2. Before external settlement, design immutable payment attempt mapping from commission to Stripe session/payment intent; restrict sandbox integration to dedicated synthetic cases, never accept client-supplied amount or payment status.
3. Checkout endpoint verifies actor JWT, current approved supplier and ownership, amount/currency from database, positive payable amount and approved tax configuration, idempotency, exact redirect allowlist. No card data in Gewerkora.
4. Webhook verifies raw-body signature, sandbox/account, event type and payment status; independently retrieve provider object and verify stored references and amount/currency. Atomic settlement and unique provider/event refs; retries and duplicate events harmless. Handle failed/expired payment, refunds and disputes; keep contact release owner-controlled. Never trust success redirect.
5. Test successful/failed payment, tampered amount, invalid signature, duplicate/replayed event, wrong account, cross-tenant access, refund/dispute and contact release. Test using provider sandbox and UI, not just SQL. Do not use test payment to unlock production contact data.
6. Confirm legal company details, billing addresses, tax regime, gross/net terms, numbering, retention and B2B e-invoice requirements. Issue no legal invoice until configured and reviewed. Build finalized invoice and verified payment notifications separately, scoped to debtor. Check actual invoice generation and delivery.
7. Only then enable production after explicit approval and security review. Keep existing mail simulator and auth restrictions in place.

References: https://docs.stripe.com/testing ; https://docs.stripe.com/webhooks ; https://docs.stripe.com/checkout/fulfillment
