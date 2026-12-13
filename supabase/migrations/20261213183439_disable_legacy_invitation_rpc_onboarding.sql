-- Mirror the hosted staging migration version recorded by the Supabase
-- migration API. These legacy invitation RPCs are intentionally disabled;
-- the later canonical migration repeats these revocations after all app
-- migrations to protect against any future function replacement.
REVOKE ALL ON FUNCTION public.request_invitation(uuid, uuid, uuid, text, public.app_role)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.record_invitation_delivery(uuid, uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.accept_invitation(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.accept_invitation_by_identity(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.get_invitation_context(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
