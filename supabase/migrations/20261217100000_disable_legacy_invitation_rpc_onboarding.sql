-- Staff and learner onboarding is direct Login ID + temporary password only.
-- The old invitation UI and Edge Function handlers already return HTTP 410;
-- remove the underlying authenticated RPC path as a defense-in-depth boundary.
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

-- Keep public.revoke_invitation available to authorized administrators for
-- cleanup of historical invitations; it cannot create or activate membership.
