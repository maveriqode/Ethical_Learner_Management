-- Authorize staging Auth-user creation before calling the privileged Auth Admin API.
-- This prevents authenticated but unauthorized users from creating pending Auth identities.
CREATE OR REPLACE FUNCTION public.authorize_staging_user_creation(
  p_institution_id uuid,
  p_branch_id uuid,
  p_role public.app_role,
  p_target_email text
)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_actor_email text;
  v_email text := lower(btrim(coalesce(p_target_email,'')));
  v_super_admin boolean;
BEGIN
  IF v_actor IS NULL
     OR coalesce(auth.jwt()->>'iss','') NOT LIKE 'https://nqautevgnztparltgcup.supabase.co/%'
     OR p_institution_id IS NULL
     OR p_role NOT IN ('admin','admissions','finance','mentor','student')
     OR length(v_email) NOT BETWEEN 3 AND 254
     OR v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' THEN
    RETURN false;
  END IF;

  v_super_admin := app_private.actor_is_super_admin();
  IF NOT v_super_admin AND NOT app_private.actor_has_role(
    p_institution_id,NULL,ARRAY['admin']::public.app_role[]
  ) THEN RETURN false; END IF;
  IF p_role='admin' AND NOT v_super_admin THEN RETURN false; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.institutions i WHERE i.id=p_institution_id AND i.status='active'
  ) THEN RETURN false; END IF;
  IF p_role IN ('mentor','student') AND p_branch_id IS NULL THEN RETURN false; END IF;
  IF p_role='admin' AND p_branch_id IS NOT NULL THEN RETURN false; END IF;
  IF p_branch_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.branches b
    WHERE b.id=p_branch_id AND b.institution_id=p_institution_id AND b.status='active'
  ) THEN RETURN false; END IF;

  SELECT lower(u.email) INTO v_actor_email FROM auth.users u WHERE u.id=v_actor;
  IF v_actor_email IS NULL OR v_actor_email=v_email THEN RETURN false; END IF;
  IF EXISTS (SELECT 1 FROM auth.users u WHERE lower(u.email)=v_email) THEN RETURN false; END IF;
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.authorize_staging_user_creation(uuid,uuid,public.app_role,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.authorize_staging_user_creation(uuid,uuid,public.app_role,text) TO authenticated;
