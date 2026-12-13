-- Admissions conversion now links an already activated direct-provisioned learner.
-- No invitation, email verification or invitation acceptance is part of staff/learner onboarding.

CREATE OR REPLACE FUNCTION public.convert_approved_admission_application(
  p_application_id uuid,
  p_batch_id uuid,
  p_student_profile_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'app_private', 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_app public.admission_applications%ROWTYPE;
  v_student public.student_profiles%ROWTYPE;
  v_enrollment_id uuid;
  v_enrollment_status text;
  v_reused_enrollment boolean := false;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='28000', MESSAGE='authenticated actor required';
  END IF;

  SELECT * INTO v_app
  FROM public.admission_applications
  WHERE id=p_application_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'application_not_found' USING ERRCODE='23503';
  END IF;

  IF NOT app_private.actor_has_role(
    v_app.institution_id,
    v_app.branch_id,
    ARRAY['admin','admissions']::public.app_role[]
  ) THEN
    RAISE EXCEPTION 'admissions_or_administrator_required' USING ERRCODE='42501';
  END IF;

  IF v_app.status<>'approved' OR v_app.reviewed_by IS NULL OR v_app.reviewed_at IS NULL THEN
    RAISE EXCEPTION 'approved_application_required' USING ERRCODE='23514';
  END IF;

  IF v_app.converted_student_profile_id IS NOT NULL THEN
    RAISE EXCEPTION 'application_already_converted' USING ERRCODE='23505';
  END IF;

  PERFORM 1
  FROM public.batches
  WHERE id=p_batch_id
    AND institution_id=v_app.institution_id
    AND branch_id=v_app.branch_id
    AND status='active';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'active_batch_in_application_branch_required' USING ERRCODE='23503';
  END IF;

  SELECT * INTO v_student
  FROM public.student_profiles sp
  WHERE sp.id=p_student_profile_id
    AND sp.institution_id=v_app.institution_id
    AND sp.branch_id=v_app.branch_id
    AND sp.status='active'
  FOR UPDATE;

  IF NOT FOUND OR v_student.user_id IS NULL THEN
    RAISE EXCEPTION 'active_branch_student_account_required' USING ERRCODE='42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.institution_memberships im
    JOIN public.branch_memberships bm
      ON bm.institution_membership_id=im.id
      AND bm.institution_id=im.institution_id
      AND bm.user_id=im.user_id
    JOIN public.role_assignments ra
      ON ra.institution_membership_id=im.id
      AND ra.institution_id=im.institution_id
      AND ra.user_id=im.user_id
      AND ra.branch_id=bm.branch_id
    WHERE im.institution_id=v_app.institution_id
      AND im.user_id=v_student.user_id
      AND im.status='active'
      AND bm.branch_id=v_app.branch_id
      AND bm.status='active'
      AND ra.role='student'
      AND ra.scope_type='branch'
      AND ra.status='active'
      AND ra.starts_at<=statement_timestamp()
      AND (ra.ends_at IS NULL OR ra.ends_at>statement_timestamp())
  ) THEN
    RAISE EXCEPTION 'active_branch_student_account_required' USING ERRCODE='42501';
  END IF;

  INSERT INTO public.enrollments(institution_id,branch_id,batch_id,student_profile_id,status)
  VALUES(v_app.institution_id,v_app.branch_id,p_batch_id,p_student_profile_id,'active')
  ON CONFLICT (batch_id,student_profile_id) DO NOTHING
  RETURNING id INTO v_enrollment_id;

  IF v_enrollment_id IS NULL THEN
    SELECT id,status INTO v_enrollment_id,v_enrollment_status
    FROM public.enrollments
    WHERE batch_id=p_batch_id
      AND student_profile_id=p_student_profile_id
    FOR UPDATE;

    IF v_enrollment_status NOT IN ('active','completed') THEN
      RAISE EXCEPTION 'student_has_non_active_batch_enrollment' USING ERRCODE='23514';
    END IF;
    v_reused_enrollment := true;
  END IF;

  UPDATE public.admission_applications
  SET converted_student_profile_id=p_student_profile_id,
      converted_at=statement_timestamp(),
      updated_at=statement_timestamp()
  WHERE id=v_app.id;

  INSERT INTO public.audit_events(
    institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code
  ) VALUES (
    v_app.institution_id,v_app.branch_id,auth.uid(),'admissions.application.converted',
    'admission_applications',v_app.id,gen_random_uuid(),'accepted',
    CASE WHEN v_reused_enrollment THEN 'existing_enrollment_reused' ELSE NULL END
  );

  INSERT INTO public.audit_events(
    institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code
  ) VALUES (
    v_app.institution_id,v_app.branch_id,auth.uid(),
    CASE WHEN v_reused_enrollment THEN 'academic.student.enrollment_reused' ELSE 'academic.student.enrolled' END,
    'enrollments',v_enrollment_id,gen_random_uuid(),'accepted',NULL
  );

  RETURN jsonb_build_object(
    'studentProfileId',p_student_profile_id,
    'enrollmentId',v_enrollment_id,
    'status','converted',
    'enrollmentReused',v_reused_enrollment
  );
END;
$function$;

-- Retire the invitation-dependent two-argument endpoint. The UI must supply
-- an already activated, branch-scoped student profile to the new RPC.
REVOKE ALL ON FUNCTION public.convert_approved_admission_application(uuid,uuid)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.convert_approved_admission_application(uuid,uuid,uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.convert_approved_admission_application(uuid,uuid,uuid)
  TO authenticated;
