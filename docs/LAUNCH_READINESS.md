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
- Super Admin: institution and branch lifecycle, initial Institution Admin activation-code workflow, platform governance and a read-only platform audit event explorer that exposes event metadata without learner or finance payloads.
- Institution Admin: operational overview, access management, direct user management, institution settings (display name and validated timezone) and institution-scoped navigation.
- Student: learner overview, enrolments, attendance, assessments/submissions, upcoming live classes with profile-scoped HTTPS join links, invoices/installments, certificates and notifications.
- Mentor/Teacher: assigned batches, open-session attendance marking, live classes, assessments and grading queue.
- Admissions: enquiry pipeline, secure enquiry-to-submitted-application creation, independent application review, and branch-scoped direct learner enrollment.
- Finance: branch-scoped learner selection, rupee-denominated invoice/receipt/refund workflows, installment schedules and role-filtered reports.
- Shared: role-specific login selection, Login ID sign-in, mandatory first-login password change for staging-created accounts, sign-out and tenant-scoped data access.

## Known product limitations — do not sell as enabled

- External payment collection and card storage are not enabled; invoice/receipt records are not proof of payment-provider settlement.
- Email, SMS and push delivery providers are not end-to-end configured/verified.
- Video-provider provisioning and secure external meeting integrations are not enabled; live-class scheduling metadata is not a video service.
- File attachment uploads and a production-grade private document lifecycle are not enabled.
- Certificate signing and public verification are not enabled.
- Guardian self-service and external identity/consent integrations are not enabled.
- Platform-wide configuration and delegated platform-role management are not exposed in the current Super Admin UI; these require an explicit configuration model and dual-control authorization workflow.
- All current workspace navigation entries route to a working screen. Some surfaces are intentionally read-only or use manual provider workflows; verify each role's real read/write permissions during browser acceptance rather than assuming every screen supports editing.

## Live staging security observations (2026-12-14)

Read-only inspection of the connected staging project found:

- No critical-level Supabase security advisor finding was observed in the latest read-only inspection. The advisor still reports 44 authenticated-callable SECURITY DEFINER functions as WARN and five private-schema RLS-without-policy notices as INFO; these require the documented grant/search-path/identity/scope review, not blanket revocation.
- All 37 public tables had RLS enabled. A fresh catalog count still reports 37 public tables and zero with RLS disabled.
- Five `app_private` tables had RLS enabled with no policies; this is intentional only while browser grants remain revoked and must be rechecked if the schema exposure model changes. The latest read-only inspection also found zero Storage buckets: `private_document_metadata` is metadata only and must not be presented as a working upload/document service.
- 59 public SECURITY DEFINER functions are currently owned by `postgres`; 44 are executable by `authenticated`, none by `anon`, and all 44 have `pg_catalog`-first fixed search paths, no `PUBLIC` or `service_role` EXECUTE grant, and visible authenticated identity/scope checks in the catalog audit. The 44 authenticated-executable functions comprise 41 guarded role/scope workflows and three identity-bound activation/login-ID functions. Six other SECURITY DEFINER functions have a service-role-only grant and are not in the authenticated-executable set. The Supabase advisor warning is therefore an exposure inventory, not proof of a vulnerability; the functions remain callable by signed-in users because they are guarded workflows. The direct-onboarding admission migration retires the old two-argument invitation-dependent conversion RPC and replaces it with a guarded three-argument RPC that links an activated learner.
- Supabase Auth leaked-password protection is disabled by explicit owner decision and is to remain disabled for this staging/demo scope. This is a known accepted security warning, not a passing control; production release approval remains blocked unless this risk is reconsidered.
- **Legacy invitation onboarding RPCs are now disabled at the database boundary:** `request_invitation`, `record_invitation_delivery`, `accept_invitation`, `accept_invitation_by_identity` and `get_invitation_context` are not executable by anon, authenticated or service_role. Their Edge Function handlers also return HTTP 410. The authorized `revoke_invitation` cleanup operation remains available to authenticated admins for historical records. A local SQL assertion and a separate local RPC-grant check now guard this policy; both still require execution on a clean local Supabase stack.
- Do not blanket-revoke all SECURITY DEFINER functions; many are intentionally used as guarded, authenticated workflows.
- The latest Supabase performance advisor reports no WARN-level findings. Six overlapping permissive policy shapes were consolidated without broadening access: platform and tenant read predicates now share one policy on audit events, branches and institutions; write-only policies were split from SELECT policies on courses, learner contacts and mentor profiles. Two RLS initplan warnings were also fixed by caching `auth.uid()` per statement. Remaining findings are INFO only: 103 unindexed-FK notices and six unused-index notices; review these against real workload before adding/removing indexes.
- The user-reported local validation run on 2026-12-14 passed: 403 database security assertions across seven pgTAP files, 8/8 frontend tests, Edge security checks, TypeScript checks, Vite production build, local migration reset and Supabase DB lint with no schema errors. The platform governance/settings, branch-scoped learner-picker, academic catalog lifecycle and student live-class pgTAP files add 59 database assertions after that run, and five currency-helper unit tests have also been added. None of these new tests has been included in the user-reported run; execute the complete current suite once implementation is frozen.
- A subsequent expanded local run applied all migrations and passed DB lint, frontend unit tests (13/13) and Edge security checks, but exposed a malformed live-class table cell in `src/StudentPortal.tsx` and four stale policy-name assertions in `operations_modules.test.sql`. Both were corrected on `staging/client-demo` in commits `eae1cb6` and `78fc254`; later Finance regression coverage raised the expected database security suite to 468 assertions. Nine additional pgTAP assertions now inspect the staging user-provisioning preflight's staging-project issuer pin, role allowlist, platform/institution authority, active institution/branch checks, self-provisioning guard and fixed search path; the expected suite total is now 479 assertions across 12 pgTAP files. Two catalog-wide assertions also fail the suite if any public SECURITY DEFINER function loses its `pg_catalog`-first fixed search path or becomes executable by `anon`. The full typecheck/build and current security suite have not yet been rerun after the latest changes.
- Admission review metadata is now assigned by the database trigger: the final reviewer identity comes from `auth.uid()` and `reviewed_at` from `statement_timestamp()`, so a browser cannot backdate a decision. The UI submits only the decision status. A fresh hosted catalog check confirmed the `BEFORE INSERT OR UPDATE` trigger is attached to `public.admission_applications`, and its SECURITY DEFINER function is owned by `postgres` with `search_path=pg_catalog, pg_temp`. Hosted staging migration `server_managed_admission_review_timestamp` is applied and recorded as `20261213204907`; a DDL-free marker preserves hosted history order, while canonical replay-safe DDL is at `20261221100000` after schema dependencies. Two pgTAP assertions cover server-managed reviewer identity and timestamp.
- Hosted staging migration `direct_student_admission_enrollment` is applied and recorded as version `20261213192302`. The repository keeps a DDL-free compatibility marker at that version and the canonical replay-safe migration after the academic schema, so clean local resets preserve dependency order.
- Latest live staging role inventory (read-only check, 2026-12-14): two institutions, two branches, five active memberships and six active role assignments. Active platform `super_admin`, institution-wide `admin`, `admissions` and `finance` assignments, plus branch-scoped `mentor` and `student` assignments are present in the Test institution. Finance is present; do not create a duplicate Finance account. The Ethical Learner institution currently has no active role assignments. Each institution currently has only one live branch, so browser acceptance across two live branches remains open. The automated `tenant_security_foundation.test.sql` fixture already creates two branches in one tenant and verifies branch-admin visibility plus rejection of a cross-branch enrollment; the expanded suite must still pass, and a second synthetic staging branch with separate test identities is required for live browser evidence. Recheck inventory immediately before the client demo.
- Learner Directory now shows each branch-scoped learner's primary contact, current/most recent batch enrollment and profile status, rather than only an internal profile UUID. User Management and Access Management navigation is restricted to institution-wide admins, matching the current server-side authorization contract; branch-scoped admins do not see institution-wide user controls.
- Every newly added settings/course/batch audit write now supplies a fresh `request_id`, avoiding collisions with the audit table's `NULLS NOT DISTINCT` idempotency key when the same record is updated more than once. The hosted correction is recorded as `fix_audit_event_request_ids` version `20261213202722`; the canonical follow-up migration is `20261220130000`.
- Courses & batches now has audited lifecycle controls. `set_course_status(uuid,text)` permits only draft → active/archive and active → archive for admins. `set_academic_batch_status(uuid,text)` permits draft → active/cancelled and active → completed/cancelled for admins/admissions; cancellation is blocked while active learner enrollments exist. Every accepted transition writes an audit event. Both RPCs use fixed search paths and authenticated-only execution. Hosted staging migration `academic_catalog_lifecycle` is recorded as `20261213202553`; its DDL-free marker and canonical migration at `20261220120000` preserve clean-reset order. Its 12 pgTAP assertions are registered in `npm run test:security`.
- Finance and certificate workflows now use a least-privilege learner picker RPC, `list_branch_learner_options(uuid,uuid)`, instead of asking staff to paste internal learner UUIDs. The SECURITY DEFINER function checks an active admin/admissions/finance role in the selected institution and branch and returns only learner profile ID, display name and status. Finance invoice, receipt and refund forms now accept rupee amounts and convert them to integer paise before submission; invoice/receipt/installment/refund tables display formatted currency. Hosted staging migration `branch_scoped_learner_picker` is recorded as `20261213202025`; a DDL-free history marker and canonical migration at `20261220110000` preserve clean-reset order. Its seven pgTAP assertions are registered in `npm run test:security` and await the final grouped run.
- Finance invoice creation, issue/void lifecycle, manual receipt ledger, installment schedules/receipt allocations, refund request/independent decision/manual evidence processing and role-filtered reports are present on staging. The receipt guard accepts issued, partially-paid and overdue invoices, checks currency and outstanding balance under an invoice row lock, and updates invoice state/audit on receipt insertion. Refund processing now locks its invoice to serialize against concurrent refund reservations. Payment gateway settlement is intentionally not enabled; manual receipt/evidence records are not provider settlement proof. Four Finance regression assertions were added to `operations_modules.test.sql`; include them in the final clean-reset suite.
- Institution settings are now connected to the workspace navigation. The new `update_institution_workspace_settings(uuid,text,text)` SECURITY DEFINER RPC requires an authenticated institution-wide admin role, validates the IANA timezone and display-name length, updates only an active institution and writes an audit event with a unique request ID. The active-institution guard is recorded as hosted migration version `20261213203147` and replayed by canonical migration `20261220142000`. Direct authenticated UPDATE on `public.institutions` remains denied. Hosted staging migration `platform_audit_and_institution_settings` is recorded as `20261213201510`; the repository includes a DDL-free marker at that hosted version and canonical DDL at `20261220100000` after its schema dependencies.
- Super Admin Governance now includes a read-only latest-100 audit event explorer. The consolidated RLS SELECT policy includes the `app_private.actor_is_super_admin()` predicate alongside the existing tenant-admin scope; the UI selects event metadata only and does not expose learner or finance payloads. `supabase/tests/platform_governance_settings.test.sql` covers the settings RPC grants/search path, direct-update denial and Super Admin audit policy. This new test file is registered in `npm run test:security` and still awaits the final grouped run.
- Student and Mentor portals now expose live-class join links. Students call `get_my_live_classes(student_profile_id)`, which is bound to the exact profile selected by the portal and returns only scheduled/live sessions in that profile's active enrolled batches after checking the authenticated identity, active institution membership, active student role, active learner profile and enrollment time window. The RPC returns only session/batch details and only HTTPS join URLs; students do not receive direct SELECT access to staff-managed live-class rows. Mentors see the join link only for sessions in their active assigned batches. The hosted function was applied through three hardening revisions recorded at versions `20261213202850`, `20261213202950` and `20261213203048`; each hosted version has a DDL-free history marker, while canonical DDL is at `20261220140000` with profile binding finalized by `20261220141000`. Ten pgTAP assertions are registered in `npm run test:security`.
- Hosted policy consolidation is recorded as migration `consolidate_permissive_policies` version `20261213203441`, with canonical DDL at `20261220150000`; the `auth.uid()` initplan optimization is recorded as `20261213203515`, with canonical DDL at `20261220151000`. Both hosted versions have DDL-free markers for clean local resets. `supabase/tests/consolidated_policy_access.test.sql` adds 18 assertions to `npm run test:security` and checks the combined read predicates, separated write policies and statement-cached auth identity.
- The Mentor portal now exposes a branch-scoped attendance marking workflow for open sessions in active assigned batches. It loads the enrolled roster for the session timestamp, preloads existing marks and submits through the guarded `bulk_mark_attendance` RPC; mentors cannot select unassigned batches or locked sessions through this UI. Academic, operational and guardian-consent screens now also calculate visible scopes and write controls against institution-wide or matching branch-specific role assignments, instead of treating any role in the institution as permission for every branch. Server-side RLS and RPC checks remain authoritative.
- The enquiry-to-application gap is now addressed on staging: `create_admission_application_from_enquiry(uuid)` checks the signed-in actor's institution/branch role, rejects closed enquiries, creates a submitted application with a server timestamp, updates the enquiry to `converted`, and returns an existing application on repeat calls. A partial unique index enforces one application per enquiry. The Admissions table now exposes `Create application` and shows when an application already exists. Hosted staging migration `admission_enquiry_application_submission` is applied (recorded as `20261213200419`); the repository includes a no-op history marker at that version and canonical replay-safe DDL after the academic schema. A dedicated pgTAP file is included in `npm run test:security`. Local clean-reset/test and browser verification are still required.
- Admissions conversion was found to still require an accepted student invitation, which conflicts with direct Login ID + temporary-password onboarding. The staging branch now changes this workflow to select an already activated learner in the same institution/branch, validates the active student membership/role in the RPC, and records enrollment/application audit events. The legacy two-argument invitation-dependent RPC is revoked. The hosted staging migration is applied; SQL verification confirms the invitation dependency is absent, the legacy RPC is revoked, authenticated access is retained for the guarded replacement, anon access is denied, branch membership is checked and audit events are written. Clean local regression and browser workflow verification remain.
- Vercel preview `https://ethical-learner-management-preview-gt6xryi4e-maveriqode.vercel.app` remains READY on commit `a734266` (`Add enquiry to submitted application workflow`), but it is now stale: it does not include the subsequent Institution Settings, Super Admin audit explorer, Mentor attendance marking or branch-aware UI changes. A fresh preview attempt for a later staging head previously returned `402 payment_required` for the free daily deployment quota (`api-deployments-free-per-day`). Re-deploy the exact accepted staging head after the quota resets; the Vercel preview project currently has SSO protection enabled, so client access must be deliberately arranged. No production deployment was attempted. A fresh read-only Vercel lookup on 2026-12-14 for staging commit `806bb5bfd2f67b476a9983ff99a45897dccd7ce4` returned no matching preview deployment; do not use the older alias as the client-demo build. A direct preview deployment request for the latest docs-only staging head `31f6107f5156f2cdeeee348eee4e01533d1d938f` was rejected by Vercel with HTTP 402 (`api-deployments-free-per-day`, retry after 86400 seconds). The preview project remains unchanged; no production target was requested. Reattempt the exact accepted staging SHA after the quota window resets.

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
- [ ] Branch-scoped staff cannot access another branch in the same institution unless explicitly assigned; visible UI controls must match the exact branch assignment.
- [ ] Student can access only own profile, enrolments, attendance, submissions, invoices, certificates and notifications.
- [ ] Mentor can access only assigned batches/learners and permitted grading/attendance actions.
- [ ] Admissions and Finance permissions are independently verified, including combined assignments.
- [ ] Institution Settings can be edited only by institution-wide admins; branch-scoped admins and non-admin staff remain read-only.
- [ ] Super Admin audit explorer returns metadata only and rejects non-Super Admin access.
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
- [ ] Audit records are written for privileged operations and cannot be modified by browser clients; Super Admin can read only the audit metadata view, while institution admins remain limited to their tenant.

### UX, accessibility and reliability
- [ ] Every visible navigation item opens a working screen or is clearly marked unavailable; no dead buttons or misleading status badges. Institution Settings and the Super Admin audit explorer are now implemented but still require role-by-role browser acceptance.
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


See [`CLIENT_DEMO_RUNBOOK.md`](./CLIENT_DEMO_RUNBOOK.md) for the staging client demonstration sequence and integration boundaries.
