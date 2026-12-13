-- Phase 1T: audited institution provisioning and lifecycle controls for platform super-admins.
-- The initial institution administrator must already have a confirmed Auth account.

CREATE FUNCTION public.provision_institution_with_admin(
  p_slug text,
  p_display_name text,
  p_timezone text,
  p_initial_branch_slug text,
  p_initial_branch_name text,
  p_initial_admin_email text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_actor uuid:=auth.uid();
  v_admin_email text:=lower(btrim(p_initial_admin_email));
  v_admin_user_id uuid;
  v_institution_id uuid;
  v_branch_id uuid;
  v_membership_id uuid;
BEGIN
  IF v_actor IS NULL OR NOT app_private.actor_is_super_admin() THEN
    RAISE EXCEPTION 'platform_super_admin_required' USING ERRCODE='42501';
  END IF;
  IF p_timezone IS NULL OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name=p_timezone) THEN
    RAISE EXCEPTION 'institution_timezone_invalid' USING ERRCODE='22023';
  END IF;
  IF v_admin_email IS NULL OR length(v_admin_email) NOT BETWEEN 3 AND 254 THEN
    RAISE EXCEPTION 'initial_admin_email_invalid' USING ERRCODE='22023';
  END IF;
  SELECT u.id INTO v_admin_user_id
  FROM auth.users u
  WHERE lower(u.email)=v_admin_email AND u.email_confirmed_at IS NOT NULL
  FOR SHARE;
  IF v_admin_user_id IS NULL THEN
    RAISE EXCEPTION 'initial_admin_must_have_confirmed_account' USING ERRCODE='22023';
  END IF;
  IF v_admin_user_id=v_actor THEN
    RAISE EXCEPTION 'platform_super_admin_cannot_be_initial_tenant_admin' USING ERRCODE='42501';
  END IF;

  INSERT INTO public.institutions(slug,display_name,timezone)
  VALUES(lower(btrim(p_slug)),btrim(p_display_name),p_timezone)
  RETURNING id INTO v_institution_id;

  INSERT INTO public.branches(institution_id,slug,display_name,timezone)
  VALUES(v_institution_id,lower(btrim(p_initial_branch_slug)),btrim(p_initial_branch_name),p_timezone)
  RETURNING id INTO v_branch_id;

  INSERT INTO public.institution_memberships(institution_id,user_id,status,activated_at)
  VALUES(v_institution_id,v_admin_user_id,'active',statement_timestamp())
  RETURNING id INTO v_membership_id;

  INSERT INTO public.branch_memberships(institution_id,branch_id,institution_membership_id,user_id,status,activated_at)
  VALUES(v_institution_id,v_branch_id,v_membership_id,v_admin_user_id,'active',statement_timestamp());

  INSERT INTO public.role_assignments(user_id,role,scope_type,institution_id,institution_membership_id,status,starts_at,assigned_by)
  VALUES(v_admin_user_id,'admin','institution',v_institution_id,v_membership_id,'active',statement_timestamp(),v_actor);

  INSERT INTO public.audit_events(institution_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_institution_id,v_actor,'platform.institution.created','institution',v_institution_id,gen_random_uuid(),'accepted');
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_institution_id,v_branch_id,v_actor,'platform.branch.created','branch',v_branch_id,gen_random_uuid(),'accepted');
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_institution_id,v_branch_id,v_actor,'platform.initial_admin.assigned','institution_membership',v_membership_id,gen_random_uuid(),'accepted');

  RETURN jsonb_build_object(
    'institutionId',v_institution_id,
    'branchId',v_branch_id,
    'initialAdminUserId',v_admin_user_id,
    'institutionMembershipId',v_membership_id
  );
END;
$$;

CREATE FUNCTION public.create_institution_branch(
  p_institution_id uuid,p_slug text,p_display_name text,p_timezone text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_institution public.institutions%ROWTYPE;
  v_branch_id uuid;
  v_timezone text;
BEGIN
  IF auth.uid() IS NULL OR NOT app_private.actor_is_super_admin() THEN
    RAISE EXCEPTION 'platform_super_admin_required' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_institution FROM public.institutions WHERE id=p_institution_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'institution_not_found' USING ERRCODE='P0002'; END IF;
  IF v_institution.status<>'active' THEN RAISE EXCEPTION 'institution_not_active' USING ERRCODE='55000'; END IF;
  v_timezone:=COALESCE(p_timezone,v_institution.timezone);
  IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name=v_timezone) THEN
    RAISE EXCEPTION 'branch_timezone_invalid' USING ERRCODE='22023';
  END IF;
  INSERT INTO public.branches(institution_id,slug,display_name,timezone)
  VALUES(p_institution_id,lower(btrim(p_slug)),btrim(p_display_name),v_timezone)
  RETURNING id INTO v_branch_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(p_institution_id,v_branch_id,auth.uid(),'platform.branch.created','branch',v_branch_id,gen_random_uuid(),'accepted');
  RETURN v_branch_id;
END;
$$;

CREATE FUNCTION public.set_institution_status(p_institution_id uuid,p_status text,p_reason_code text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_institution public.institutions%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT app_private.actor_is_super_admin() THEN
    RAISE EXCEPTION 'platform_super_admin_required' USING ERRCODE='42501';
  END IF;
  IF p_status NOT IN ('active','suspended','closed') OR p_status IS NULL THEN
    RAISE EXCEPTION 'institution_status_invalid' USING ERRCODE='22023';
  END IF;
  IF p_status<>'active' AND (p_reason_code IS NULL OR p_reason_code !~ '^[a-z0-9_]{1,64}$') THEN
    RAISE EXCEPTION 'institution_status_reason_required' USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_institution FROM public.institutions WHERE id=p_institution_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'institution_not_found' USING ERRCODE='P0002'; END IF;
  IF v_institution.status='closed' AND p_status<>'closed' THEN
    RAISE EXCEPTION 'closed_institution_is_terminal' USING ERRCODE='55000';
  END IF;
  IF v_institution.status=p_status THEN RETURN p_status; END IF;
  UPDATE public.institutions SET status=p_status,updated_at=statement_timestamp() WHERE id=p_institution_id;
  INSERT INTO public.audit_events(institution_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
  VALUES(p_institution_id,auth.uid(),'platform.institution.'||p_status,'institution',p_institution_id,gen_random_uuid(),'accepted',p_reason_code);
  RETURN p_status;
END;
$$;

CREATE FUNCTION public.set_branch_status(p_branch_id uuid,p_status text,p_reason_code text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_branch public.branches%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT app_private.actor_is_super_admin() THEN
    RAISE EXCEPTION 'platform_super_admin_required' USING ERRCODE='42501';
  END IF;
  IF p_status NOT IN ('active','suspended','closed') OR p_status IS NULL THEN
    RAISE EXCEPTION 'branch_status_invalid' USING ERRCODE='22023';
  END IF;
  IF p_status<>'active' AND (p_reason_code IS NULL OR p_reason_code !~ '^[a-z0-9_]{1,64}$') THEN
    RAISE EXCEPTION 'branch_status_reason_required' USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_branch FROM public.branches WHERE id=p_branch_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'branch_not_found' USING ERRCODE='P0002'; END IF;
  IF v_branch.status='closed' AND p_status<>'closed' THEN
    RAISE EXCEPTION 'closed_branch_is_terminal' USING ERRCODE='55000';
  END IF;
  IF p_status='active' AND NOT EXISTS(SELECT 1 FROM public.institutions WHERE id=v_branch.institution_id AND status='active') THEN
    RAISE EXCEPTION 'institution_not_active' USING ERRCODE='55000';
  END IF;
  IF v_branch.status=p_status THEN RETURN p_status; END IF;
  UPDATE public.branches SET status=p_status,updated_at=statement_timestamp() WHERE id=p_branch_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
  VALUES(v_branch.institution_id,p_branch_id,auth.uid(),'platform.branch.'||p_status,'branch',p_branch_id,gen_random_uuid(),'accepted',p_reason_code);
  RETURN p_status;
END;
$$;

REVOKE ALL ON FUNCTION public.provision_institution_with_admin(text,text,text,text,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.create_institution_branch(uuid,text,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.set_institution_status(uuid,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.set_branch_status(uuid,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.provision_institution_with_admin(text,text,text,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_institution_branch(uuid,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_institution_status(uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_branch_status(uuid,text,text) TO authenticated;

REVOKE INSERT,UPDATE,DELETE ON public.institutions,public.branches FROM PUBLIC,anon,authenticated;
