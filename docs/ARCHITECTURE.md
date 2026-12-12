# Architecture

## System boundary

The Management OS is an independent application. It has its own frontend, Supabase project, auth configuration, database, and storage. It must not call into, share credentials with, or modify the Ethical Learner public website or its admin panel.

## Phase 0 structure

- `src/`: browser application and public Supabase client.
- `src/components/ui/`: shadcn/ui components as they are added.
- `src/features/`: domain modules added in later phases.
- `src/lib/`: shared browser-safe utilities and Supabase client.
- `supabase/migrations/`: ordered, reviewed SQL migrations.
- `docs/`: architecture and security decisions.

## Planned application boundaries

The browser uses React + TypeScript + Vite and may hold only the public Supabase URL and anon/publishable key. Supabase Auth establishes identity. PostgreSQL RLS enforces data access for every client query. Trusted role changes and privileged workflows belong in reviewed server-side functions and database controls; browser state is not authorization.

Planned roles: `super_admin`, `admin`, `admissions`, `finance`, `mentor`, `student`. Define the capability matrix and data scope before creating role policies. Use a protected role table or controlled claims, and prevent users from changing their own roles.

## Data domains to design

Admissions and applications; learner profiles and enrollment; finance records and payments; mentor assignments and progress; staff administration; audit events; controlled file storage. Each domain needs a data owner, retention rules, access matrix, and RLS review before production data is introduced.

## Delivery phases after Phase 0

1. Confirm workflows, data classification, role capability matrix, and threat model.
2. Design schema and migrations with least-privilege RLS and auditability.
3. Implement authentication, invitations, secure provisioning, and authorization tests.
4. Implement admissions, learner, finance, and mentoring workflows incrementally.
5. Add operational controls, backups, monitoring, accessibility, and release review.

No deployment, schema policy, or production data is part of Phase 0.
