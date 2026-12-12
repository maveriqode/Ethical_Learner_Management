# Phase 1B Readiness Checklist

## Phase 1B local implementation update (2026-12-13)

The `feature/tenant-security-foundation` work implements a first local-only slice in `20261212203302_tenant_security_foundation.sql`: institutions, branches, profiles, memberships, role assignments, student profiles, batches, enrollments, mentor assignments, invitations, access-change requests, provisioning events and audit events (14 tables). The 14-table schema has explicit RLS, authenticated SELECT-only table grants, no direct client DML, least-privilege function grants, caller-JWT authorization RPCs, Edge Functions, 48 initial pgTAP assertions and a two-connection invitation race test. The pgTAP suite checks RLS on all 14 tables, fixed search paths and execution ACLs for SECURITY DEFINER functions, tenant/branch/mentor/student/finance scopes, role-change separation, invitation identity/state/replay, revocation, expiry and audit events. No hosted Supabase changes were made.

## Phase 1B.1 / 1C local closure update (2026-12-13)

Implemented locally: `20261213120000_existing_account_invitation_acceptance.sql` adds `get_invitation_context` and `accept_invitation_by_identity`. Existing confirmed Auth users can see minimal invitation context and link only after authenticating as the exact confirmed invitation email; the database derives `auth.uid()`, creates the membership and accepts the pre-authorized role in one transaction. No Auth user id or role is trusted from the browser. Invite/revoke and role-change interfaces use JWT-authenticated Edge calls; DB RLS/RPC authorization remains authoritative. Auth screens cover login, password visibility, recovery request, password update/invalid reset link handling, new-invite password setup, invitation status/acceptance and no-membership handling. Active sessions are validated with Auth `getUser`, access context is reloaded from the Edge Function, and logout is wired. These front-end forms and access management are implemented locally, not end-to-end tested against hosted Auth.

Locally tested on the disposable PostgreSQL 17 stack: `npm test` (6 UI tests), `npm run test:security` (58 pgTAP assertions plus a two-connection identity-verified acceptance replay race), and unauthenticated Edge requests (all 4 endpoints returned 401). `npm run test:edge-security` is a static JWT/credential-boundary check. Typecheck, production build, local `supabase db lint --schema public,app_private --fail-on warning`, `supabase config validate`, and `git diff --check` pass for this change set. Provider email delivery was not tested; a confirmed existing Auth account receives no email from this flow and must be notified out of band. Retry/cancel for failed new-user mail remains manual/operator-runbook work. `student` invitations, admissions approval/student provisioning, super-admin bootstrap, break-glass, live domain modules and hosted setup remain blocked. Do not treat this as a production clearance.

**Status:** Review checklist and proposed target inventory. Phase 1B is **not cleared to run migrations** until mandatory decisions, live catalog inspection and owner approvals below are complete. No SQL, migrations, live changes, or deployment occurred in Phase 1A.1.

## 1. Table inventory for Phase 1B

The reviewed design proposes 60 application tables. This is a complete target inventory for design review, not a claim that all tables are user-approved or must be created in one release. Confirm the inventory and first-slice scope against PHASE_1A_DECISION_REGISTER.md before creating any migration.

| Domain | Proposed tables |
| --- | --- |
| Institution, identity and authorization | institutions, branches, user_profiles, institution_memberships, branch_memberships, role_assignments, staff_profiles, student_profiles |
| Admissions | prospects, admission_applications, admission_events |
| Courses and enrollment | courses, batches, enrollments, mentor_assignments |
| Attendance and assessment | attendance_sessions, attendance_records, assignments, assessments, assessment_results, assignment_submissions, assignment_submission_attempts, assignment_requests, assignment_reviews, academic_appeals |
| Guardian/minor/privacy | guardian_profiles, student_guardians, guardian_verifications, student_age_assessments, student_consents, student_consent_events, guardian_access_grants, student_sensitive_identity, student_identity_checks, student_accommodations, student_sensitive_access_grants |
| Live classes | live_classes |
| Finance, tax and payments | fee_plans, invoices, invoice_lines, payment_transactions, refund_requests, institution_tax_registrations, invoice_tax_lines, payment_provider_configs |
| Workflows/certificates | approval_workflows, approval_steps, approval_policies, organization_change_requests, role_change_requests, certificate_templates, certificate_requests, certificates |
| Notifications, communications and reports | notifications, communication_threads, communication_participants, communication_messages, report_exports |
| File/audit foundations | file_records, audit_events |

The catalog contains 39 Phase 1A tables plus 21 Phase 1A.1 additions. Assignment attempt files are individual file_records linked by submission_attempt_id; a separate assignment-submission-file join table is not proposed. A new table may be added only through a reviewed design update and explicit RLS/storage design.

## 2. Required decision/sign-off gates

- [ ] Approve first deployment jurisdiction (India default is confirmed) and identify the institution/OS operator role per processing purpose.
- [ ] India counsel validates current DPDP Act/Rules commencement, applicable child/guardian requirements, institution-specific exemptions, notices, legal basis, rights and breach procedures.
- [ ] Decide age assessment, exact DOB necessity, guardian verification, accommodation/identity collection and guardian access scope. No assumption that all learners are minors.
- [ ] Approve retention schedule per record class, statutory/tax/education obligations, legal hold, backup lifecycle and deletion/anonymization procedure. Do not carry forward illustrative 12-month/seven-year defaults.
- [ ] Finance/accounting approves GST registration/configuration, tax component, place-of-supply, invoice corrections and tax engine/version policy. No tax rate is supplied or embedded.
- [ ] Select payment provider and approve merchant, environment, signing, idempotency, reconciliation, refund workflow and secret store. Keep payments disabled until configuration is complete.
- [ ] Approve branch semantics, branch transfer/history, institution/branch admin scopes, admissions/finance role scopes and staff membership lifecycle.
- [ ] Approve assignment attempt caps, late policy, extension authority, grade publication, appeal independence and review timelines.
- [ ] Approve refund amount bands/approvers, admission/certificate approvers, role grant/revoke matrix, super-admin dual control and emergency break-glass exception.
- [ ] Approve public certificate verification fields and rate-limit/anti-enumeration rules.
- [ ] Review target table inventory and batch order; approve the first migration scope.

## 3. Live Supabase catalog inspection (read-only prerequisite)

**Status: read-only inspection completed on 2026-12-13.** See [PHASE_1B_LIVE_SUPABASE_AUDIT.md](PHASE_1B_LIVE_SUPABASE_AUDIT.md) for the full record. Project ref `nqautevgnztparltgcup`, PostgreSQL 17.12, Supabase Dashboard environment marked PRODUCTION.

- [x] Confirm project/ref, PostgreSQL version, Data API exposed schemas/tables/functions, automatic exposure setting, extra search path, max rows, and installed extensions.
- [x] Inventory application relations, public types, indexes, constraints, grants, RLS policies, functions, event triggers, storage buckets/policies, relevant roles and public schema privileges/default ACLs.
- [x] Inspect `public.rls_auto_enable()`: definition, owner, SECURITY DEFINER flag, search_path, effective ACL, dependencies, dynamic SQL, and exception handling.
- [x] Inspect `ensure_rls`: event type, tag filter, enabled state, target function, and owner.
- [x] Inspect public schema CREATE privileges and service-role/table-owner RLS bypass implications.
- [x] Review visible Auth signup/email-confirmation settings, session limitations, visible rate limits, CAPTCHA/leaked-password protection, and URL configuration from owner-provided Dashboard screenshots.
- [x] Inspect full Auth Providers inventory: Email enabled; Phone, SAML 2.0, Web3 and all listed third-party/custom providers disabled/not configured as reported.
- [ ] Inspect remaining below-the-fold rate-limit settings (including Web3) and verify production email delivery/provider configuration.
- [ ] Optional diagnostic only: run the local PostgreSQL event-trigger rehearsal in `docs/LOCAL_SECURITY_REHEARSAL.md`. This is not a prerequisite for application development or the first migration because every migration will explicitly enable RLS and assert the result.
- [ ] Review hosted DDL-role reachability and HTTP PostgREST RPC behavior only if a future change to the existing event trigger/function is proposed. No trigger/ACL change is currently planned.
- [ ] Capture and verify a protected backup/restore point before any future hosted migration.

**Read-only result:** No application relations or storage buckets existed in the inspected project. The existing `ensure_rls` event trigger and `rls_auto_enable()` function were not modified. The function's exception handler logs failures without re-raising; treat this as a fail-open risk until isolated testing establishes the exact failure behavior. Dashboard showed automatic table exposure OFF and 0 of 1 functions exposed. Do not infer that database EXECUTE ACLs and Data API exposure are the same control.

No object, grant, trigger, policy, or function was changed during the audit. The project remains **NO-GO for hosted production migrations** until the owner and legal/business gates below are closed. The optional local rehearsal is not a blocker. Application-shell development, migration drafting, and local schema/policy tests may proceed without changing the hosted project.

## 4. Zero-cost local security rehearsal

A disposable PostgreSQL 17 Docker fixture is available at `docker-compose.security-rehearsal.yml`, with SQL probes at `supabase/tests/event_trigger_security_rehearsal.sql`. It is an optional diagnostic for the existing managed event trigger, not a required project milestone. It is intentionally not run as part of the normal build path. Regardless of trigger behavior, each application migration must explicitly enable RLS on every public application table, create reviewed policies, apply least-privilege grants, and run catalog assertions.

## 5. Logical migration batches

Use reviewed timestamped migrations generated with the installed Supabase CLI version and confirm its behavior from --help. Each batch is applied/tested on a disposable local stack or isolated Supabase branch first. RLS, privileges and catalog assertions belong in the same migration as each public table.

1. **Tenant and security foundation:** schemas/types, institutions, branches, memberships, user/staff/student profiles, role_assignments, private helper schema if justified, audit foundation. Seed no privileged user or secret.
2. **Workflow framework:** approval_workflows, approval_steps, approval_policies, organization_change_requests, role_change_requests. Add only necessary SECURITY DEFINER helpers after separate review.
3. **Admissions and catalog:** courses, prospects, applications/events; then batches/enrollments and scoped mentor assignments.
4. **Learning operations:** attendance, assignments, assessments/results, submission aggregate/attempts/requests/reviews/appeals. Policy snapshots and idempotency included.
5. **Guardian/privacy controls:** guardian profile/link/verification, age state, purpose-specific consent/event, access grants, identity checks, accommodation and named access grants. Only implement fields approved by legal/data owner.
6. **Finance/tax foundation:** fee plans, invoices/lines, optional tax registrations and invoice tax snapshots. Do not enable payment processing until policy/config is approved.
7. **Payment provider adapter:** disabled provider config, payment events, webhooks/idempotency and refunds/approval only after provider/finance sign-off.
8. **Certificates, communications, reports and storage:** templates/requests/certificates, notifications/threads/messages, file_records, private bucket definitions/policies, report export controls. Build only after parent tables and scopes exist.
9. **Hardening pass:** explicit grants, FORCE RLS review, non-exposed schema access, performance/index review, role/policy tests, backup/retention and operational monitoring.

Avoid one giant migration. Respect FK dependency order and avoid circular FKs. Existing organization_change_requests points to approval_workflows; typed subjects point to the workflow. Certificates point to file_records; file_records must not also point back to certificates. Document deferred constraints only if an actual necessity appears.

## 6. RLS and grants gate

- [ ] Every table in exposed public has RLS enabled before Data API privileges are granted; no default-open policy.
- [ ] Grant only required SELECT/INSERT/UPDATE/DELETE operations per table. For UPDATE, define SELECT visibility plus both USING and WITH CHECK; constrain immutable columns with privileges/trusted functions.
- [ ] Test each RLS policy using actual anon/authenticated JWT contexts and each role/scope; do not rely on frontend route guards.
- [ ] Identity source is auth.uid() plus current server-managed role/membership rows. Never use raw_user_meta_data, client-selected institution/branch, or client-supplied role as authority.
- [ ] Composite tenant/branch FKs and policy predicates align; all relationship joins require matching tenant keys.
- [ ] Student self scope follows FK to their own profile/enrollment; mentor access requires active exact batch assignment; guardian access requires verified relationship plus active exact data-scope grant.
- [ ] Finance tables/fields are accessible only to in-scope finance/admin (plus audited break-glass as separately approved); admissions/mentors get no finance role through broad views.
- [ ] Approval, role, finance, certificate, export and audit writes are server-controlled. No user can self-assign, self-approve, approve their own request, or change protected tenant keys.
- [ ] Views use security_invoker=true on PostgreSQL 15+ or are withheld from exposed schemas; review RPC grants separately.
- [ ] Review role ownership, postgres/service-role bypass, FORCE RLS behavior and SECURITY DEFINER execution. Default to invoker; any definer has fixed safe search_path, schema-qualified objects, no dynamic SQL, reason, owner review and minimal EXECUTE grants.
- [ ] Catalog CI check fails if any exposed base table lacks RLS, policy/grant review, or safe view settings.

## 7. Trusted functions and transaction requirements

Implement Edge Functions or tightly reviewed database functions for:

- invitation and identity linking; role requests, dual approval, grant/revoke, branch changes and session revocation;
- admission decision and accepted-application conversion;
- assignment attempt submission (server receive/deadline/attempt/idempotency), extension/resubmission requests, grade publication and appeal resolution;
- guardian verification/consent capture/withdrawal/access-grant lifecycle and sensitive access audit;
- invoice issue/tax snapshot and corrections; payment webhook verification/replay rejection/reconciliation; refunds after independent approval;
- certificate eligibility, issue/serial generation, revocation and public minimal verification;
- live-class join tokens, message/notification delivery, report generation/export, file scan and signed URLs;
- purge/legal hold and audit retention lifecycle.

Every endpoint verifies JWT, derives actor from auth.uid(), queries current scope/role, validates related records and workflow state, uses idempotency and concurrency-safe transactions, writes redacted audit events, and fails closed. Service-role credentials are only in trusted runtime secret storage; authenticate/authorize the caller before any bypass-RLS query. Payment endpoints return disabled until provider configuration and signatures are verified.

## 7. Storage policy requirements

All six proposed buckets remain private: admission-documents, learner-records, assignment-submissions, finance-documents, certificates, communication-attachments. Do not create them before parent tables/policies.

- [ ] RLS on storage.objects covers SELECT/list, INSERT, UPDATE/upsert, DELETE and signed URL creation as each operation requires.
- [ ] Resolve bucket/object to one file_records row and explicit parent FK. Never authorize only by client-controlled folder prefix, filename, object owner or claimed UUID.
- [ ] Re-evaluate parent RLS scope: applicant's application, student's own record, exact assigned batch attempt, finance invoice, certificate owner or communication participant.
- [ ] guardian documents require their explicit scoped grant; no guardian access to whole student bucket.
- [ ] Opaque object key, allowlisted MIME/size, quarantine and malware scan, no executable archive rendering, private cache settings.
- [ ] Signed URLs are short-lived, generated after auth check, never logged or persisted, and not used as permanent public access.
- [ ] Service-role-created objects have no user owner guarantee; metadata/policy controls remain authoritative.
- [ ] Test storage listing separately from download; verify no cross-bucket, guessed-key, expired-grant or deleted-parent access.

## 8. Required authorization and workflow tests

Run in isolated PostgreSQL 17/Supabase local stack and staging branch before release:

| Test actor/scenario | Expected result |
| --- | --- |
| anon/no JWT requests any learner/finance/audit table or private object | Denied/no rows. |
| Student A requests Student B profile, application, attendance, grade, invoice, attempt, consent, guardian link or file | Denied/no rows; no metadata side channel. |
| Student attempts to insert/update another learner's attempt, change received_at/late flag/score/role/tenant id, publish own grade or approve own case | Denied. |
| Student uploads text/file before opening/after closing, over max attempts, duplicate idempotency key, late without policy or after deadline | Deterministic reject or approved extension policy; server timestamp is authoritative. |
| Student with own submission sees draft/unpublished grade or another attempt | Only own permitted attempts and published review versions. |
| Mentor assigned to Batch A reads/grades Batch B; assignment expired/revoked; learner withdrew | Denied immediately. |
| Mentor grades own conflict case or resolves own learner's appeal as original grader | Denied/reassigned to independent reviewer. |
| Guardian with no linked account, unverified relationship, expired/revoked grant, or wrong data_scope | Denied; relationship alone is not access. |
| Guardian accesses adult learner without explicit valid authorization or tries peer learner | Denied. |
| Child/unknown age with required consent missing/withdrawn | Processing path follows approved legal policy and fails closed where required; no blanket institution exemption. |
| Admissions user reads finance tables, mentor notes, identity/accommodation fields without explicit scope | Denied/field withheld. |
| Finance user in Branch A reads Branch B invoices or applies wrong tenant/provider config | Denied. |
| Refund requester approves own request; requester/target approves role change; one approver attempts super_admin grant | Denied; two independent super_admin approvers required. |
| Refund amount exceeds approved band, concurrent refunds exceed payment, duplicate/out-of-order webhook | Reject/hold safely, no excess refund, auditable idempotent result. |
| Certificate request without completed requirements; duplicate serial; revoked credential; guessed verification token | No issue / unique constraint / invalid status only / rate limited with minimal response. |
| Cross-institution or cross-branch FK substitution, including all file and workflow joins | FK or RLS denies. |
| Migration creates exposed table without RLS; view lacks invoker protection; new bucket is public | CI/catalog gate fails. |
| revoked role/session, suspended institution, ended membership, expired access grant | No new access; token/session revocation behavior tested. |
| Service-role function called by unprivileged actor with changed institution/role payload | Server re-derives authority and denies; no secret or audit bypass. |
| Security definer path/ACL/event trigger behavior | Isolated staging tests show fixed path, expected DDL scope, no unauthorized object shadowing; do not alter live trigger as a test. |

## 9. Backup, rollback and operational gate

- [ ] Capture protected backup/restore point and confirm PITR/backup tier, retention, RPO/RTO and restoration authority.
- [ ] Restore into isolated project/branch; validate migration forward and rollback/compensating procedure. Do not use production learner data in test fixture.
- [ ] Prefer additive, backward-compatible migrations; deploy app compatibility first, migrate data in bounded batches, then remove old structures only after a separate approval.
- [ ] For financial, certificate, consent and audit facts, rollback is a compensating/void/revoke event, not destructive deletion.
- [ ] Define migration lock/concurrency, statement timeout, monitoring, alert owner and stop/roll-forward criteria.
- [ ] Backup before any later remediation of ensure_rls; never drop/disable it before body/ACL/events are inspected and a tested explicit RLS guard is live.
- [ ] Record applied migration checksum, actor, environment and post-deploy catalog assertions; no secrets in migration output or GitHub Actions logs.

## 10. Phase 1B go/no-go

**Not ready for hosted production migrations yet.** The design now has the submission/guardian/India/tax/payment structures. Hosted schema changes remain gated on the applicable owner approvals; India legal/privacy, GST and records-retention sign-off for affected domains; an explicit first-slice scope (including whether finance/payments are excluded); the completed read-only catalog audit; and a staged RLS/storage test plan. The local event-trigger rehearsal is optional and is not a gate. Frontend shell work, local schema drafting, and isolated authorization tests can proceed; no hosted SQL or deployment until the relevant gates are approved.


## 8. Cross-document consistency audit

The five Phase 1A design documents were reviewed against the ER catalog and this inventory. The six role labels remain exactly `super_admin`, `admin`, `admissions`, `finance`, `mentor`, and `student`; guardian is a relationship/identity, never a seventh role. Authorization scopes are consistent: institution membership is tenant boundary, branch membership narrows staff scope, mentors require an active exact-batch assignment, students are own-record only, and guardian access requires verified relationship plus active exact data-scope grant. Finance tables and files remain finance/admin scoped, with student access limited to own issued billing records.

The catalog inventory contains 60 proposed application tables, including `student_sensitive_identity`; Supabase-managed `auth` and `storage` objects are not application tables. Assignment files attach to immutable submission attempts through `file_records`; certificate files are referenced from the certificate row to avoid a cyclic parent pointer. Storage buckets are private and named in DATA_CLASSIFICATION.md and each file record has one authorized parent. Approval workflow types and role capabilities cover admissions, refunds, certificates, role changes, organization changes and academic appeals; workflow writes are trusted-server only. Every tenant child reference must use a declared composite candidate key in the identical column order. Nullable branch columns are never accepted as proof of branch equality; tenant operational approvals require branch scope. No DDL or migration has been generated/applied.

Known circular dependency: typed approval request rows and `approval_workflows` reference each other. Phase 1B must choose and document an atomic insert strategy (deferred constraint or create workflow then attach typed request in one trusted transaction) before SQL is authored. The isolated `student_sensitive_identity` table stays absent from ordinary student profile queries and only exists if approved as necessary. Consent, exact DOB, accommodations, GST behavior and retention require policy/legal review; schema defaults do not settle those rules.
