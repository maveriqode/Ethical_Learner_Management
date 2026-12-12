# Ethical Learner Management OS

An independent education management system for Ethical Learner. This repository is separate from the public website and its admin panel and uses its own Supabase project.

## Phase 1B status

The repository contains a local-only Tenant & Security Foundation migration and authenticated Edge Function boundaries for staff invitations, invitation acceptance, access context, and admin access-change approvals. This is not the complete management system and is not a production-ready onboarding deployment. Student provisioning is intentionally blocked until approved admissions conversion exists. The hosted Supabase project has not been changed. Review [Phase 1B onboarding decision](docs/PHASE_1B_ONBOARDING_DECISION.md), [database architecture](docs/DATABASE_ARCHITECTURE.md), [readiness checklist](docs/PHASE_1B_READINESS.md), and [security notes](docs/SECURITY.md).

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
- `npm run preview` — preview production build
- `npx supabase start` — starts a disposable local Supabase stack (requires Docker); this repo uses alternate ports to avoid an existing local stack
- `npx supabase functions serve --env-file supabase/.env.example` — serves the Edge Functions locally with JWT verification enabled by the project config
- `npm run test:security` — runs the foundation pgTAP policy tests plus a two-connection invitation-acceptance race test against the local stack
- `npx supabase stop` — stops only this project's local stack

## Security baseline

Authorization must be enforced by PostgreSQL Row Level Security (RLS) and trusted role-management flows. The browser client uses only the public anon/publishable key. See [docs/SECURITY.md](docs/SECURITY.md) before adding schema or auth flows. No permissive RLS policies are included.

## Roles

The planned application roles are `super_admin`, `admin`, `admissions`, `finance`, `mentor`, and `student`. Role assignment and authorization are server-controlled; user-editable metadata is not an authority source.

## Supabase

The Supabase CLI scaffold is in `supabase/`. Do not link or push this local foundation to the hosted project. Migrations require independent review, backup/restore proof and release approval. This work does not deploy or change hosted Auth, grants, functions, triggers, policies or storage.
