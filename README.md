# Ethical Learner Management OS

An independent education management system for Ethical Learner. This repository is separate from the public website and its admin panel and uses its own Supabase project.

## Phase 1D status (draft)

A draft core academic operations slice is available on the Phase 1D feature branch: branch-scoped admissions, learner directory, courses, mentor directory and attendance session screens; supporting tenant-aware migration, RLS policies, typed data services and pgTAP schema assertions. This draft has not yet been executed through the local build/security suite and is not production-ready. See [Phase 1D status](docs/PHASE_1D_STATUS.md). Do not apply its migration to hosted Supabase before local validation, independent security review and explicit release approval.

## Phase 1E status (draft)

The same feature branch now includes first-pass workspaces and tenant/branch-scoped schema foundations for assessments, fee invoices and manual receipts, live-class scheduling, certificates, institution announcements, user notifications, and branch-level operational counts. These are workflow foundations, not a fully integrated education platform: online payment collection, provider-backed video/email/SMS delivery, automated certificate eligibility/verification, learner-facing self-service screens, and complete approval/conversion flows remain disabled or unfinished. Several follow-up migrations harden tenant visibility, learner submission fields, mentor assignment scope, published assessment windows, attendance session locking, and finance receipt balance/audit integrity. Admins can assign mentors to batches through a guarded database RPC; staff can create attendance sessions, mark learners and lock sessions; finance staff can record immutable manual receipts with overpayment protection. pgTAP checks are authored and included in `npm run test:edge-security and `npm run test:security``, but have not been executed in this environment.

## Phase 1B / 1C status

The repository includes the local-only tenant and authorization foundation, a new-user and existing-account invitation acceptance path, sign-in/password recovery, session validation/logout, and an access-management preview backed by caller-JWT Edge Functions and RLS. The second migration and UI have been verified only in the disposable local PostgreSQL/Supabase stack and automated component/security tests. Auth email delivery is provider-dependent; existing confirmed accounts must be notified out of band because no invitation email was sent for them. This remains a foundation, not a complete production management system. Student provisioning is blocked until approved admissions conversion exists. Hosted Supabase and the existing Ethical Learner website/admin have not been changed. Review [Phase 1B onboarding decision](docs/PHASE_1B_ONBOARDING_DECISION.md), [database architecture](docs/DATABASE_ARCHITECTURE.md), [readiness checklist](docs/PHASE_1B_READINESS.md), and [security notes](docs/SECURITY.md).

## Phase 0 status

The repository includes a responsive management workspace shell, React + TypeScript + Vite frontend foundation, security and architecture documentation, environment variable examples, and a Supabase CLI migration scaffold. The current interface is a navigation/product preview only: it uses no live learner data and does not imply authentication, database policies, or operational workflows are complete.

## Stack

- React, TypeScript, Vite
- Tailwind CSS and shadcn/ui conventions
- Supabase Database, Auth, and Storage in project `nqautevgnztparltgcup`
- GitHub for source control

## Local setup

1. Install Node.js 20+ and npm.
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
