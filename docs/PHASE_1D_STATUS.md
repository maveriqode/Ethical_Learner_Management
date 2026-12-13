# Management OS — Phase 1D–1Q implementation status

## What is present on this feature branch

### Authentication and tenant foundation
- Independent institution/branch workspace, invitation-based onboarding for staff and branch-scoped students, access management and caller-JWT Edge Function boundaries from the Phase 1B foundation.
- Role model: super_admin, admin, admissions, finance, mentor, student. Role assignments are server-side and tenant/branch scoped.
- The original Phase 1B/1C PRs remain separate; this branch is based on the Phase 1B auth foundation.

### Academic operations slice
- Admissions enquiries/applications, courses, mentor profiles, batch schedules, attendance sessions/records, learner contacts and private document metadata.
- Branch-scoped Admissions, Learners, Courses & Batches, Mentors & Staff and Attendance screens; admins/admissions can create batches through an audited role-checked RPC.
- Typed service functions and admission audit triggers.

### Additional operational modules
- Assessments and submissions.
- Fee invoices and manually recorded receipts in integer minor units (INR default); no card data or online gateway.
- Live-class scheduling with provider-neutral metadata; no provider integration or meeting provisioning.
- Certificate drafts with admin-controlled issue/revoke lifecycle; public verification, signed PDF generation and eligibility automation are not complete.
- Institution announcements and user notification inbox data model.
- Branch-scoped operational record-count reports.
- Staff-managed Guardian & Consent register for relationship requests, independent verification, purpose-specific consent, withdrawal and relationship revocation. No guardian login or learner-record access is created.
- Dedicated module workspaces with create forms for assessment drafts, invoices, live-class sessions, certificate drafts and announcements.

### Security work added
- RLS enabled for the additional tables.
- Finance invoice visibility is limited to finance/admin and the learner who owns the profile.
- Mentor assessment and live-class writes require access to the assigned batch.
- Learner submissions are limited to the learner's own profile and a published assessment window; grading fields cannot be supplied by the learner.
- Attendance record inserts/updates require an open session; locked sessions reject writes.
- Announcements require an active role in the branch.
- Notification reads are recipient-only.
- pgTAP schema/RLS/policy checks are included in the security test script.
- Admin-only mentor-to-batch assignment and end-assignment RPCs with audit events; admins/admissions can create batches and schedule batch sessions.
- Role-specific student and mentor portals; student portal shows own enrolments, attendance, submissions, invoices, certificates and notifications; mentor portal shows assigned batches and scoped academic activity.
- Student text-only assessment submission for published assessments in an enrolled batch; one submission per assessment.
- Mentor/admin batch-scoped grading RPC and mentor gradebook feedback UI; marks are bounded by assessment total and audited.
- Admin-only certificate issue/revoke RPCs with audit events; announcement publishing creates idempotent in-app notifications for active branch members.
- Independent admission application approval/rejection guard; creator cannot approve/reject their own application.
- Branch-scoped student invitations; after verified acceptance, an approved application can be converted into a student profile and batch enrollment through an audited server-side RPC that verifies the accepted branch-scoped student invitation.
- Database-level branch/enrollment integrity guards now bind attendance, assessment submissions, fee invoices and certificates to the learner's actual branch and enrollment; assessment and attendance timestamps are server-authoritative.
- Read-only platform super-admin institution and branch directory; platform role is included in the access context and checked by a dedicated security-definer helper and RLS policies.
- Institution-scoped staff receive all active branches in their access context; branch-scoped staff receive only assigned branches.
- Guardian relationships and consent records are RLS-protected; verification requires a different staff member from the creator, consent is purpose-specific and evidence-referenced, and withdrawals/expiry/revocation are audited.
- Attendance session creation, learner marking and admin/admissions session locking UI; locked sessions reject record writes.
- Finance manual receipt entry with invoice-row locking, currency/balance validation, automatic invoice status sync and audit event.

## Still not complete

- Guardian self-service onboarding, identity-proof verification integration, legal review of age/lawful-guardian basis and notice/retention policy, purpose-specific delegated access grants and guardian portal. The current staff-managed register is an evidence/consent ledger only; it does not grant access. Self-service application submission and bulk student import are also pending.
- Bulk assignment management and staff offboarding workflow; secure create/end RPCs and admin UI for assigning mentors and ending active assignments are present.
- Full attendance roster loading, bulk marking, corrections, locking workflow and audit UI.
- Fee plans, discounts, instalments, refund approvals, receipt reversal, reconciliation reports and payment gateway integration.
- Assessment attachments, student resubmission and richer learner-facing course materials; current submissions are text-only and single-attempt.
- Live-class provider credentials, secure meeting creation and attendance sync.
- Automated certificate eligibility rules, PDF generation/signing and public verification endpoint; current issue/revoke lifecycle is admin-controlled but manual.
- Email/SMS/push delivery provider integration, templates, preferences and delivery logs; current announcement delivery is in-app only.
- Full dashboard analytics, exports, filters and scheduled reports.
- Read-only platform super-admin institution/branch directory with platform-role RLS; institution provisioning, suspension controls and complete settings remain pending.
- DPDP/legal review, guardian self-service and delegated access, retention and deletion workflows. The staff-managed consent register is not a legal-compliance determination.
- Accessibility, browser/mobile E2E, load and penetration tests.

## Verification state

The current pgTAP suites declare 62 tenant-foundation assertions, 67 academic-operation assertions and 60 operations/platform-security assertions (189 total). GitHub Actions run #177 passed the previous 161-assertion baseline, including the invitation concurrency test. The new Phase 1Q guardian consent migration and additional 28 assertions were added after that baseline and are awaiting current-head validation.

The latest fully completed GitHub Actions run (#177) passed the pre-Phase-1Q baseline. A new current-head run (#201) has been created for the guardian-consent changes; its result is pending. The completed baseline covered:
- `npm ci`
- High-severity dependency audit (`npm audit --audit-level=high`)
- `npm run typecheck`
- `npm test`
- `npm run test:edge-security`
- `npm run build`
- `supabase db lint --schema public,app_private --fail-on warning`
- `npm run test:security` (217 pgTAP assertions plus invitation concurrency test)

The current-head validation run #201 must pass before merge. The new guardian-consent migration adds branch-scoped guardian relationship records, independent relationship verification, purpose-specific consent, notice/evidence references, expiry, withdrawal and relationship revocation. Mutations are guarded security-definer RPCs; direct browser DML is revoked. Revoking a relationship withdraws its active consents. No guardian login, portal, learner-data access or notification entitlement is created. Legal basis and actual consent evidence remain subject to institutional policy and counsel.

The committed dependency lockfile uses patched Vitest 4.1.12. The validation workflow runs on Node 22 and uses a disposable local Supabase stack. These results validate the code and migrations in the feature branch only; they do not establish production readiness. Browser/mobile end-to-end tests, accessibility review, load testing, penetration testing and independent security review remain outstanding.

The migration set must not be applied to hosted Supabase until independent review and explicit release approval.

## Explicit safety boundaries

- No hosted Supabase migration/configuration, auth setting, storage bucket or Edge Function deployment was made.
- The existing public Ethical Learner website/admin and its Supabase projects were not accessed or changed.
- No paid provider, payment gateway, email/SMS service or video service was enabled.
- No PR was merged and no production deployment was made.
- The original unpushed Codex local Phase 1D commit was not recovered; this branch contains a reconstructed implementation and does not claim the local reported test count.
