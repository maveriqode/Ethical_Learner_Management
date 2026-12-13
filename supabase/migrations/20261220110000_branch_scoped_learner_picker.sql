-- Least-privilege learner picker for finance and operational forms.
-- Returns only the fields required to select a learner; authorization remains branch-scoped.

CREATE OR REPLACE FUNCTION public.list_branch_learner_options(
  p_institution_id uuid,
  p_branch_id uuid
)
RETURNS TABLE (
  student_profile_id uuid,
  display_name text,
  status text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;

  IF NOT app_private.actor_has_role(
    p_institution_id,
    p_branch_id,
    ARRAY['admin', 'admissions', 'finance']::public.app_role[]
  ) THEN
    RAISE EXCEPTION 'learner_directory_scope_required' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT sp.id, sp.display_name, sp.status
  FROM public.student_profiles AS sp
  WHERE sp.institution_id = p_institution_id
    AND sp.branch_id = p_branch_id
  ORDER BY sp.display_name, sp.id;
END;
$$;

REVOKE ALL ON FUNCTION public.list_branch_learner_options(uuid, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.list_branch_learner_options(uuid, uuid)
  TO authenticated;
