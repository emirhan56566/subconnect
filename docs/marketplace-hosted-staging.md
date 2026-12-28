# Gewerkora – public HTTPS staging deployment
Prepared 12.12.2026. No hosting deployment yet; Render account connection required. Only for approved testers, no production launch, no Stripe, no real customer data.

- Hosting: separate Render Static Site on branch gewerkora-marketplace-v2, not main.
- Build command: node scripts/build-hosted-staging.mjs
- Publish directory: staging-public
- Environment variable GW_PUBLIC_SUPABASE_KEY: publishable key of project oyyvkppkqtermfzqbbeb, never secret or service role. No keys committed. Build only outputs the two HTML entry points, frontend JS, public config JS and robots.txt.
- Hosted UI hides public signup and password recovery until Auth redirect/SMTP settings are configured. Existing confirmed approved accounts can use password login. API still verifies users and private allowlist/owner identity; no automatic owner binding. In-memory session. No real payments.
- After actual hosting URL is issued, allow that exact HTTPS origin in cloud-index.ts (retain localhost for existing tests), redeploy gw-v2 with its pinned adapters and verify correct preflight and catalog HTTP 200, wrong origin rejected, protected endpoints unauthenticated 401; then verify actual browser rendering. No wildcard CORS and no widening before hostname ownership is established. Consider HTTP security headers including frame-ancestors 'none' at host, noindex, no-store for config.
- Verify free static site usage limits and no paid resources before deployment. Keep original GitHub Pages settings and main branch unchanged.
- User tests sign-in using own password, which must never be shared with assistant. Browser authentication and full acceptance still open.
