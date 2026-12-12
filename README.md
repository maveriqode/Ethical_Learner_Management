# Ethical Learner Management OS

An independent education management system for Ethical Learner. This repository is separate from the public website and its admin panel and uses its own Supabase project.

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
3. Install dependencies with `npm install`.
4. Start the frontend with `npm run dev`.

Never put a service-role key or other privileged credential in a `VITE_*` variable. Vite bundles those values into browser code. Use server-side Supabase policies and trusted server-side functions for privileged operations.

## Commands

- `npm run dev` — local Vite server
- `npm run build` — TypeScript check and production build
- `npm run preview` — preview production build

## Security baseline

Authorization must be enforced by PostgreSQL Row Level Security (RLS) and trusted role-management flows. The browser client uses only the public anon/publishable key. See [docs/SECURITY.md](docs/SECURITY.md) before adding schema or auth flows. No permissive RLS policies are included.

## Roles

The planned application roles are `super_admin`, `admin`, `admissions`, `finance`, `mentor`, and `student`. Role assignment and authorization are server-controlled; user-editable metadata is not an authority source.

## Supabase

The Supabase CLI scaffold is in `supabase/`. Link local work only to the dedicated project ref above. Migrations must be reviewed and include least-privilege RLS before handling real records. No deployment is performed by this repository foundation.
