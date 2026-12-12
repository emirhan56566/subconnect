# Mandatory owner-controlled invoice dispatch

Owner decision: never send invoices automatically. Applies to original invoices, cancellations, corrections, replacement invoices, invoice-availability notices and invoice reminders. This overrides earlier automated-invoice-delivery plans.

Implemented: existing automatic outbox rejects invoice_issued inserts and changes; mail worker v7 independently blocks this event before provider calls. Issuance remains disabled; no manual sender exists yet.

Future finance cockpit:
- Prepare private drafts only. Never dispatch or expose a draft to the customer through an automatic trigger, payment callback, cron, mail queue, or public link.
- Show full document preview, exact recipient, amount, document type, and all attachments. Only the authenticated owner, with current session and reauthentication, may approve this single concrete dispatch.
- Bind explicit one-time approval to exact immutable document version/hash, recipient and attachments. Changed data invalidates approval. No bulk approval, staff approval, implicit approval from another action, or scheduled sending.
- Separate privileged manual endpoint; recheck authorization and invoice validity. Atomic one-time consumption, idempotency, audit of owner/time/document/recipient/outcome. No automatic retries after failures or ambiguous outcome; reconcile before a new owner-authorized send.
- Keep payment confirmation separate; do not attach or link invoices automatically. Test wrong recipient, changed amount/document, replay, unauthorized caller, failed provider, and concurrent clicks in isolated staging before release.
- Production invoice issuance and delivery must remain blocked until reviewed and explicitly enabled. No real invoice sent by this change.
