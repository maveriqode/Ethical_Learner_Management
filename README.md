# Ethical Learner Management OS

An independent education management system for Ethical Learner. This repository is separate from the public website and its admin panel and uses its own Supabase project.

## Phase 1D status (draft)

The feature branch contains branch-scoped admissions enquiries/applications, learner directory, courses and batch management, mentor profiles/assignments, attendance sessions and marking. Admission decisions require an independent reviewer; approved applications can be converted into a linked student profile and batch enrollment after the applicant accepts a verified branch-scoped student invitation. See [implementation status](docs/PHASE_1D_STATUS.md).

## Phase 1E–1T status (draft)

The branch also contains student and mentor portals; assessment creation, student text submissions and batch-scoped mentor grading; fee invoices and manual receipts with balance/currency guards, 2–24 installment schedules with FIFO receipt allocation, and controlled manual refund requests with independent approval and evidence-required processing; live-class scheduling metadata; admin certificate issue/revoke; announcements with in-app notification fan-out; and branch-scoped dashboard/report counts. Admins can create batches and assign mentors through audited, role-checked database functions. Online payment collection, card storage, video-provider provisioning, email/SMS/push delivery, certificate PDFs/signatures/public verification, attachment uploads and guardian self-service, delegated access, and external consent/identity verification integrations are not enabled. A staff-managed, evidence-reference-backed guardian relationship and purpose-specific consent register has been added, with independent verification, expiry, withdrawal and relationship revocation; it does not grant guardian portal or learner-record access. The student portal displays each learner's own installment schedule. Refund evidence is finance/admin-only; manual refund evidence recording does not execute a payment transfer.

Latest fully successful GitHub Actions validation run #265 passed on commit `f80313433930df7048fcfbb110ec8136d6546779`: Node 22 dependency install, high-severity npm audit, TypeScript typecheck, unit tests, Edge Function security checks, production build, disposable local Supabase startup, all migrations, database lint (no schema errors/warnings), **364 pgTAP assertions**, and invitation concurrency test. Platform lifecycle tests cover confirmed initial-admin provisioning, no self-assignment, branch/institution suspend/reactivate/close, terminal closure and tenant access denial while suspended. Attendance coverage includes batch-scoped roster marking and independent correction review; finance coverage includes instalment schedules, FIFO receipt allocation and controlled manual refunds. This validates the feature branch in a disposable local stack, not production readiness. Browser/mobile E2E, accessibility, load, penetration, independent security and DPDP/legal reviews remain outstanding. Do not apply migrations to hosted Supabase before independent review and explicit release approval.

## Phase 1B / 1C status

The repository includes the local-only tenant and authorization foundation, a new-user and existing-account invitation acceptance path, sign-in/password recovery, session validation/logout, and an access-management preview backed by caller-JWT Edge Functions and RLS. The second migration and UI have been verified only in the disposable local PostgreSQL/Supabase stack and automated component/security tests. Auth email delivery is provider-dependent; existing confirmed accounts must be notified out of band because no invitation email was sent for them. This remains a foundation, not a complete production management system. Student provisioning is supported through branch-scoped student invitations, identity-verified acceptance and audited approved-application conversion. Hosted Supabase and the existing Ethical Learner website/admin have not been changed. Review [Phase 1B onboarding decision](docs/PHASE_1B_ONBOARDING_DECISION.md), [database architecture](docs/DATABASE_ARCHITECTURE.md), [readiness checklist](docs/PHASE_1B_READINESS.md), and [security notes](docs/SECURITY.md).

## Phase 0 status

The repository includes a responsive management workspace shell, React + TypeScript + Vite frontend foundation, security and architecture documentation, environment variable examples, and a Supabase CLI migration scaffold. Phase 0 describes the initial shell only. Later feature-branch phases add tenant-scoped authentication, database policies, academic operations, student/mentor portals, finance, communication and safeguarding workflows. Production release remains gated by hosted migration approval, external provider configuration and independent end-to-end/security review.

## Stack

- React, TypeScript, Vite
- Tailwind CSS and shadcn/ui conventions
- Supabase Database, Auth, and Storage in project `nqautevgnztparltgcup`
- GitHub for source control

## Local setup

1. Install Node.js 22+ and npm (the current Supabase JS dependency line requires Node 22 or newer).
2. Copy `.env.example` to `.env.local` and set the project URL and public anon/publishable key from the dedicated Supabase project.
3. For local Edge Functions, copy `supabase/.env.example` to `supabase/.env` or pass it with `npx supabase functions serve --env-file supabase/.env.example`.
4. Install dependencies with `npm install`.
5. Start the frontend with `npm run dev`.

Never put a service-role key or other privileged credential in a `VITE_*` variable. Vite bundles those values into browser code. Use server-side Supabase policies and trusted server-side functions for privileged operations.

## Commands

- `npm run dev` — local Vite server
- `npm run build` — TypeScript check and production build
- `npm test` — local auth form validation, sign-in failure, recovery request, expired-reset and session/logout UI tests
- `npm run test:edge-security` — static checks for JWT-authenticated Edge handlers and absence of privileged frontend keys
- `npm run preview` — preview production build
- `npx supabase start` — starts a disposable local Supabase stack (requires Docker); this repo uses alternate ports to avoid an existing local stack
- `npx supabase functions serve --env-file supabase/.env.example` — serves the Edge Functions locally with JWT verification enabled by the project config
- `npm run test:security` — runs the foundation pgTAP policy tests plus a two-connection invitation-acceptance race test against the local stack
- `npx supabase db lint --schema public,app_private --fail-on warning` — local database lint after migrations are applied
- `npx supabase stop` — stops only this project's local stack

## Security baseline

Authorization must be enforced by PostgreSQL Row Level Security (RLS) and trusted role-management flows. The browser client uses only the public anon/publishable key. See [docs/SECURITY.md](docs/SECURITY.md) before adding schema or auth flows. No permissive RLS policies are included.

## Roles

The planned application roles are `super_admin`, `admin`, `admissions`, `finance`, `mentor`, and `student`. Role assignment and authorization are server-controlled; user-editable metadata is not an authority source.

## Supabase

The Supabase CLI scaffold is in `supabase/`. Do not link or push this local foundation to the hosted project. Migrations require independent review, backup/restore proof and release approval. This work does not deploy or change hosted Auth, grants, functions, triggers, policies or storage.

## Vercel preview deployment

The repository includes `vercel.json` so client-side routes such as `/recover`, `/reset-password`, `/accept-invitation` and `/access` resolve to the Vite application on refresh. Vercel build settings are:

- Framework preset: Vite
- Install command: `npm ci`
- Build command: `npm run build`
- Output directory: `dist`
- Required Preview environment variables: `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` (public anon/publishable key only)

A Vercel preview is for UI and integration rehearsal only. It is not a working authenticated environment until the dedicated staging Supabase database has the reviewed migrations and the required Edge Functions/Auth redirect settings are configured. Never add a service-role key, database password or other privileged secret to a `VITE_*` variable. Do not point preview deployments at production learner data.

## Staging environment status (2026-12-13)

- Dedicated staging Supabase project: `nqautevgnztparltgcup` (region `ap-southeast-2`). The application schema is deployed only to this dedicated staging project; the existing production website/admin and production databases are not part of this deployment.
- 32 migrations are recorded in Supabase migration history using the exact repository migration versions. The staging schema contains 37 application tables, all with RLS enabled, and 67 public-schema policies. No learner/institution seed data has been inserted.
- The pre-existing `public.rls_auto_enable()` event-trigger function has had direct EXECUTE revoked from PUBLIC, anon and authenticated; the `ensure_rls` DDL event trigger remains enabled.
- Four JWT-protected Edge Functions are deployed: `accept-invitation`, `access-change`, `access-context`, and `provision-invitation`.
- No Auth users or first `super_admin` have been provisioned. Initial super-admin bootstrap remains an out-of-band, dual-controlled operation; do not create an admin by browser RPC or client metadata.
- A Vercel staging-target build is ready for the feature branch. The project uses Vercel team SSO protection. Branch-specific Preview environment variables are configured separately for the standard Git Preview deployment.
- This is a staging integration rehearsal, not production approval. Auth provider email delivery, callback allowlists, first-admin bootstrap, real-user end-to-end testing, accessibility, load, penetration, independent security and DPDP/legal reviews remain release gates.
