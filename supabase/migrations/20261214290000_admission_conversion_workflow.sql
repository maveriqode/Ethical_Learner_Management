-- Phase 1N: convert an approved application only after the applicant has accepted a verified student invitation.

CREATE UNIQUE INDEX student_profiles_one_profile_per_institution
ON public.student_profiles(institution_id,user_id)
WHERE user_id IS NOT NULL;

ALTER TABLE public.admission_applications
  ADD COLUMN converted_student_profile_id uuid,
  ADD COLUMN converted_at timestamptz,
  ADD CONSTRAINT admission_applications_conversion_shape CHECK (
    (converted_student_profile_id IS NULL AND converted_at IS NULL)
    OR (converted_student_profile_id IS NOT NULL AND converted_at IS NOT NULL AND status='approved')
  ),
  ADD CONSTRAINT admission_applications_converted_student_fkey
    FOREIGN KEY (converted_student_profile_id,institution_id)
    REFERENCES public.student_profiles(id,institution_id) ON DELETE RESTRICT;

-- Review metadata and decision columns remain writable; conversion linkage is server-only.
REVOKE UPDATE ON public.admission_applications FROM authenticated;
GRANT UPDATE(status,reviewed_by,reviewed_at,decision_reason,updated_at)
ON public.admission_applications TO authenticated;

CREATE FUNCTION public.convert_approved_admission_application(
  p_application_id uuid,
  p_batch_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_app public.admission_applications%ROWTYPE;
  v_batch public.batches%ROWTYPE;
  v_student_user_id uuid;
  v_membership_id uuid;
  v_student_profile_id uuid;
  v_enrollment_id uuid;
BEGIN
  SELECT * INTO v_app FROM public.admission_applications
  WHERE id=p_application_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'application_not_found' USING ERRCODE='23503'; END IF;
  IF NOT app_private.actor_has_role(v_app.institution_id,v_app.branch_id,ARRAY['admin','admissions']::public.app_role[]) THEN
    RAISE EXCEPTION 'admissions_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_app.status<>'approved' OR v_app.reviewed_by IS NULL OR v_app.reviewed_at IS NULL THEN
    RAISE EXCEPTION 'approved_application_required' USING ERRCODE='23514';
  END IF;
  IF v_app.converted_student_profile_id IS NOT NULL THEN
    RAISE EXCEPTION 'application_already_converted' USING ERRCODE='23505';
  END IF;
  IF v_app.applicant_email IS NULL THEN RAISE EXCEPTION 'applicant_email_required' USING ERRCODE='23514'; END IF;

  SELECT * INTO v_batch FROM public.batches
  WHERE id=p_batch_id AND institution_id=v_app.institution_id AND branch_id=v_app.branch_id
    AND status='active';
  IF NOT FOUND THEN RAISE EXCEPTION 'active_batch_in_application_branch_required' USING ERRCODE='23503'; END IF;

  SELECT u.id INTO v_student_user_id
  FROM auth.users u
  WHERE lower(u.email)=v_app.applicant_email AND u.email_confirmed_at IS NOT NULL;
  IF v_student_user_id IS NULL THEN
    RAISE EXCEPTION 'verified_student_invitation_acceptance_required' USING ERRCODE='42501';
  END IF;

  SELECT im.id INTO v_membership_id
  FROM public.institution_memberships im
  JOIN public.branch_memberships bm ON bm.institution_membership_id=im.id
    AND bm.institution_id=im.institution_id AND bm.user_id=im.user_id
  JOIN public.role_assignments ra ON ra.institution_membership_id=im.id
    AND ra.institution_id=im.institution_id AND ra.user_id=im.user_id
    AND ra.branch_id=bm.branch_id AND ra.role='student'
  WHERE im.institution_id=v_app.institution_id AND im.user_id=v_student_user_id
    AND im.status='active' AND bm.branch_id=v_app.branch_id AND bm.status='active'
    AND ra.status='active' AND ra.scope_type='branch'
    AND ra.starts_at<=statement_timestamp() AND (ra.ends_at IS NULL OR ra.ends_at>statement_timestamp())
  LIMIT 1;
  IF v_membership_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.invitations i
    WHERE i.institution_id=v_app.institution_id AND i.branch_id=v_app.branch_id
      AND i.target_user_id=v_student_user_id AND i.requested_role='student'
      AND i.scope_type='branch' AND i.status='accepted' AND i.accepted_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'accepted_verified_student_invitation_required' USING ERRCODE='42501';
  END IF;

  SELECT id INTO v_student_profile_id
  FROM public.student_profiles
  WHERE institution_id=v_app.institution_id AND user_id=v_student_user_id
  FOR UPDATE;
  IF v_student_profile_id IS NULL THEN
    INSERT INTO public.student_profiles(institution_id,branch_id,user_id,display_name,status)
    VALUES(v_app.institution_id,v_app.branch_id,v_student_user_id,v_app.applicant_name,'active')
    RETURNING id INTO v_student_profile_id;
  ELSE
    IF NOT EXISTS (
      SELECT 1 FROM public.student_profiles
      WHERE id=v_student_profile_id AND branch_id=v_app.branch_id AND status='active'
    ) THEN RAISE EXCEPTION 'student_profile_branch_conflict' USING ERRCODE='23514'; END IF;
  END IF;

  INSERT INTO public.enrollments(institution_id,branch_id,batch_id,student_profile_id,status)
  VALUES(v_app.institution_id,v_app.branch_id,p_batch_id,v_student_profile_id,'active')
  RETURNING id INTO v_enrollment_id;

  UPDATE public.admission_applications
  SET converted_student_profile_id=v_student_profile_id,converted_at=statement_timestamp(),updated_at=statement_timestamp()
  WHERE id=v_app.id;

  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_app.institution_id,v_app.branch_id,auth.uid(),'admissions.application.converted','admission_applications',v_app.id,gen_random_uuid(),'accepted');
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_app.institution_id,v_app.branch_id,auth.uid(),'academic.student.provisioned','student_profiles',v_student_profile_id,gen_random_uuid(),'accepted');

  RETURN jsonb_build_object('studentProfileId',v_student_profile_id,'enrollmentId',v_enrollment_id,'status','converted');
END;
$$;

REVOKE ALL ON FUNCTION public.convert_approved_admission_application(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.convert_approved_admission_application(uuid,uuid) TO authenticated;
