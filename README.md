# Ethical Learner Management OS

A tenant-scoped education management platform for institutions, with separate Super Admin and Institution Admin control planes. This repository is separate from the public website/admin panel and uses a dedicated Supabase staging project.

## Current product scope

The feature branch contains:
- Super Admin institution lifecycle and platform access controls.
- Institution Admin workspace with institution-scoped user and access management, a live module directory and direct workflow shortcuts.
- Admissions enquiries/applications, learner directory, courses, batches, mentor assignments and attendance.
- Dedicated Student and Mentor portals, plus separate Admissions and Finance workspaces; assessments, submissions and grading.
- Fee invoices, receipts, installment schedules and controlled refund workflows.
- Live-class scheduling metadata, certificates, announcements and branch-scoped reporting.
- Audit-backed role and tenant boundaries enforced by PostgreSQL RLS and trusted Edge Functions.

External payment collection, card storage, email/SMS/push delivery, video-provider provisioning, certificate signing/public verification, file attachment uploads, guardian self-service and external identity/consent integrations are not enabled. See the phase and security documents for exact workflow boundaries.

## Role-based sign-in

The sign-in screen presents separate portals for Super Admin, Institute Admin, Student, Mentor/Teacher, Admissions and Finance. Users select the portal matching their account, then sign in with their Login ID and password. After authentication, the app checks the selected portal against the account's active server-provided role assignment. This selection cannot grant permissions; PostgreSQL RLS and trusted server-side access context remain authoritative. Accounts with a temporary password can complete the mandatory first-login password change before the role check is applied.

## Account onboarding

### Institution Admin

The first Institution Admin uses the platform-controlled activation flow: one-time activation code, email OTP verification, password setup and server-side activation. Existing Admin ID + password sign-in remains supported.

### Staff and learner accounts

Staff and learner accounts are created directly by an authorized administrator from **User Management**:
- Super Admin can provision institution-scoped roles across active institutions.
- Institution Admin can create Admissions, Finance, Teacher/Mentor and Student accounts only within their own institution. They cannot create another Institution Admin.
- The system generates a Login ID and a temporary password. No invitation or password email is sent.
- The new user must sign in with those credentials and immediately set a new password before institution membership and role access are activated.
- Temporary passwords are shown once to the administrator and are not stored in application tables or sent by email.
- Mentor and Student accounts require a valid active branch.

See [direct account provisioning](docs/USER_ACCOUNT_PROVISIONING.md).

## Local setup

Requirements: Node.js 22+, npm, and Docker Desktop if you want to run the local Supabase stack.

1. Clone the repository and switch to `feature/institution-admin-dashboard` for the latest integrated staging UI. This branch includes the role-based login and Student, Mentor, Admissions, Finance and Institution Admin workspace updates.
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

The GitHub Actions validation also runs the disposable Supabase migration, pgTAP and concurrency suite. Passing automated tests is not a substitute for manual browser/mobile E2E, accessibility, load, penetration or independent security review.

## Supabase environments

- Dedicated staging project: `nqautevgnztparltgcup`.
- Staging database migrations and staging Edge Functions support the current feature branch.
- Staging-only direct staff provisioning is pinned to this project and must not be deployed to production.
- Production first Institution Admin onboarding remains the separate activation-code + verified-email OTP flow.
- Do not apply staging-only migrations/functions to production. Do not seed real learner data into local development.
- The browser uses only the public anon/publishable key; database RLS and server-side functions enforce authorization.

## Vercel preview

Vercel project: `ethical-learner-management-preview`.

- Framework: Vite
- Install: `npm ci`
- Build: `npm run build`
- Output: `dist`
- Preview environment variables: `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`

The latest feature preview redeployment has been blocked by Vercel's daily deployment API quota. The existing preview alias may point to older code; use the local workflow above for the next round of testing until a fresh preview deployment is available.

## Security and release boundary

Authorization must be enforced by PostgreSQL RLS and trusted server-side role-management functions. User-editable metadata is not an authority source. Review [security notes](docs/SECURITY.md), [database architecture](docs/DATABASE_ARCHITECTURE.md), and [account provisioning](docs/USER_ACCOUNT_PROVISIONING.md).

This branch is for staging and local validation. It has not been merged into the production branch and must not be treated as production release approval. Browser/mobile E2E, accessibility, load, penetration, independent security and DPDP/legal reviews remain separate release gates.


## Current staging demo branch

The integrated role experience is available on `staging/client-demo` (kept separate from `main`). It includes:

- Separate sign-in destinations for Super Admin, Institution Admin, Student, Mentor/Teacher, Admissions and Finance.
- Administrator-created Login ID + temporary password onboarding for staff and learners, with mandatory password change at first login.
- Dedicated Student, Mentor, Admissions and Finance workspaces.
- Institution Admin operational overview with module navigation and access/user management shortcuts.

This branch is for staging review only. Do not promote it to production until the institution's role-by-role acceptance checks are complete. Production `main` and production Supabase remain untouched.
