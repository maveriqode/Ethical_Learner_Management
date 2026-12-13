-- Keep the project-level RLS event trigger operational while preventing
-- direct invocation through the exposed PostgREST RPC surface.
-- Event-trigger execution is performed by PostgreSQL's event-trigger mechanism;
-- the trigger owner retains the privileges required to manage the function.
REVOKE EXECUTE ON FUNCTION public.rls_auto_enable() FROM PUBLIC, anon, authenticated;
