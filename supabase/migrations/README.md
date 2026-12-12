# Supabase migrations

Add ordered SQL migrations here (for example, `20261212000000_initial_schema.sql`). Review every migration before applying it to any environment. Phase 1B work is local-only until a separate release approval.

The Tenant & Security Foundation migration is a proposed, local-testable schema slice. It creates its own application objects and is not permission to apply it to the hosted project. Do not expose tables or buckets until roles, row scopes, and least-privilege policies are reviewed. Keep secrets out of migration files.
