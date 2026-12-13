-- Allow the platform Super Admin to create the tenant and its first branch
-- without requiring an existing tenant administrator account. Admin onboarding
-- is deliberately a separate, identity-verified workflow.
CREATE OR REPLACE FUNCTION public.provision_institution_with_admin(
  p_slug text,
  p_display_name text,
  p_timezone text,
  p_initial_branch_slug text,
  p_initial_branch_name text,
  p_initial_admin_email text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_institution_id uuid;
  v_branch_id uuid;
BEGIN
  IF v_actor IS NULL OR NOT app_private.actor_is_super_admin() THEN
    RAISE EXCEPTION 'platform_super_admin_required' USING ERRCODE='42501';
  END IF;

  IF p_timezone IS NULL OR NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name = p_timezone
  ) THEN
    RAISE EXCEPTION 'institution_timezone_invalid' USING ERRCODE='22023';
  END IF;

  IF p_slug IS NULL OR length(btrim(p_slug)) NOT BETWEEN 2 AND 63
     OR lower(btrim(p_slug)) !~ '^[a-z0-9][a-z0-9-]{1,62}$' THEN
    RAISE EXCEPTION 'institution_slug_invalid' USING ERRCODE='22023';
  END IF;
  IF p_display_name IS NULL OR length(btrim(p_display_name)) NOT BETWEEN 2 AND 160 THEN
    RAISE EXCEPTION 'institution_name_invalid' USING ERRCODE='22023';
  END IF;
  IF p_initial_branch_slug IS NULL OR length(btrim(p_initial_branch_slug)) NOT BETWEEN 2 AND 63
     OR lower(btrim(p_initial_branch_slug)) !~ '^[a-z0-9][a-z0-9-]{1,62}$' THEN
    RAISE EXCEPTION 'initial_branch_slug_invalid' USING ERRCODE='22023';
  END IF;
  IF p_initial_branch_name IS NULL OR length(btrim(p_initial_branch_name)) NOT BETWEEN 2 AND 160 THEN
    RAISE EXCEPTION 'initial_branch_name_invalid' USING ERRCODE='22023';
  END IF;

  INSERT INTO public.institutions(slug, display_name, timezone)
  VALUES (lower(btrim(p_slug)), btrim(p_display_name), p_timezone)
  RETURNING id INTO v_institution_id;

  INSERT INTO public.branches(institution_id, slug, display_name, timezone)
  VALUES (v_institution_id, lower(btrim(p_initial_branch_slug)), btrim(p_initial_branch_name), p_timezone)
  RETURNING id INTO v_branch_id;

  INSERT INTO public.audit_events(institution_id, actor_user_id, action, entity_type, entity_id, request_id, outcome)
  VALUES (v_institution_id, v_actor, 'platform.institution.created', 'institution', v_institution_id, gen_random_uuid(), 'accepted');

  INSERT INTO public.audit_events(institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome)
  VALUES (v_institution_id, v_branch_id, v_actor, 'platform.branch.created', 'branch', v_branch_id, gen_random_uuid(), 'accepted');

  INSERT INTO public.provisioning_events(institution_id, branch_id, actor_user_id, event_type)
  VALUES
    (v_institution_id, NULL, v_actor, 'institution_created'),
    (v_institution_id, v_branch_id, v_actor, 'branch_created');

  RETURN jsonb_build_object(
    'institutionId', v_institution_id,
    'branchId', v_branch_id,
    'initialAdminUserId', NULL,
    'adminAssignmentRequired', true
  );
END;
$function$;

COMMENT ON FUNCTION public.provision_institution_with_admin(text,text,text,text,text,text)
IS 'Creates an institution and its first branch for an authenticated platform Super Admin. Tenant administrator onboarding is a separate identity-verified workflow.';
