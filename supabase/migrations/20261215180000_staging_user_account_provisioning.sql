-- Staging-only account provisioning for the client walkthrough.
-- The JWT issuer check is deliberately pinned to the staging Supabase project.
-- This workflow bypasses email delivery only in staging and must never be enabled in production.

CREATE OR REPLACE FUNCTION public.provision_staging_user(
  p_user_id uuid,
  p_institution_id uuid,
  p_branch_id uuid,
  p_role public.app_role,
  p_display_name text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_is_super_admin boolean;
  v_membership_id uuid;
  v_assignment_id uuid;
  v_login_id text;
  v_now timestamptz := statement_timestamp();
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='28000', MESSAGE='authenticated actor required';
  END IF;

  IF coalesce(auth.jwt()->>'iss','') NOT LIKE 'https://nqautevgnztparltgcup.supabase.co/%' THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='staging-only workflow';
  END IF;

  IF p_user_id IS NULL OR p_institution_id IS NULL
     OR p_role NOT IN ('admin','admissions','finance','mentor','student')
     OR length(btrim(coalesce(p_display_name,''))) NOT BETWEEN 2 AND 120 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='invalid provisioning request';
  END IF;

  v_is_super_admin := app_private.actor_is_super_admin();
  IF NOT v_is_super_admin AND NOT app_private.actor_has_role(
    p_institution_id, NULL, ARRAY['admin']::public.app_role[]
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='not authorized for this institution';
  END IF;

  IF p_role='admin' AND NOT v_is_super_admin THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='only platform administrators can provision institution admins';
  END IF;

  IF p_user_id=v_actor THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='self provisioning is not permitted';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.institutions i WHERE i.id=p_institution_id AND i.status='active') THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='institution is unavailable';
  END IF;

  IF p_role IN ('mentor','student') AND p_branch_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='mentor and student accounts require a branch';
  END IF;

  IF p_branch_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.branches b
    WHERE b.id=p_branch_id AND b.institution_id=p_institution_id AND b.status='active'
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='branch is not active in this institution';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id=p_user_id AND u.email_confirmed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='staging account identity is unavailable';
  END IF;

  IF EXISTS (SELECT 1 FROM public.institution_memberships im
    WHERE im.institution_id=p_institution_id AND im.user_id=p_user_id) THEN
    RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='account already belongs to this institution';
  END IF;

  INSERT INTO public.user_profiles(user_id,display_name)
  VALUES(p_user_id,btrim(p_display_name))
  ON CONFLICT(user_id) DO UPDATE SET display_name=excluded.display_name,updated_at=v_now;

  INSERT INTO public.institution_memberships(institution_id,user_id,status,activated_at)
  VALUES(p_institution_id,p_user_id,'active',v_now)
  RETURNING id INTO v_membership_id;

  IF p_branch_id IS NOT NULL THEN
    INSERT INTO public.branch_memberships(
      institution_id,branch_id,institution_membership_id,user_id,status,activated_at
    ) VALUES(p_institution_id,p_branch_id,v_membership_id,p_user_id,'active',v_now);
  END IF;

  INSERT INTO public.role_assignments(
    user_id,role,scope_type,institution_id,branch_id,institution_membership_id,
    status,starts_at,assigned_by
  ) VALUES(
    p_user_id,p_role,CASE WHEN p_branch_id IS NULL THEN 'institution' ELSE 'branch' END,
    p_institution_id,p_branch_id,v_membership_id,'active',v_now,v_actor
  ) RETURNING id INTO v_assignment_id;

  SELECT l.login_id INTO v_login_id
  FROM app_private.user_login_ids l WHERE l.user_id=p_user_id;

  INSERT INTO public.audit_events(
    institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code
  ) VALUES(
    p_institution_id,p_branch_id,v_actor,'staging.user_provisioned','role_assignment',
    v_assignment_id,gen_random_uuid(),'accepted','staging_email_verification_bypassed'
  );

  RETURN jsonb_build_object(
    'status','created','membershipId',v_membership_id,
    'roleAssignmentId',v_assignment_id,'loginId',v_login_id
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.list_managed_user_accounts(p_institution_id uuid)
RETURNS TABLE(
  user_id uuid,
  display_name text,
  login_id text,
  role public.app_role,
  scope_type text,
  branch_id uuid,
  role_status text,
  membership_status text,
  created_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='28000', MESSAGE='authenticated actor required';
  END IF;
  IF NOT app_private.actor_is_super_admin()
     AND NOT app_private.actor_has_role(p_institution_id,NULL,ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='not authorized for this institution';
  END IF;
  RETURN QUERY
  SELECT ra.user_id,up.display_name,l.login_id,ra.role,ra.scope_type,ra.branch_id,
         ra.status,im.status,ra.created_at
  FROM public.role_assignments ra
  JOIN public.institution_memberships im
    ON im.id=ra.institution_membership_id AND im.institution_id=ra.institution_id AND im.user_id=ra.user_id
  LEFT JOIN public.user_profiles up ON up.user_id=ra.user_id
  LEFT JOIN app_private.user_login_ids l ON l.user_id=ra.user_id
  WHERE ra.institution_id=p_institution_id
  ORDER BY ra.created_at DESC
  LIMIT 250;
END;
$$;

CREATE OR REPLACE FUNCTION public.can_reset_staging_user_password(
  p_institution_id uuid,
  p_target_user_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE
  v_super_admin boolean;
BEGIN
  IF auth.uid() IS NULL OR p_target_user_id IS NULL OR p_target_user_id=auth.uid()
     OR coalesce(auth.jwt()->>'iss','') NOT LIKE 'https://nqautevgnztparltgcup.supabase.co/%' THEN
    RETURN false;
  END IF;
  v_super_admin := app_private.actor_is_super_admin();
  IF NOT v_super_admin AND NOT app_private.actor_has_role(
    p_institution_id,NULL,ARRAY['admin']::public.app_role[]
  ) THEN RETURN false; END IF;
  RETURN EXISTS(
    SELECT 1 FROM public.role_assignments ra
    JOIN public.institution_memberships im
      ON im.id=ra.institution_membership_id AND im.institution_id=ra.institution_id AND im.user_id=ra.user_id
    WHERE ra.institution_id=p_institution_id AND ra.user_id=p_target_user_id
      AND im.status='active' AND ra.status='active'
      AND (v_super_admin OR ra.role<>'admin')
      AND ra.role<>'super_admin'
  );
END;
$$;

REVOKE ALL ON FUNCTION public.provision_staging_user(uuid,uuid,uuid,public.app_role,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.list_managed_user_accounts(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.can_reset_staging_user_password(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.provision_staging_user(uuid,uuid,uuid,public.app_role,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_managed_user_accounts(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_reset_staging_user_password(uuid,uuid) TO authenticated;
