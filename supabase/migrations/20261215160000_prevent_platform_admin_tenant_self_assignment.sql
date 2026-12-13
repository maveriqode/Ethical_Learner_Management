CREATE OR REPLACE FUNCTION app_private.guard_invitation_requester_membership()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
BEGIN
  IF NEW.requested_role='admin' AND app_private.actor_is_super_admin() THEN
    IF EXISTS (
      SELECT 1 FROM auth.users actor
      WHERE actor.id=NEW.requested_by AND lower(actor.email)=NEW.target_email
    ) OR EXISTS (
      SELECT 1
      FROM auth.users target
      JOIN public.role_assignments ra ON ra.user_id=target.id
      WHERE lower(target.email)=NEW.target_email
        AND ra.role='super_admin' AND ra.scope_type='platform'
        AND ra.status='active' AND ra.starts_at<=statement_timestamp()
        AND (ra.ends_at IS NULL OR ra.ends_at>statement_timestamp())
    ) THEN
      RAISE EXCEPTION USING ERRCODE='42501',
        MESSAGE='platform_super_admin_cannot_be_initial_tenant_admin';
    END IF;
    RETURN NEW;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.institution_memberships im
    WHERE im.institution_id=NEW.institution_id AND im.user_id=NEW.requested_by
  ) THEN
    RETURN NEW;
  END IF;

  RAISE EXCEPTION USING ERRCODE='23503',
    MESSAGE='invitation requester must be an institution member or platform super admin';
END;
$$;
