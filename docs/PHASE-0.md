# Phase 0 scope and current state

## Repository baseline

At Phase 0 start the private GitHub repository was empty: no files and no commit history. This foundation is its first commit.

## Included

- React + TypeScript + Vite application shell.
- Tailwind CSS setup and shadcn/ui configuration conventions.
- Browser Supabase client configured for public anon/publishable credentials only.
- Dedicated Supabase CLI scaffold and empty migration directory.
- Environment example and secret-focused ignore rules.
- Architecture and security documentation covering boundaries, planned roles, and next-phase gates.

## Explicitly not included

- Changes to the public website or its admin panel.
- Shared database, credentials, or integrations with those systems.
- Database schema, seed users, RLS policies, service-role keys, or real learner records.
- Deployment or production configuration.

## Checks

Run `npm install`, then `npm run typecheck` and `npm run build` in a local checkout. Supabase CLI configuration can be inspected with `supabase status` after installing the CLI and starting its local services. Do not link or push migrations until they have been reviewed.
