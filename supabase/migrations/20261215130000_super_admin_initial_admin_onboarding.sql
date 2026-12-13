-- Super Admin-only first Institution Admin onboarding. The identity must still
-- accept the invitation with a confirmed Auth account before any role is granted.
CREATE OR REPLACE FUNCTION public.request_initial_admin_invitation(
  p_request_id uuid,
  p_institution_id uuid,
  p_target_email text
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_email text := lower(btrim(p_target_email));
  v_invitation_id uuid;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='28000', MESSAGE='authenticated actor required';
  END IF;
  IF NOT app_private.actor_is_super_admin() THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='platform super admin required';
  END IF;
  IF p_request_id IS NULL OR p_institution_id IS NULL
     OR v_email IS NULL OR length(v_email) NOT BETWEEN 3 AND 254
     OR v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='invalid initial administrator invitation';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(p_institution_id::text, 0));
  IF NOT EXISTS (SELECT 1 FROM public.institutions i WHERE i.id=p_institution_id AND i.status='active') THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='institution is not active';
  END IF;

  SELECT i.id INTO v_invitation_id
  FROM public.invitations i
  WHERE i.request_id=p_request_id AND i.requested_by=v_actor;
  IF v_invitation_id IS NOT NULL THEN RETURN v_invitation_id; END IF;

  IF EXISTS (
    SELECT 1 FROM public.role_assignments ra
    WHERE ra.institution_id=p_institution_id AND ra.role='admin'
      AND ra.scope_type='institution' AND ra.status='active'
      AND ra.starts_at<=statement_timestamp()
      AND (ra.ends_at IS NULL OR ra.ends_at>statement_timestamp())
  ) OR EXISTS (
    SELECT 1 FROM public.invitations i
    WHERE i.institution_id=p_institution_id AND i.requested_role='admin'
      AND i.status IN ('delivery_pending','sent')
      AND i.expires_at>statement_timestamp()
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='institution already has an active or pending administrator';
  END IF;

  INSERT INTO public.invitations (
    request_id,institution_id,branch_id,scope_type,target_email,requested_role,requested_by
  ) VALUES (
    p_request_id,p_institution_id,NULL,'institution',v_email,'admin',v_actor
  ) RETURNING id INTO v_invitation_id;

  INSERT INTO public.provisioning_events(institution_id,branch_id,actor_user_id,invitation_id,event_type)
  VALUES(p_institution_id,NULL,v_actor,v_invitation_id,'invitation_requested');
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(p_institution_id,NULL,v_actor,'initial_admin.invitation_requested','invitation',v_invitation_id,p_request_id,'accepted');
  RETURN v_invitation_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.record_initial_admin_invitation_delivery(
  p_invitation_id uuid,
  p_target_user_id uuid,
  p_delivery_error_code text DEFAULT NULL
)
RETURNS text
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_inv public.invitations%ROWTYPE;
  v_target_email text;
  v_membership_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='28000', MESSAGE='authenticated actor required';
  END IF;
  IF NOT app_private.actor_is_super_admin() THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='platform super admin required';
  END IF;

  SELECT i.* INTO v_inv FROM public.invitations i
  WHERE i.id=p_invitation_id AND i.requested_by=auth.uid()
    AND i.requested_role='admin' AND i.scope_type='institution' AND i.branch_id IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='initial administrator invitation is unavailable';
  END IF;
  IF v_inv.status='sent' AND p_target_user_id=v_inv.target_user_id THEN RETURN 'sent'; END IF;
  IF v_inv.status<>'delivery_pending' THEN
    RAISE EXCEPTION USING ERRCODE='55000', MESSAGE='invitation is not awaiting delivery';
  END IF;

  IF p_delivery_error_code IS NOT NULL THEN
    IF p_delivery_error_code NOT IN ('provider_unavailable','identity_conflict','delivery_failed') THEN
      RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='invalid delivery error code';
    END IF;
    UPDATE public.invitations SET status='delivery_failed',delivery_error_code=p_delivery_error_code
    WHERE id=v_inv.id;
    INSERT INTO public.provisioning_events(institution_id,branch_id,actor_user_id,invitation_id,event_type)
    VALUES(v_inv.institution_id,NULL,auth.uid(),v_inv.id,'invitation_delivery_failed');
    INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
    VALUES(v_inv.institution_id,NULL,auth.uid(),'initial_admin.invitation_delivery_failed','invitation',v_inv.id,v_inv.request_id,'failed',p_delivery_error_code);
    RETURN 'delivery_failed';
  END IF;

  SELECT lower(u.email) INTO v_target_email FROM auth.users u
  WHERE u.id=p_target_user_id AND u.email_confirmed_at IS NULL;
  IF p_target_user_id IS NULL OR v_target_email IS DISTINCT FROM v_inv.target_email THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='invitation identity does not match';
  END IF;
  IF EXISTS (SELECT 1 FROM public.institution_memberships im
             WHERE im.institution_id=v_inv.institution_id AND im.user_id=p_target_user_id) THEN
    RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='membership already exists; use approved access change';
  END IF;

  INSERT INTO public.institution_memberships(institution_id,user_id,status,invited_at)
  VALUES(v_inv.institution_id,p_target_user_id,'invited',statement_timestamp())
  RETURNING id INTO v_membership_id;
  UPDATE public.invitations SET target_user_id=p_target_user_id,membership_id=v_membership_id,
    status='sent',sent_at=statement_timestamp(),delivery_error_code=NULL
  WHERE id=v_inv.id;
  INSERT INTO public.provisioning_events(institution_id,branch_id,actor_user_id,subject_user_id,invitation_id,event_type)
  VALUES(v_inv.institution_id,NULL,auth.uid(),p_target_user_id,v_inv.id,'invitation_sent');
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_inv.institution_id,NULL,auth.uid(),'initial_admin.invitation_sent','invitation',v_inv.id,v_inv.request_id,'accepted');
  RETURN 'sent';
END;
$$;

REVOKE ALL ON FUNCTION public.request_initial_admin_invitation(uuid,uuid,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.record_initial_admin_invitation_delivery(uuid,uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.request_initial_admin_invitation(uuid,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_initial_admin_invitation_delivery(uuid,uuid,text) TO authenticated;
