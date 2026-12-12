-- LOCAL-ONLY event-trigger rehearsal. Never run against a hosted Supabase URL.
-- Run only in the disposable docker-compose service defined in
-- docker-compose.security-rehearsal.yml. This script creates/drops event triggers.

\set ON_ERROR_STOP on

DO $guard$
BEGIN
  IF current_database() <> 'ethical_learner_rehearsal' THEN
    RAISE EXCEPTION 'Refusing to run outside ethical_learner_rehearsal (current DB: %)', current_database();
  END IF;
END
$guard$;

-- Clean only objects owned by this rehearsal in this disposable database.
DROP EVENT TRIGGER IF EXISTS rehearsal_rls_auto_enable;
DROP FUNCTION IF EXISTS public.rehearsal_rls_auto_enable();
DROP EVENT TRIGGER IF EXISTS rehearsal_rls_fail_closed;
DROP FUNCTION IF EXISTS public.rehearsal_rls_fail_closed();
DROP TABLE IF EXISTS public.rehearsal_fail_open_probe;
DROP TABLE IF EXISTS public.rehearsal_fail_closed_probe;

-- Match the observed production behavior: RLS-enable errors are caught and
-- logged, but are not re-raised. The custom GUC deterministically simulates
-- an ALTER TABLE failure without relying on platform-specific privileges.
CREATE FUNCTION public.rehearsal_rls_auto_enable()
RETURNS event_trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $fn$
DECLARE
  cmd record;
BEGIN
  FOR cmd IN SELECT * FROM pg_event_trigger_ddl_commands()
  LOOP
    IF cmd.command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
       AND cmd.object_type IN ('table', 'partitioned table')
       AND cmd.schema_name = 'public' THEN
      BEGIN
        IF current_setting('app.rehearsal_force_rls_failure', true) = 'on' THEN
          RAISE EXCEPTION 'simulated ALTER TABLE ENABLE ROW LEVEL SECURITY failure';
        END IF;
        EXECUTE format('ALTER TABLE IF EXISTS %I.%I ENABLE ROW LEVEL SECURITY',
                       cmd.schema_name, (SELECT c.relname FROM pg_class c WHERE c.oid = cmd.objid));
      EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE 'rehearsal trigger caught RLS-enable failure: %', SQLERRM;
      END;
    END IF;
  END LOOP;
END
$fn$;

CREATE EVENT TRIGGER rehearsal_rls_auto_enable
ON ddl_command_end
WHEN TAG IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
EXECUTE FUNCTION public.rehearsal_rls_auto_enable();

-- Probe A: failure is swallowed, so CREATE TABLE succeeds and RLS remains OFF.
SET app.rehearsal_force_rls_failure = 'on';
CREATE TABLE public.rehearsal_fail_open_probe (id integer PRIMARY KEY);
RESET app.rehearsal_force_rls_failure;

DO $assert_open$
DECLARE
  rls_enabled boolean;
BEGIN
  SELECT c.relrowsecurity INTO rls_enabled
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relname = 'rehearsal_fail_open_probe';
  IF rls_enabled IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Expected fail-open probe table to exist with RLS disabled; got %', rls_enabled;
  END IF;
  RAISE NOTICE 'PASS: swallowed trigger error allowed table creation with RLS disabled (fail-open reproduced).';
END
$assert_open$;

-- Probe B: fail-closed implementation. Any RLS-enable failure escapes the
-- event trigger; PostgreSQL must roll back the CREATE TABLE statement.
DROP EVENT TRIGGER rehearsal_rls_auto_enable;
DROP FUNCTION public.rehearsal_rls_auto_enable();

CREATE FUNCTION public.rehearsal_rls_fail_closed()
RETURNS event_trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $fn$
DECLARE
  cmd record;
  rel_name text;
BEGIN
  FOR cmd IN SELECT * FROM pg_event_trigger_ddl_commands()
  LOOP
    IF cmd.command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
       AND cmd.object_type IN ('table', 'partitioned table')
       AND cmd.schema_name = 'public' THEN
      SELECT c.relname INTO STRICT rel_name FROM pg_class c WHERE c.oid = cmd.objid;
      IF current_setting('app.rehearsal_force_rls_failure', true) = 'on' THEN
        RAISE EXCEPTION 'simulated fail-closed RLS-enable failure';
      END IF;
      EXECUTE format('ALTER TABLE %I.%I ENABLE ROW LEVEL SECURITY', cmd.schema_name, rel_name);
    END IF;
  END LOOP;
END
$fn$;

CREATE EVENT TRIGGER rehearsal_rls_fail_closed
ON ddl_command_end
WHEN TAG IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
EXECUTE FUNCTION public.rehearsal_rls_fail_closed();

SET app.rehearsal_force_rls_failure = 'on';
\set ON_ERROR_STOP off
CREATE TABLE public.rehearsal_fail_closed_probe (id integer PRIMARY KEY);
\set ON_ERROR_STOP on
RESET app.rehearsal_force_rls_failure;

DO $assert_closed$
DECLARE
  probe_exists boolean;
BEGIN
  SELECT EXISTS (
    SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'rehearsal_fail_closed_probe'
  ) INTO probe_exists;
  IF probe_exists THEN
    RAISE EXCEPTION 'Expected fail-closed probe CREATE TABLE to roll back, but table exists';
  END IF;
  RAISE NOTICE 'PASS: uncaught trigger error rolled back CREATE TABLE (fail-closed behavior reproduced).';
END
$assert_closed$;

-- Success path: with no simulated failure, trigger enables RLS.
CREATE TABLE public.rehearsal_success_probe (id integer PRIMARY KEY);
DO $assert_success$
DECLARE
  rls_enabled boolean;
BEGIN
  SELECT c.relrowsecurity INTO rls_enabled
  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relname = 'rehearsal_success_probe';
  IF rls_enabled IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Expected success probe table to have RLS enabled; got %', rls_enabled;
  END IF;
  RAISE NOTICE 'PASS: successful trigger path enabled RLS.';
END
$assert_success$;

-- End-state inventory for the operator.
SELECT n.nspname AS schema_name, c.relname AS table_name,
       c.relrowsecurity AS rls_enabled, c.relforcerowsecurity AS force_rls
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relname LIKE 'rehearsal_%'
ORDER BY c.relname;

-- Intentionally leave rehearsal objects in the ephemeral container so results
-- can be inspected. docker compose down removes the tmpfs database entirely.
