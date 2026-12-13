-- Keep the project-level RLS event trigger operational while preventing
-- direct invocation through the exposed PostgREST RPC surface.
-- Some local migration-test databases do not provision this hosted-project
-- event-trigger function; in that case there is nothing to revoke locally.
DO $$
BEGIN
  IF to_regprocedure('public.rls_auto_enable()') IS NOT NULL THEN
    EXECUTE 'REVOKE EXECUTE ON FUNCTION public.rls_auto_enable() FROM PUBLIC, anon, authenticated';
  END IF;
END
$$;
