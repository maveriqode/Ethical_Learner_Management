-- Phase 1L: gradebook decisions are made through a batch-scoped audited RPC.

CREATE FUNCTION public.grade_assessment_submission(
  p_submission_id uuid,
  p_marks_awarded numeric,
  p_feedback text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_institution_id uuid;
  v_branch_id uuid;
  v_batch_id uuid;
  v_total_marks numeric;
  v_status text;
  v_student_profile_id uuid;
BEGIN
  SELECT s.institution_id,s.branch_id,a.batch_id,a.total_marks,s.status,s.student_profile_id
  INTO v_institution_id,v_branch_id,v_batch_id,v_total_marks,v_status,v_student_profile_id
  FROM public.assessment_submissions s
  JOIN public.assessments a ON a.id=s.assessment_id
    AND a.institution_id=s.institution_id AND a.branch_id=s.branch_id
  WHERE s.id=p_submission_id
  FOR UPDATE OF s;

  IF NOT FOUND THEN RAISE EXCEPTION 'submission_not_found' USING ERRCODE='23503'; END IF;
  IF p_marks_awarded IS NULL OR p_marks_awarded<0 OR p_marks_awarded>v_total_marks THEN
    RAISE EXCEPTION 'marks_out_of_range' USING ERRCODE='22023';
  END IF;
  IF p_feedback IS NOT NULL AND length(p_feedback)>4000 THEN
    RAISE EXCEPTION 'feedback_too_long' USING ERRCODE='22023';
  END IF;
  IF NOT (
    app_private.actor_has_role(v_institution_id,v_branch_id,ARRAY['admin']::public.app_role[])
    OR (app_private.actor_has_role(v_institution_id,v_branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(v_batch_id))
  ) THEN
    RAISE EXCEPTION 'assigned_mentor_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_status NOT IN ('submitted','late','returned') THEN
    RAISE EXCEPTION 'submission_not_gradable' USING ERRCODE='23514';
  END IF;

  UPDATE public.assessment_submissions
  SET marks_awarded=p_marks_awarded,feedback=p_feedback,status='graded',
      graded_by=auth.uid(),graded_at=statement_timestamp()
  WHERE id=p_submission_id;

  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_institution_id,v_branch_id,auth.uid(),'academic.assessment.submission_graded','assessment_submissions',p_submission_id,gen_random_uuid(),'accepted');
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.grade_assessment_submission(uuid,numeric,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.grade_assessment_submission(uuid,numeric,text) TO authenticated;
