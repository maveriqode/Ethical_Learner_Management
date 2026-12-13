# Management OS — Phase 1D–1T implementation status

## What is present on this feature branch

### Authentication and tenant foundation
- Independent institution/branch workspace, direct Login ID + one-time temporary-password onboarding for staff and learners, access management and caller-JWT Edge Function boundaries. Legacy invitation onboarding for staff/learners is disabled in the current staging flow.
- Role model: super_admin, admin, admissions, finance, mentor, student. Role assignments are server-side and tenant/branch scoped.
- The original Phase 1B/1C PRs remain separate; this branch is based on the Phase 1B auth foundation.

### Academic operations slice
- Admissions enquiries/applications, courses, mentor profiles, batch schedules, attendance sessions/records, learner contacts and private document metadata.
- Branch-scoped Admissions, Learners, Courses & Batches, Mentors & Staff and Attendance screens; admins/admissions can create batches through an audited role-checked RPC.
- Typed service functions and admission audit triggers.

### Additional operational modules
- Assessments and submissions.
- Fee invoices and manually recorded receipts in integer minor units (INR default); no card data or online gateway.
- Phase 1R instalment schedules: 2–24 ordered instalments must sum exactly to the draft invoice total; receipts automatically allocate oldest-first and update per-instalment paid balances.
- Controlled manual refunds: requests reserve net recorded receipts; a different finance/admin user must approve/reject; requester cannot approve or process; processing requires an evidence reference and is audit logged. Refund evidence is finance/admin-only and no gateway transfer is executed.
- Student portal displays the learner's own invoice instalment schedule.
- Phase 1S attendance: staff can load the session-time roster for a selected batch and mark up to 250 learners in one guarded RPC; duplicates, cross-batch/non-enrolled learners and closed sessions are rejected. Attendance record direct browser writes are revoked.
- Phase 1T platform administration: super-admin can provision an institution and initial branch, assign institution-admin membership to an existing email-confirmed Auth account (never self), create additional branches, suspend/reactivate institutions and branches, and permanently close them. Lifecycle actions are audited; closed entities are terminal.
- Tenant authorization now checks institution and branch status centrally; suspended institutions/branches lose tenant role checks, and suspended entities are omitted from the access context. Super-admin UI exposes provisioning and lifecycle actions.
- Reports module exports an aggregate-only branch summary CSV without learner-level personal data.
- Locked-session corrections use a separate request/review workflow. The requester cannot review their own request; only admin/admissions can approve/reject, and approved changes store reviewer identity, timestamp and correction request linkage with audit events. Correction request direct DML is revoked.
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
- Phase 1Q guardian register: branch-scoped parent/legal guardian relationships, evidence-reference-backed verification by a different staff member, purpose-specific consent with notice version and method, optional expiry, withdrawal and relationship revocation. Revocation withdraws active consents and audits each change. Direct browser DML is revoked; mutations use guarded RPCs.
- Guardian records do not create guardian accounts, portal access, learner-record grants or notifications. Identity documents are not stored. Age/lawful-guardian basis, actual consent evidence, notice and retention still require institution policy and legal review.
- Institution-level admin/admissions roles receive active branch choices in access context, while branch-scoped roles remain limited to explicitly assigned active branches.

## Still not complete

- Self-service admission submission and bulk student import; current staff/learner onboarding is administrator-managed with generated Login ID + temporary password and mandatory first-login password change. The first production Institution Admin continues to use activation code + verified-email OTP.
- Guardian self-service onboarding, identity-proof verification integration, legal review of age/lawful-guardian basis and notice/retention policy, purpose-specific delegated access grants and guardian portal. The current staff-managed register is an evidence/consent ledger only; it does not grant access.
- Bulk mentor assignment management and staff offboarding; secure create/end RPCs and admin UI for assigning mentors and ending active assignments are present.
- Attendance exports, correction analytics and scheduled attendance reporting; session-time roster loading, bulk marking, locking, correction requests, independent review and audit metadata are implemented.
- Fee plans/discounts, receipt reversal, refund execution/reconciliation reports and payment gateway integration. Instalment schedules and controlled manual refund approval/evidence recording are implemented.
- Assessment attachments, student resubmission and richer learner-facing course materials; current submissions are text-only and single-attempt.
- Live-class provider credentials, secure meeting creation and attendance sync.
- Automated certificate eligibility rules, PDF generation/signing and public verification endpoint; current issue/revoke lifecycle is admin-controlled but manual.
- Email/SMS/push delivery provider integration, templates, preferences and delivery logs; current announcement delivery is in-app only.
- Detailed dashboard analytics, filters, scheduled reports and data exports; current CSV export is aggregate branch summary only.
- Complete institution settings, branding, configuration and delegated platform operations; institution/branch provisioning, lifecycle controls and tenant suspension enforcement are implemented.
- DPDP/legal review, guardian self-service and delegated access, retention and deletion workflows. The staff-managed consent register is not a legal-compliance determination.
- Accessibility, browser/mobile E2E, load and penetration tests.

## Verification state

The current pgTAP suites declare **132 tenant-foundation + 91 academic/guardian + 141 operations/platform-security = 364 assertions**. GitHub Actions run **#262** passed on commit `c09b99f6d83b6fe4a7498a175dc0f0f6a3d92309`.

Verified in run #262:
- Node 22 dependency install and high-severity npm audit
- TypeScript typecheck
- Unit tests
- Edge Function security checks
- Production build
- Disposable local Supabase startup and all migrations applied
- `supabase db lint --schema public,app_private --fail-on warning` — no schema errors
- `npm run test:security` — 364 pgTAP assertions across all three suites passed
- Invitation concurrency test — one simultaneous acceptance returned `accepted`, the other `already_used`

The tests include platform lifecycle coverage: confirmed initial-admin account, no super-admin self-assignment, initial tenant membership/role, branch create/suspend/reactivate/close, institution suspend/reactivate/close, terminal close protection, audit events, and denial of tenant role/access context while suspended. They also include attendance workflow coverage: session-time roster enrollment checks, batch-scoped mentor marking, duplicate and cross-branch rejection, open-session enforcement, locked-session correction requests, requester/reviewer separation and correction audit metadata. They also include finance workflow coverage: exact-sum installment schedules, FIFO receipt allocation across instalments, invoice paid-state synchronization, requester/approver/processor separation, evidence-required manual refund recording, over-refund rejection and rollback of invalid schedules. They also include positive and negative guardian workflow coverage: relationship creation starts pending; the creator cannot verify their own relationship; a different in-scope administrator can verify; purpose-specific consent can be recorded and withdrawn; an adult-with-lawful-guardian basis is rejected for an ordinary parent relationship; relationship revocation withdraws active consents; and a mentor cannot create guardian records. Institution-level branch choice access is also covered.

These results validate the feature-branch code and migrations in a disposable local Supabase stack only. They do not establish production readiness. Browser/mobile end-to-end tests, accessibility review, load testing, penetration testing, independent security review, DPDP/legal review and operational restore/retention proof remain outstanding. The migration set must not be applied to hosted Supabase until independent review and explicit release approval.

## Explicit safety boundaries

- No production Supabase migration/configuration, auth setting, storage bucket or Edge Function deployment was made. The dedicated staging project is separate and is covered by the hosted staging rollout note below.
- The existing public Ethical Learner website/admin and its Supabase projects were not accessed or changed.
- No paid provider, payment gateway, email/SMS service or video service was enabled.
- No PR was merged and no production deployment was made.
- The original unpushed Codex local Phase 1D commit was not recovered; this branch contains a reconstructed implementation and does not claim the local reported test count.


## Hosted staging rollout (2026-12-13)

The dedicated staging Supabase project now has the feature migration stack applied and its migration ledger aligned to the exact repository migration versions. Verification found 37 public application tables with RLS enabled on every table, 67 policies, and zero seeded rows. The existing `ensure_rls` event trigger remains active; direct RPC execution of its `SECURITY DEFINER` function is revoked from PUBLIC, anon and authenticated. Four Edge Functions are deployed with JWT verification enabled: `accept-invitation`, `access-change`, `access-context`, and `provision-invitation`. No Auth users or first super-admin are created; first super-admin bootstrap remains out-of-band and dual-controlled. A Vercel staging-target deployment is ready, protected by team SSO. Standard Preview environment variables are configured branch-specifically for the Git Preview workflow. This does not approve production deployment.
