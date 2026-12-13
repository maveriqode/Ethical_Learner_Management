-- Bind student live-class results to the exact profile selected by the portal.
-- This prevents a user with multiple institutional profiles from seeing mixed batches.

DROP FUNCTION IF EXISTS public.get_my_live_classes();

CREATE OR REPLACE FUNCTION public.get_my_live_classes(p_student_profile_id uuid)
RETURNS TABLE (
  id uuid,
  title text,
  provider text,
  starts_at timestamptz,
  ends_at timestamptz,
  status text,
  join_url text,
  batch_code text,
  batch_name text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
BEGIN
  IF v_actor IS NULL OR p_student_profile_id IS NULL THEN
    RAISE EXCEPTION 'authenticated_student_profile_required' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT DISTINCT
    lcs.id, lcs.title, lcs.provider, lcs.starts_at, lcs.ends_at, lcs.status,
    CASE WHEN lcs.join_url ~* '^https://' THEN lcs.join_url ELSE NULL END,
    b.code, b.display_name
  FROM public.student_profiles sp
  JOIN public.institution_memberships im
    ON im.institution_id = sp.institution_id
   AND im.user_id = v_actor
   AND im.status = 'active'
  JOIN public.enrollments e
    ON e.student_profile_id = sp.id
   AND e.institution_id = sp.institution_id
   AND e.branch_id = sp.branch_id
  JOIN public.batches b
    ON b.id = e.batch_id
   AND b.institution_id = e.institution_id
   AND b.branch_id = e.branch_id
  JOIN public.live_class_sessions lcs
    ON lcs.batch_id = b.id
   AND lcs.institution_id = b.institution_id
   AND lcs.branch_id = b.branch_id
  WHERE sp.id = p_student_profile_id
    AND sp.user_id = v_actor
    AND sp.status = 'active'
    AND app_private.actor_has_role(sp.institution_id,sp.branch_id,ARRAY['student']::public.app_role[])
    AND e.status = 'active'
    AND e.starts_at <= lcs.starts_at
    AND (e.ends_at IS NULL OR e.ends_at > lcs.starts_at)
    AND lcs.status IN ('scheduled','live')
    AND lcs.ends_at >= statement_timestamp()
  ORDER BY lcs.starts_at ASC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_live_classes(uuid) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_my_live_classes(uuid) TO authenticated;
