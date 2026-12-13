# Client Demo Runbook

This runbook is for the staging environment only. Do not use production accounts or real learner data in a client demonstration.

## Environment

- Branch: `staging/client-demo`
- Supabase staging project: `nqautevgnztparltgcup`
- Vercel project: `ethical-learner-management-preview`
- Preview access protection is enabled. Confirm the client has the required Vercel access before the meeting.
- Production database, production deployment and `main` remain outside this runbook.

## Current preview status (2026-12-14)

- The latest READY Vercel preview currently points to an older staging commit (`fb0bd74491935d2ca1801af76d0d074b7c52260b`), not the current accepted staging source. A deployment for the current staging SHA was blocked by Vercel's `api-deployments-free-per-day` HTTP 402 limit (retry window 24 hours).
- SSO protection is enabled for the preview project. Do not send the old preview as the latest client-demo build. Before the meeting, resolve the Vercel deployment quota, deploy the exact accepted staging SHA, verify READY state and arrange client SSO access.
- The latest local regression report is green: 480/480 database assertions, 13/13 frontend tests, typecheck, Edge security checks, production build and DB lint. This does not replace browser acceptance with each role.

## Demo roles

Use separate accounts for each role. Institution staff and learners are provisioned by an Institution Admin with a Login ID and one-time temporary password; there is no invitation or email verification step for these accounts. Each new account must change its temporary password on first login.

**Current staging preflight (2026-12-14):** active Super Admin, Institution Admin, Admissions, Finance, Mentor and Student assignments are present in the Test institution. Finance already exists; do not provision a duplicate account. The Ethical Learner institution currently has no active role assignments.

| Role | Demonstration focus |
| --- | --- |
| Super Admin | Institution and branch lifecycle, initial Institution Admin activation, platform governance and audit explorer |
| Institution Admin | Workspace overview, institution settings, user management, access management, courses, batches and reports |
| Admissions | Enquiry pipeline, application submission, independent review and learner enrollment |
| Mentor / Teacher | Assigned batches, attendance marking, live classes, assessments and grading |
| Student | Enrolments, live classes, assessments, attendance, invoices, certificates and notifications |
| Finance | Learner selection, invoices, manual receipts, installments, refund approval and evidence recording |

## Recommended demonstration flow

1. **Super Admin:** open the institution directory, confirm the staging institution and branch, and show the platform audit explorer. Avoid provisioning a second institution unless the client specifically needs to see the workflow.
2. **Institution Admin:** open the workspace overview, review institution settings, and show User Management. Create demo staff/learner accounts with synthetic names and contacts only.
3. **Admissions:** create an enquiry, use **Create application**, and confirm the application appears as Submitted. Use a different authorized Admissions/Admin account for final approval or rejection; the application creator cannot make the final decision.
4. **Admissions enrollment:** after approval, select an already activated learner and an active batch, then use **Provision learner**. Confirm the application is linked to the learner.
5. **Mentor:** open an assigned batch, mark attendance in an open session, view the live-class schedule, and grade a submitted assessment. Only assigned batches are available.
6. **Student:** sign in with the learner account and show enrolments, upcoming live classes, assessment submission, attendance, fees, certificates and notifications.
7. **Finance:** create a draft invoice using the learner selector and rupee amounts. If demonstrating installments, create the schedule while the invoice is still draft, then issue it. Record a manual receipt against an issued, partially-paid or overdue invoice and confirm the balance/status and installment allocation update. For refunds, use a second authorized staff account to approve/reject the request, then record manual evidence separately.

## Important workflow controls

- Final admission decisions require an independent reviewer.
- Batch cancellation is blocked while active learner enrollments exist. Complete the batch instead, or resolve enrollments through the approved workflow.
- Finance receipts are manual records. The platform does not collect or settle payments through a payment gateway in this staging build. An invoice is a draft until issued; installment schedules must be created before issue. Overdue invoices remain eligible for manual receipt reconciliation.
- Refund approval and recording manual refund evidence are separate actions; the requester cannot approve their own request.
- Staff and learner first login requires a password change before workspace access.
- User Management and institution-wide Access Management require an Institution Admin with institution-wide scope. Branch-scoped staff only see the branches and workflows assigned to them.

## Final browser acceptance checklist

Complete these checks only after the exact staging commit is deployed and the final local regression suite passes.

- [ ] Super Admin can provision/manage institutions and branches and can view platform audit metadata.
- [ ] Institution Admin can create staff/learner Login IDs with one-time temporary passwords; first login forces a password change before workspace access.
- [ ] Institution-wide settings save the display name and valid IANA timezone; branch-scoped admins and non-admin staff cannot change institution settings.
- [ ] Institution Admin can create courses and batches; course and batch lifecycle controls enforce allowed transitions and write audit events.
- [ ] A batch with active learner enrollments cannot be cancelled.
- [ ] Admissions can create an enquiry and submit an application from it; duplicate application creation is prevented.
- [ ] A different authorized Admissions/Admin account can approve or reject the application; the creator cannot make the final decision.
- [ ] An approved application can be linked to an already activated learner and active batch; verify the enrollment and audit records.
- [ ] Mentor can mark attendance only for open sessions in assigned batches and can open HTTPS live-class links.
- [ ] Student can see only live classes for the exact selected student profile and its active enrolled batches; assessment submission remains within the published window.
- [ ] Finance can select learners without pasting UUIDs, create rupee-denominated invoices, record receipts, manage installments and process refund approval/evidence with separation of duties.
- [ ] A branch-scoped account cannot read or write another branch unless it has an explicit role assignment there. This requires at least two staging branches and separate test accounts.
- [ ] Non-Super Admin accounts cannot read the platform-wide audit explorer; anonymous callers cannot execute privileged RPCs.
- [ ] Legacy invitation provisioning/acceptance RPCs remain unavailable to API roles.

## Current integration boundaries

These capabilities are not represented as production-enabled in this build:

- Payment gateway collection, reconciliation and automated settlement.
- Configured production email/SMS delivery providers.
- Native Zoom / Google Meet / Microsoft Teams provisioning; live-class records use administrator-supplied HTTPS join URLs.
- Student file attachments and resubmission for assessments; current student submissions are text-only and one submission per assessment.
- Public signed-certificate verification.
- A separate guardian login portal.
- Platform-wide configuration and delegated platform-role management.

Do not promise these as live integrations during the demo. They require provider choices, credentials, operational policy and additional acceptance work.

## Before sharing the preview

- Deploy the exact accepted `staging/client-demo` commit to the Vercel preview project.
- Confirm the preview build is READY and points to that exact commit.
- Keep preview protection enabled unless an approved client access method is arranged.
- Confirm the browser session uses the staging Supabase project.
- Use synthetic data and separate role accounts.
- Do not merge to `main`, deploy production, or apply production migrations without explicit approval.
