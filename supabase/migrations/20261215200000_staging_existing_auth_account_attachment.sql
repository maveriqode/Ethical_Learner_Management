-- Securely resolve and attach an existing, email-confirmed Auth identity.
-- Staging only; Super Admin only; never modifies Auth credentials.
CREATE OR REPLACE FUNCTION public.find_staging_auth_user_by_email(p_target_email text)
RETURNS uuid
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_email text := lower(btrim(coalesce(p_target_email,'')));
  v_user_id uuid;
BEGIN
  IF v_actor IS NULL
     OR coalesce(auth.jwt()->>'iss','') NOT LIKE 'https://nqautevgnztparltgcup.supabase.co/%'
     OR NOT app_private.actor_is_super_admin()
     OR length(v_email) NOT BETWEEN 3 AND 254
     OR v_email !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'
     OR lower(coalesce((SELECT u.email FROM auth.users u WHERE u.id=v_actor),''))=v_email THEN
    RETURN NULL;
  END IF;
  SELECT u.id INTO v_user_id FROM auth.users u
  WHERE lower(u.email)=v_email AND u.email_confirmed_at IS NOT NULL
  LIMIT 1;
  RETURN v_user_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.authorize_staging_user_attachment(
  p_user_id uuid,p_institution_id uuid,p_branch_id uuid,p_role public.app_role,p_target_email text
)
RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_target_email text := lower(btrim(coalesce(p_target_email,'')));
BEGIN
  IF v_actor IS NULL
     OR coalesce(auth.jwt()->>'iss','') NOT LIKE 'https://nqautevgnztparltgcup.supabase.co/%'
     OR p_user_id IS NULL OR p_institution_id IS NULL
     OR p_role NOT IN ('admin','admissions','finance','mentor','student')
     OR length(v_target_email) NOT BETWEEN 3 AND 254
     OR v_target_email !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'
     OR p_user_id=v_actor THEN
    RETURN false;
  END IF;
  IF NOT app_private.actor_is_super_admin() THEN RETURN false; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.institutions i WHERE i.id=p_institution_id AND i.status='active') THEN RETURN false; END IF;
  IF p_role IN ('mentor','student') AND p_branch_id IS NULL THEN RETURN false; END IF;
  IF p_role='admin' AND p_branch_id IS NOT NULL THEN RETURN false; END IF;
  IF p_branch_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.branches b WHERE b.id=p_branch_id AND b.institution_id=p_institution_id AND b.status='active'
  ) THEN RETURN false; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM auth.users u WHERE u.id=p_user_id AND u.email_confirmed_at IS NOT NULL AND lower(u.email)=v_target_email
  ) THEN RETURN false; END IF;
  IF EXISTS (SELECT 1 FROM public.institution_memberships im WHERE im.institution_id=p_institution_id AND im.user_id=p_user_id) THEN RETURN false; END IF;
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.find_staging_auth_user_by_email(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.find_staging_auth_user_by_email(text) TO authenticated;
REVOKE ALL ON FUNCTION public.authorize_staging_user_attachment(uuid,uuid,uuid,public.app_role,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.authorize_staging_user_attachment(uuid,uuid,uuid,public.app_role,text) TO authenticated;
