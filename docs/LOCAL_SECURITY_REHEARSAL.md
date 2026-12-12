# Local-only PostgreSQL security rehearsal

**Cost:** Uses a local Docker image and local CPU/RAM/disk only. It does not create a Supabase development branch, change the hosted project, or require a paid plan.

**Scope:** Reproduce the event-trigger failure mode observed in the hosted database, prove the difference between swallowed and propagated trigger errors, and record the success path. This is a controlled fixture, not a copy of the full Supabase platform.

## Safety boundary

- Run only the disposable service in `docker-compose.security-rehearsal.yml`.
- The container binds to loopback only (`127.0.0.1:55432`) and stores data in tmpfs.
- The SQL script refuses to run unless the database is named `ethical_learner_rehearsal`.
- Never substitute a hosted Supabase connection string, project URL, or production credentials.
- This fixture creates event triggers and test tables. It is not a production migration.
- Stop and remove the disposable database with the final command below.

## What the rehearsal proves

1. **Fail-open reproduction:** an event-trigger handler catches an RLS-enable failure and does not re-raise it. PostgreSQL therefore allows the table DDL to complete; the test asserts the new table has RLS disabled.
2. **Fail-closed control:** a second event-trigger handler propagates the failure. PostgreSQL rolls back the table-creation statement; the test asserts that the table does not exist.
3. **Success path:** when no failure is injected, the trigger enables RLS and the catalog assertion verifies `pg_class.relrowsecurity = true`.

The deterministic failure is injected through a session-local custom setting. This avoids depending on fragile permission tricks while exercising PostgreSQL's event-trigger exception/transaction behavior.

## Run on Windows PowerShell

From the repository root:

```powershell
docker compose -f docker-compose.security-rehearsal.yml up -d --wait
docker exec -i ethical-learner-security-rehearsal psql -U postgres -d ethical_learner_rehearsal -v ON_ERROR_STOP=1 < .\supabase\tests\event_trigger_security_rehearsal.sql
docker compose -f docker-compose.security-rehearsal.yml down
```

If PowerShell input redirection does not pass the file as expected, use:

```powershell
Get-Content .\supabase\tests\event_trigger_security_rehearsal.sql -Raw | docker exec -i ethical-learner-security-rehearsal psql -U postgres -d ethical_learner_rehearsal -v ON_ERROR_STOP=1
```

## Expected result

The SQL output must include all three notices:

- `PASS: swallowed trigger error allowed table creation with RLS disabled (fail-open reproduced).`
- `PASS: uncaught trigger error rolled back CREATE TABLE (fail-closed behavior reproduced).`
- `PASS: successful trigger path enabled RLS.`

The command must exit with code 0. If any assertion fails, preserve the container output and stop; do not modify the hosted trigger as a workaround.

## What this does not prove

- It does not prove whether PostgREST exposes or permits RPC invocation of the hosted event-trigger function. Dashboard currently reports zero exposed public functions; the production HTTP route remains untested.
- It does not prove the exact behavior of Supabase's hosted migration role, service roles, platform hooks, or managed schemas.
- It does not resolve the generic Security Advisor warning or authorize changes to the hosted function ACL.
- It is not yet a full RLS tenant-isolation test suite. That will be added alongside the first approved schema slice, using explicit anon/authenticated test identities and positive/negative tenant/branch/mentor/student cases.
- It does not authorize any production migration. Legal and business sign-offs in `PHASE_1B_READINESS.md` remain mandatory.

## Decision rule

If the fail-open reproduction passes, do not rely on the existing trigger as the only RLS control. Each application migration must explicitly enable RLS on every exposed table, define reviewed policies, apply least-privilege grants, and finish with catalog assertions that fail if any public application table lacks RLS. A future hosted trigger change requires a separate review, rollback plan, and owner approval.
