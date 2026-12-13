-- Phase 1P: platform super-administrator read access to the institution directory.

CREATE FUNCTION app_private.actor_is_super_admin()
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.role_assignments ra
    WHERE ra.user_id=(SELECT auth.uid())
      AND ra.role='super_admin'
      AND ra.scope_type='platform'
      AND ra.institution_id IS NULL
      AND ra.branch_id IS NULL
      AND ra.institution_membership_id IS NULL
      AND ra.status='active'
      AND ra.starts_at<=statement_timestamp()
      AND (ra.ends_at IS NULL OR ra.ends_at>statement_timestamp())
  );
$$;
REVOKE ALL ON FUNCTION app_private.actor_is_super_admin() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION app_private.actor_is_super_admin() TO authenticated;

DROP POLICY IF EXISTS institutions_platform_read ON public.institutions;
CREATE POLICY institutions_platform_read ON public.institutions FOR SELECT TO authenticated
USING (app_private.actor_is_super_admin());

DROP POLICY IF EXISTS branches_platform_read ON public.branches;
CREATE POLICY branches_platform_read ON public.branches FOR SELECT TO authenticated
USING (app_private.actor_is_super_admin());
