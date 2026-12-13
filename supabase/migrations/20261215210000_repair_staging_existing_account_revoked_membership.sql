-- Staging-only retry repair for a verified Auth identity with a revoked, role-less membership.
CREATE OR REPLACE FUNCTION public.authorize_staging_user_attachment(
 p_user_id uuid,p_institution_id uuid,p_branch_id uuid,p_role public.app_role,p_target_email text
) RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path=pg_catalog,app_private,public,auth,pg_temp AS $$
DECLARE v_actor uuid:=auth.uid(); v_email text:=lower(btrim(coalesce(p_target_email,'')));
BEGIN
 IF v_actor IS NULL OR coalesce(auth.jwt()->>'iss','') NOT LIKE 'https://nqautevgnztparltgcup.supabase.co/%'
 OR p_user_id IS NULL OR p_institution_id IS NULL OR p_role NOT IN ('admin','admissions','finance','mentor','student')
 OR length(v_email) NOT BETWEEN 3 AND 254 OR v_email !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'
 OR p_user_id=v_actor OR NOT app_private.actor_is_super_admin() THEN RETURN false; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institutions i WHERE i.id=p_institution_id AND i.status='active') THEN RETURN false; END IF;
 IF p_role IN ('mentor','student') AND p_branch_id IS NULL THEN RETURN false; END IF;
 IF p_role='admin' AND p_branch_id IS NOT NULL THEN RETURN false; END IF;
 IF p_branch_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.branches b WHERE b.id=p_branch_id AND b.institution_id=p_institution_id AND b.status='active') THEN RETURN false; END IF;
 IF NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=p_user_id AND u.email_confirmed_at IS NOT NULL AND lower(u.email)=v_email) THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM public.institution_memberships im WHERE im.institution_id=p_institution_id AND im.user_id=p_user_id AND im.status='active') THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM public.role_assignments ra WHERE ra.user_id=p_user_id AND ra.status='active') THEN RETURN false; END IF;
 RETURN true;
END; $$;

CREATE OR REPLACE FUNCTION public.provision_staging_user(
 p_user_id uuid,p_institution_id uuid,p_branch_id uuid,p_role public.app_role,p_display_name text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'pg_catalog','app_private','public','auth','pg_temp' AS $$
DECLARE
 v_actor uuid:=auth.uid(); v_is_super_admin boolean; v_membership_id uuid; v_assignment_id uuid;
 v_login_id text; v_now timestamptz:=statement_timestamp(); v_membership_status text;
BEGIN
 IF v_actor IS NULL THEN RAISE EXCEPTION USING ERRCODE='28000',MESSAGE='authenticated actor required'; END IF;
 IF coalesce(auth.jwt()->>'iss','') NOT LIKE 'https://nqautevgnztparltgcup.supabase.co/%' THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='staging-only workflow'; END IF;
 IF p_user_id IS NULL OR p_institution_id IS NULL OR p_role NOT IN ('admin','admissions','finance','mentor','student')
 OR length(btrim(coalesce(p_display_name,''))) NOT BETWEEN 2 AND 120 THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='invalid provisioning request'; END IF;
 v_is_super_admin:=app_private.actor_is_super_admin();
 IF NOT v_is_super_admin AND NOT app_private.actor_has_role(p_institution_id,NULL,ARRAY['admin']::public.app_role[]) THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='not authorized for this institution'; END IF;
 IF p_role='admin' AND NOT v_is_super_admin THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='only platform administrators can provision institution admins'; END IF;
 IF p_user_id=v_actor THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='self provisioning is not permitted'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institutions i WHERE i.id=p_institution_id AND i.status='active') THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='institution is unavailable'; END IF;
 IF p_role IN ('mentor','student') AND p_branch_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='mentor and student accounts require a branch'; END IF;
 IF p_branch_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.branches b WHERE b.id=p_branch_id AND b.institution_id=p_institution_id AND b.status='active') THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='branch is not active in this institution'; END IF;
 IF NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=p_user_id AND u.email_confirmed_at IS NOT NULL) THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='staging account identity is unavailable'; END IF;
 SELECT im.id,im.status INTO v_membership_id,v_membership_status FROM public.institution_memberships im WHERE im.institution_id=p_institution_id AND im.user_id=p_user_id FOR UPDATE;
 IF v_membership_id IS NOT NULL THEN
  IF v_membership_status<>'revoked' THEN RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='account already has an institution membership'; END IF;
  IF EXISTS(SELECT 1 FROM public.role_assignments ra WHERE ra.user_id=p_user_id AND ra.status='active') THEN RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='account already has an active role'; END IF;
  UPDATE public.institution_memberships SET status='active',activated_at=v_now,revoked_at=NULL,suspended_at=NULL,updated_at=v_now WHERE id=v_membership_id;
 ELSE
  INSERT INTO public.institution_memberships(institution_id,user_id,status,activated_at) VALUES(p_institution_id,p_user_id,'active',v_now) RETURNING id INTO v_membership_id;
 END IF;
 INSERT INTO public.user_profiles(user_id,display_name) VALUES(p_user_id,btrim(p_display_name))
 ON CONFLICT(user_id) DO UPDATE SET display_name=excluded.display_name,updated_at=v_now;
 IF p_branch_id IS NOT NULL THEN INSERT INTO public.branch_memberships(institution_id,branch_id,institution_membership_id,user_id,status,activated_at)
 VALUES(p_institution_id,p_branch_id,v_membership_id,p_user_id,'active',v_now); END IF;
 INSERT INTO public.role_assignments(user_id,role,scope_type,institution_id,branch_id,institution_membership_id,status,starts_at,assigned_by)
 VALUES(p_user_id,p_role,CASE WHEN p_branch_id IS NULL THEN 'institution' ELSE 'branch' END,p_institution_id,p_branch_id,v_membership_id,'active',v_now,v_actor)
 RETURNING id INTO v_assignment_id;
 SELECT l.login_id INTO v_login_id FROM app_private.user_login_ids l WHERE l.user_id=p_user_id;
 INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
 VALUES(p_institution_id,p_branch_id,v_actor,'staging.user_provisioned','role_assignment',v_assignment_id,gen_random_uuid(),'accepted','staging_existing_verified_account_attached');
 RETURN jsonb_build_object('status','attached','membershipId',v_membership_id,'roleAssignmentId',v_assignment_id,'loginId',v_login_id);
END; $$;
