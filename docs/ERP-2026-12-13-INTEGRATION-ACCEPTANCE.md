# Gewerkora – Abnahme und Integration bestehender Module (13.12.2026)
Scope: staging only; no new module, production release, real emails or billing.
## Corrected
- Task completion now respects staff review. Assigned work cannot be marked done by the generic task action or reopened after acceptance. A predecessor cannot be reopened when a successor is assigned/completed.
- Both manual and automatic staff assignment enforce sequential workflow readiness in the database; auto routing includes the actual internal task instruction.
- Task list and case read return assignment_state. UI links assigned tasks to staff review rather than displaying conflicting completion/reopen controls.
## Acceptance evidence
- Transactional rollback fixture 1: a new request triggers an opted-in three-step workflow, automatic coordinator routing, blocked early assignment and generic completion bypass, denied cross-staff start, start/submit/return/resubmit/accept, subsequent step routing, all three steps completed, no duplicate automatic start. Passed.
- Transactional rollback fixture 2: research rule produces task, automatic researcher routing, submission, no candidate before owner review, approved candidate becomes visible in the existing case read with accepted assignment state, duplicate research action prevented. Passed.
- UI mock for unassigned, submitted, accepted task states passed. Full JS syntax parsed.
- Both fixtures rolled back, no test accounts or cases retained. No actual enabled rules or active staff before/after. No direct anonymous/authenticated SELECT on 128 private tables. All three archived test documents have PDF artifacts. Security advisor warnings unchanged: extension_in_public and auth_leaked_password_protection.
- Protected finance integration test was blocked by the tool security check; no authentication bypass attempted. No logged-in browser acceptance, provider end-to-end acceptance, backup restoration, global role/tenant authorization or production release.
- Prior tests documented in ERP-2026-12-13-CROSS-MODULE-INCREMENT.md and ERP-2026-12-13-COMPLETION-INCREMENT.md remain scoped to their respective test functions; not a new end-to-end pass for other modules.
- Changelog retrieval failed; consulted Supabase MCP security documentation.
## Individual status
Automation and mediation research: two internal chains tested. AI central assistant: existing rule logic tested via research; language model/real autonomous external process not accepted. Company controlling/accounting: data integrity checked only; protected finance sequence and statutory integrations not accepted. Studio, communication, marketing, memberships, tenants: prior individual component tests; no current signed-in full end-to-end acceptance. Security: workflow guard and permission surface checked; real owner MFA session and cross-tenant full matrix, restore and production acceptance pending.
