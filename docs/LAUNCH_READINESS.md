# Launch Readiness & Release Gate

**Current disposition: NOT APPROVED FOR PRODUCTION.** This document separates implemented staging workflows from release gates that still require evidence. A polished dashboard or passing CI run alone is not launch approval.

## Environment and release boundary

- Active integration branch: `staging/client-demo`.
- Supabase staging project: `nqautevgnztparltgcup`.
- Production branch: `main` — no changes authorized.
- Production Supabase — no staging-only migrations, Edge Functions, credentials or test data may be applied.
- Vercel preview must be tied to the exact accepted staging commit. A stale preview alias is not evidence of a current release.
- Staging direct temporary-password onboarding is deliberately not the production Institution Admin onboarding flow.

## Implemented staging product areas

These areas exist in the current branch and must still pass live role-by-role acceptance tests:
- Super Admin: institution and branch lifecycle, initial Institution Admin activation-code workflow, platform governance.
- Institution Admin: operational overview, access management, user management and institution-scoped navigation.
- Student: learner overview, enrolments, attendance, assessments/submissions, invoices/installments, certificates and notifications.
- Mentor/Teacher: assigned batches, attendance, live classes, assessments and grading queue.
- Admissions: enquiry pipeline, secure enquiry-to-submitted-application creation, independent application review, and branch-scoped direct learner enrollment.
- Finance: fee and finance operations and reports.
- Shared: role-specific login selection, Login ID sign-in, mandatory first-login password change for staging-created accounts, sign-out and tenant-scoped data access.

## Known product limitations — do not sell as enabled

- External payment collection and card storage are not enabled; invoice/receipt records are not proof of payment-provider settlement.
- Email, SMS and push delivery providers are not end-to-end configured/verified.
- Video-provider provisioning and secure external meeting integrations are not enabled; live-class scheduling metadata is not a video service.
- File attachment uploads and a production-grade private document lifecycle are not enabled.
- Certificate signing and public verification are not enabled.
- Guardian self-service and external identity/consent integrations are not enabled.
- Global audit event explorer, platform configuration and delegated platform-role management are not exposed in the current Super Admin UI.
- Some workspace navigation entries may be operational module placeholders or preview surfaces; each must be tested for real read/write behavior before it is represented as complete.

## Live staging security observations (2026-12-14)

Read-only inspection of the connected staging project found:

- No critical Supabase security advisor findings at inspection time.
- All 37 public tables had RLS enabled.
- Five `app_private` tables had RLS enabled with no policies; this is intentional only while browser grants remain revoked and must be rechecked if the schema exposure model changes.
- 52 public SECURITY DEFINER functions were owned by `postgres` and had fixed `search_path` settings; none were executable by `anon` at the prior catalog inspection. After disabling legacy invitation endpoints, 38 were executable by `authenticated`. A follow-up catalog review found all 38 read authenticated identity context, 35 use the application role/scope helpers, and the remaining three are identity-bound activation/login-ID functions. All 38 were non-executable by `anon`, `PUBLIC`, and `service_role`, and each had a `pg_catalog`-first fixed search path. The Supabase advisor warning is therefore an exposure inventory, not proof of a vulnerability; the functions remain callable by signed-in users because they are guarded workflows. The new direct-onboarding admission migration retires the old two-argument invitation-dependent conversion RPC and replaces it with a guarded three-argument RPC that links an activated learner; the total authenticated-executable count remains 38 because this is a safe replacement, not a blanket removal.
- Supabase Auth leaked-password protection is disabled by explicit owner decision and is to remain disabled for this staging/demo scope. This is a known accepted security warning, not a passing control; production release approval remains blocked unless this risk is reconsidered.
- **Legacy invitation onboarding RPCs are now disabled at the database boundary:** `request_invitation`, `record_invitation_delivery`, `accept_invitation`, `accept_invitation_by_identity` and `get_invitation_context` are not executable by anon, authenticated or service_role. Their Edge Function handlers also return HTTP 410. The authorized `revoke_invitation` cleanup operation remains available to authenticated admins for historical records. A local SQL assertion and a separate local RPC-grant check now guard this policy; both still require execution on a clean local Supabase stack.
- Do not blanket-revoke all SECURITY DEFINER functions; many are intentionally used as guarded, authenticated workflows.
- Supabase performance lint reports five multiple-permissive-policy notices on `branches`, `courses`, `institutions`, `learner_contacts` and `mentor_profiles`. These are overlapping read/write policy shapes, not reported cross-tenant vulnerabilities. Do not merge or broaden them blindly; consolidate only with equivalent `USING`/`WITH CHECK` behavior and regression evidence.
- The local validation run reported on 2026-12-14 passed: 394 database security assertions across six pgTAP files, 8/8 frontend tests, Edge security checks, TypeScript checks, Vite production build, local migration reset and Supabase DB lint with no schema errors. This evidence predates the enquiry-to-application change; rerun the suite on the current staging head before acceptance.
- Hosted staging migration `direct_student_admission_enrollment` is applied and recorded as version `20261213192302`. The repository keeps a DDL-free compatibility marker at that version and the canonical replay-safe migration after the academic schema, so clean local resets preserve dependency order.
- Current staging has one active `super_admin`, one `admin`, one `mentor` and one `student` assignment; no active `admissions` or `finance` assignment was present in the aggregate role inventory. Six-role browser acceptance is therefore still pending those two test accounts.
- The enquiry-to-application gap is now addressed on staging: `create_admission_application_from_enquiry(uuid)` checks the signed-in actor's institution/branch role, rejects closed enquiries, creates a submitted application with a server timestamp, updates the enquiry to `converted`, and returns an existing application on repeat calls. A partial unique index enforces one application per enquiry. The Admissions table now exposes `Create application` and shows when an application already exists. Hosted staging migration `admission_enquiry_application_submission` is applied (recorded as `20261213200419`); the repository includes a no-op history marker at that version and canonical replay-safe DDL after the academic schema. A dedicated pgTAP file is included in `npm run test:security`. Local clean-reset/test and browser verification are still required.
- Admissions conversion was found to still require an accepted student invitation, which conflicts with direct Login ID + temporary-password onboarding. The staging branch now changes this workflow to select an already activated learner in the same institution/branch, validates the active student membership/role in the RPC, and records enrollment/application audit events. The legacy two-argument invitation-dependent RPC is revoked. The hosted staging migration is applied; SQL verification confirms the invitation dependency is absent, the legacy RPC is revoked, authenticated access is retained for the guarded replacement, anon access is denied, branch membership is checked and audit events are written. Clean local regression and browser workflow verification remain.
- Vercel preview `https://ethical-learner-management-preview-gt6xryi4e-maveriqode.vercel.app` is READY on commit `a734266` (`Add enquiry to submitted application workflow`) and contains the Admissions UI change. Later staging commits add the replay migration marker, security-test registration and release documentation; a fresh preview for the later docs/test-only head was attempted but Vercel returned `402 payment_required` for the free daily deployment quota (`api-deployments-free-per-day`, retry after 24 hours). Treat the READY preview as the latest verified application UI build, but re-deploy after quota reset to align it to the exact accepted branch head. No production deployment was attempted.

## Mandatory acceptance matrix

Record tester, date, account/role, institution, branch, expected result, actual result and evidence for every case.

### Authentication and account lifecycle
- [ ] All six role portals reject credentials belonging only to a different role.
- [ ] Valid user can sign in, refresh, navigate and sign out without losing tenant/role correctness.
- [ ] Unknown Login ID, wrong password, disabled account and revoked membership fail safely with non-enumerating messages.
- [ ] Temporary password forces password replacement before any tenant data is accessible.
- [ ] Expired pending account and password reset/re-onboarding paths behave safely.
- [ ] Existing verified Institution Admin activation code + OTP + password setup completes and is single-use.
- [ ] Recovery and lockout/rate-limit behavior is tested; no recovery flow exposes account existence.

### Tenant and authorization isolation
- [ ] Institution A users cannot read, mutate, export or infer Institution B records by changing IDs, query filters, URLs or request payloads.
- [ ] Branch-scoped staff cannot access another branch in the same institution unless explicitly assigned.
- [ ] Student can access only own profile, enrolments, attendance, submissions, invoices, certificates and notifications.
- [ ] Mentor can access only assigned batches/learners and permitted grading/attendance actions.
- [ ] Admissions and Finance permissions are independently verified, including combined assignments.
- [ ] Institution Admin cannot provision another Institution Admin or act outside its own tenant.
- [ ] Super Admin platform controls do not silently grant broad learner/finance access.
- [ ] Revoked/suspended role and membership changes take effect without trusting stale client state.
- [ ] Direct REST/RPC/Edge Function calls are tested, not only hidden UI controls.

### Operational and financial integrity
- [ ] Admissions create/review/decision workflow is tested with valid and invalid state transitions.
- [ ] Course, batch, mentor assignment and learner enrolment relationships reject cross-tenant references.
- [ ] Attendance create/edit/close and duplicate handling are verified.
- [ ] Assessment publish, submission, grading and result visibility are verified.
- [ ] Invoice, installment, receipt, refund and reconciliation state transitions are verified; money uses integer minor units and no fabricated payment success.
- [ ] Certificate eligibility, issue/revoke and student visibility are verified; no public verification claim until signing exists.
- [ ] Reports reconcile to source records and enforce identical tenant/branch scope.
- [ ] Audit records are written for privileged operations and cannot be modified by browser clients.

### UX, accessibility and reliability
- [ ] Every visible navigation item opens a working screen or is clearly marked unavailable; no dead buttons or misleading status badges.
- [ ] Loading, empty, permission-denied, validation, network failure and retry states are present.
- [ ] Forms validate required fields, lengths, formats and duplicate submissions; destructive actions require confirmation.
- [ ] Keyboard-only navigation, focus visibility, labels, contrast, zoom and screen-reader semantics are checked.
- [ ] Desktop, tablet and mobile layouts are tested.
- [ ] Refresh/deep-link/back navigation does not expose another role's page or break state.
- [ ] No secrets, temporary passwords, personal learner data or sensitive tokens appear in logs, URLs or analytics.

## Technical and operational release gates

- [ ] Latest `staging/client-demo` commit passes typecheck, unit tests, Edge security tests and production build.
- [ ] Disposable local Supabase migrations, DB lint, pgTAP and concurrency tests pass from a clean database.
- [ ] Hosted staging migration history and deployed Edge Function versions match the accepted commit.
- [ ] Staging schema catalog audit confirms RLS, grants, policies, SECURITY DEFINER ownership/search_path/EXECUTE grants and storage policies.
- [ ] Dependency and secret scans pass; no privileged key is bundled in frontend assets.
- [ ] Backup/restore is rehearsed; retention, deletion, incident response and access review are documented.
- [ ] Load/soak and abuse/rate-limit tests pass for authentication, provisioning, reports and high-volume list views.
- [ ] Independent security review / penetration test completed and findings resolved.
- [ ] India privacy/legal review completed for applicable DPDP obligations, minors/guardian consent, retention, processor contracts and cross-border data handling.
- [ ] Monitoring, alert ownership, support escalation, incident contacts and rollback procedure are in place.
- [ ] External providers are either configured and end-to-end tested or explicitly excluded from the signed customer scope.

## Release decision

Production promotion requires all applicable gates above to be evidenced, customer scope and exclusions to be accepted in writing, and explicit owner approval. Until then, keep work on `staging/client-demo` and use synthetic/test data only.
