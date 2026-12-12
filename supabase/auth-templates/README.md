# Gewerkora Auth – staging templates
Confirmation subject: Willkommen bei Gewerkora – E-Mail-Adresse bestätigen
Recovery subject: Gewerkora – Passwort zurücksetzen
Welcome subject: Willkommen bei Gewerkora – E-Mail-Adresse bestätigt

Install confirmation.html and recovery.html via hosted Supabase Authentication > Email Templates. Native Go template ConfirmationURL must remain unchanged; disable external click tracking. Confirm email should be enabled when registration is released. Custom SMTP via existing Resend sender noreply@mail.gewerkora.com must be verified; do not expose credentials or assume Edge Function API secret config equals SMTP config. Set exact approved redirect URL https://gewerkora.com/marketplace-staging.html (and keep current needed approved URLs). Review Site URL before changes.

IMPORTANT: Hosted staging explicitly blocks signup, reset_password and recover_password actions. Installing templates alone does NOT enable these flows. Do not remove hosted staging restrictions without a reviewed gated flow. Keep public signups disabled; test with dedicated approved accounts, not the owner. Never log confirmation links or tokens. Test link expiry, reuse, invalid tokens, password change, non-enumerating reset responses and scanner/prefetch behavior before production. Consider OTP or a deliberate confirmation interstitial before production if scanners consume links.

welcome.html is optional and not a native Supabase Auth email. Integrate with a verified-email event, idempotency, scoped recipient and approval gates before enabling. The confirmation email already combines welcome and address verification. No changes to live Auth config or customer mail delivery are made by this commit.
