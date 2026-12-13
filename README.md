# Ethical Learner Management OS

A tenant-scoped education management platform for institutions, with separate Super Admin and Institution Admin control planes. This repository is separate from the public website/admin panel and uses a dedicated Supabase staging project.

## Current product scope

The staging/client-demo branch contains:
- Super Admin institution lifecycle and platform access controls.
- Institution Admin workspace with institution-scoped user and access management, a live module directory and direct workflow shortcuts.
- Admissions enquiries/applications, learner directory, courses, batches, mentor assignments and attendance.
- Dedicated Student and Mentor portals, plus separate Admissions and Finance workspaces; assessments, submissions and grading.
- Fee invoices, receipts, installment schedules and controlled refund workflows.
- Live-class scheduling metadata, certificates, announcements and branch-scoped reporting.
- Audit-backed role and tenant boundaries enforced by PostgreSQL RLS and trusted Edge Functions.

**Important workflow boundary:** External payment collection, card storage, email/SMS/push delivery, video-provider provisioning, certificate signing/public verification, file attachment uploads, guardian self-service and external identity/consent integrations are not enabled. Do not represent these as production-ready capabilities. See [Launch readiness](docs/LAUNCH_READINESS.md), phase and security documents for exact boundaries.

## Role-based sign-in

The sign-in screen presents separate portals for Super Admin, Institute Admin, Student, Mentor/Teacher, Admissions and Finance. Users select the portal matching their account, then sign in with their Login ID and password. After authentication, the app checks the selected portal against the account's active server-provided role assignment. This selection cannot grant permissions; PostgreSQL RLS and trusted server-side access context remain authoritative. Accounts with a temporary password complete the mandatory first-login password change before entering their workspace.

## Account onboarding

### Institution Admin

The first Institution Admin uses the platform-controlled activation flow: one-time activation code, verified email OTP, password setup and server-side activation. Existing Admin ID + password sign-in remains supported.

### Staff and learner accounts (staging only)

Authorized administrators create staff and learner accounts directly from **User Management**:
- Super Admin can provision institution-scoped roles across active institutions.
- Institution Admin can create Admissions, Finance, Teacher/Mentor and Student accounts only within their own institution. They cannot create another Institution Admin.
- The system generates a Login ID and a temporary password. No invitation or password email is sent.
- The new user must sign in with those credentials and immediately set a new password before institution membership and role access are activated.
- A previously revoked first Institution Admin membership can be restored only through a fresh activation code; the revoked membership and matching role assignment are reactivated in place and audited. Suspended or otherwise inconsistent access states require platform review.
- Temporary passwords are shown once to the administrator and are not stored in application tables or sent by email.
- Mentor and Student accounts require a valid active branch.

See [direct account provisioning](docs/USER_ACCOUNT_PROVISIONING.md). This is a staging-only workflow and must not be deployed to production without a separately approved design and security review.

## Local setup

Requirements: Node.js 22+, npm, and Docker Desktop if you want to run the local Supabase stack.

1. Clone the repository and switch to the integrated staging branch:
   ```powershell
   git fetch origin
   git switch --track origin/staging/client-demo
   ```
   If the branch is already local, run `git switch staging/client-demo`.
2. Install dependencies:
   ```powershell
   npm ci
   ```
3. Create `.env.local` from `.env.example` and set the dedicated staging Supabase URL and public anon/publishable key. Never commit `.env.local`.
4. Start the frontend:
   ```powershell
   npm run dev
   ```
5. Open the local Vite URL printed in the terminal.

Never put a service-role key, database password or other privileged credential in a `VITE_*` variable. Vite bundles those values into browser code.

## Validation commands

Run these from the repository root:

```powershell
npm run typecheck
npm test
npm run test:edge-security
npm run build
```

For the disposable local Supabase database and full migration/security suite (Docker required):

```powershell
npx supabase start
npx supabase db lint --schema public,app_private --fail-on warning
npm run test:security
npx supabase stop
```

Passing automated tests is not a substitute for manual browser/mobile E2E, accessibility, load, penetration or independent security review. Use the role-by-role checklist in [Launch readiness](docs/LAUNCH_READINESS.md).

## Supabase environments

- Dedicated staging project: `nqautevgnztparltgcup`.
- Staging database migrations and staging Edge Functions support the current feature branch.
- Staging-only direct staff provisioning is pinned to this project and must not be deployed to production.
- Production first Institution Admin onboarding remains the separate activation-code + verified-email OTP flow.
- Do not apply staging-only migrations/functions to production. Do not seed real learner data into local development.
- The browser uses only the public anon/publishable key; database RLS and server-side functions enforce authorization.

## Vercel preview

Vercel preview project: `ethical-learner-management-preview` (Vite; install `npm ci`; build `npm run build`; output `dist`). Preview environment variables are `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`.

A READY preview exists at `https://ethical-learner-management-preview-6tc6etox8-maveriqode.vercel.app`, but it is pinned to older commit `336c99a` and does not contain the latest onboarding/security changes on `staging/client-demo`. A newer deployment has not completed because of Vercel's daily deployment quota. Do not use that older preview as release evidence; use the latest local staging branch until a fresh preview is verified.

## Security and release boundary

Authorization must be enforced by PostgreSQL RLS and trusted server-side role-management functions. User-editable metadata is not an authority source. Review [security notes](docs/SECURITY.md), [database architecture](docs/DATABASE_ARCHITECTURE.md), [account provisioning](docs/USER_ACCOUNT_PROVISIONING.md), and [launch readiness](docs/LAUNCH_READINESS.md).

This branch is for staging and local validation only. It has not been approved for production release. Do not merge it into `main`, deploy production, or apply staging-only database changes to production without explicit owner approval. Production `main` and production Supabase remain untouched.
