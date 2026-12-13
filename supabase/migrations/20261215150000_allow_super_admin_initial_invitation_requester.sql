-- Permit the platform Super Admin to request the first Institution Admin
-- invitation without fabricating a tenant membership. Ordinary invitations
-- still require a real requester membership (and their RPC checks active role).
ALTER TABLE public.invitations
  DROP CONSTRAINT IF EXISTS invitations_requester_membership_fkey;

CREATE OR REPLACE FUNCTION app_private.guard_invitation_requester_membership()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, pg_temp
AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.institution_memberships im
    WHERE im.institution_id=NEW.institution_id AND im.user_id=NEW.requested_by
  ) THEN
    RETURN NEW;
  END IF;

  IF NEW.requested_role='admin' AND app_private.actor_is_super_admin() THEN
    RETURN NEW;
  END IF;

  RAISE EXCEPTION USING ERRCODE='23503',
    MESSAGE='invitation requester must be an institution member or platform super admin';
END;
$$;
REVOKE ALL ON FUNCTION app_private.guard_invitation_requester_membership() FROM PUBLIC,anon,authenticated;

DROP TRIGGER IF EXISTS invitations_guard_requester_membership ON public.invitations;
CREATE TRIGGER invitations_guard_requester_membership
BEFORE INSERT OR UPDATE OF institution_id,requested_by,requested_role ON public.invitations
FOR EACH ROW EXECUTE FUNCTION app_private.guard_invitation_requester_membership();
