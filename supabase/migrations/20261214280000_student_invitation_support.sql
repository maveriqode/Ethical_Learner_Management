-- Phase 1M: invitation-only student identity onboarding.
ALTER TABLE public.invitations
  DROP CONSTRAINT IF EXISTS invitations_requested_role_check;
ALTER TABLE public.invitations
  ADD CONSTRAINT invitations_requested_role_check
  CHECK (requested_role IN ('admissions','finance','mentor','student'));
ALTER TABLE public.invitations
  ADD CONSTRAINT invitations_student_branch_scope_check
  CHECK (requested_role<>'student' OR scope_type='branch');

CREATE OR REPLACE FUNCTION public.request_invitation(
  p_request_id uuid,
  p_institution_id uuid,
  p_branch_id uuid,
  p_target_email text,
  p_role public.app_role
)
RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_actor_email text;
  v_email text := lower(btrim(p_target_email));
  v_scope text;
  v_invitation_id uuid;
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION USING ERRCODE='28000',MESSAGE='authenticated actor required'; END IF;
  IF p_request_id IS NULL OR p_institution_id IS NULL OR v_email IS NULL OR length(v_email) NOT BETWEEN 3 AND 254 THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='invalid invitation request';
  END IF;
  IF p_role NOT IN ('admissions','finance','mentor','student') THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='role must be provisioned through its approved workflow';
  END IF;
  IF p_role IN ('mentor','student') AND p_branch_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='mentor and student invitations require a branch scope';
  END IF;
  IF p_branch_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.branches b WHERE b.id=p_branch_id AND b.institution_id=p_institution_id AND b.status='active'
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='branch is not active in the requested institution';
  END IF;
  v_scope:=CASE WHEN p_branch_id IS NULL THEN 'institution' ELSE 'branch' END;
  IF NOT app_private.actor_has_role(p_institution_id,p_branch_id,ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='invitation scope is not authorized';
  END IF;
  SELECT lower(u.email) INTO v_actor_email FROM auth.users u WHERE u.id=v_actor;
  IF v_actor_email IS NULL OR v_actor_email=v_email THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='self-invitation is not permitted';
  END IF;
  SELECT i.id INTO v_invitation_id FROM public.invitations i WHERE i.request_id=p_request_id AND i.requested_by=v_actor;
  IF v_invitation_id IS NOT NULL THEN RETURN v_invitation_id; END IF;

  INSERT INTO public.invitations(request_id,institution_id,branch_id,scope_type,target_email,requested_role,requested_by)
  VALUES(p_request_id,p_institution_id,p_branch_id,v_scope,v_email,p_role,v_actor)
  RETURNING id INTO v_invitation_id;

  INSERT INTO public.provisioning_events(institution_id,branch_id,actor_user_id,invitation_id,event_type)
  VALUES(p_institution_id,p_branch_id,v_actor,v_invitation_id,'invitation_requested');
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(p_institution_id,p_branch_id,v_actor,'invitation.requested','invitation',v_invitation_id,p_request_id,'accepted');
  RETURN v_invitation_id;
END;
$$;
