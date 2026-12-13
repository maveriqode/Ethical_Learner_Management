-- Phase 1O: enforce student-to-branch, enrollment, attendance and assessment consistency at the database boundary.

CREATE FUNCTION app_private.guard_enrollment_student_branch()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_student_branch uuid;
BEGIN
  SELECT branch_id INTO v_student_branch
  FROM public.student_profiles
  WHERE id=NEW.student_profile_id AND institution_id=NEW.institution_id;
  IF NOT FOUND OR v_student_branch IS DISTINCT FROM NEW.branch_id THEN
    RAISE EXCEPTION 'student_profile_must_belong_to_enrollment_branch' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION app_private.guard_enrollment_student_branch() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER enrollments_student_branch_guard
BEFORE INSERT OR UPDATE OF institution_id,branch_id,student_profile_id ON public.enrollments
FOR EACH ROW EXECUTE FUNCTION app_private.guard_enrollment_student_branch();

CREATE FUNCTION app_private.guard_attendance_record_scope()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_session public.attendance_sessions%ROWTYPE;
  v_student_branch uuid;
BEGIN
  NEW.marked_at:=statement_timestamp();
  SELECT * INTO v_session FROM public.attendance_sessions
  WHERE id=NEW.session_id AND institution_id=NEW.institution_id AND branch_id=NEW.branch_id
  FOR SHARE;
  IF NOT FOUND OR v_session.batch_id<>NEW.batch_id OR v_session.status<>'open' THEN
    RAISE EXCEPTION 'attendance_record_requires_matching_open_session' USING ERRCODE='23514';
  END IF;

  SELECT branch_id INTO v_student_branch FROM public.student_profiles
  WHERE id=NEW.student_profile_id AND institution_id=NEW.institution_id;
  IF NOT FOUND OR v_student_branch IS DISTINCT FROM NEW.branch_id THEN
    RAISE EXCEPTION 'attendance_student_must_belong_to_session_branch' USING ERRCODE='23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.enrollments e
    WHERE e.institution_id=NEW.institution_id AND e.branch_id=NEW.branch_id
      AND e.batch_id=NEW.batch_id AND e.student_profile_id=NEW.student_profile_id
      AND e.status IN ('active','completed')
      AND e.starts_at<=v_session.starts_at
      AND (e.ends_at IS NULL OR e.ends_at>v_session.starts_at)
  ) THEN
    RAISE EXCEPTION 'attendance_student_must_be_enrolled_in_session_batch' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION app_private.guard_attendance_record_scope() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER attendance_records_scope_guard
BEFORE INSERT OR UPDATE OF institution_id,branch_id,session_id,batch_id,student_profile_id ON public.attendance_records
FOR EACH ROW EXECUTE FUNCTION app_private.guard_attendance_record_scope();

CREATE FUNCTION app_private.guard_assessment_submission_scope()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_assessment public.assessments%ROWTYPE;
  v_student_branch uuid;
BEGIN
  NEW.submitted_at:=statement_timestamp();
  NEW.status:='submitted';
  SELECT * INTO v_assessment FROM public.assessments
  WHERE id=NEW.assessment_id AND institution_id=NEW.institution_id AND branch_id=NEW.branch_id
  FOR SHARE;
  IF NOT FOUND OR v_assessment.status<>'published'
    OR (v_assessment.opens_at IS NOT NULL AND v_assessment.opens_at>NEW.submitted_at)
    OR (v_assessment.closes_at IS NOT NULL AND v_assessment.closes_at<NEW.submitted_at) THEN
    RAISE EXCEPTION 'submission_requires_published_assessment_within_window' USING ERRCODE='23514';
  END IF;

  SELECT branch_id INTO v_student_branch FROM public.student_profiles
  WHERE id=NEW.student_profile_id AND institution_id=NEW.institution_id
    AND user_id=auth.uid();
  IF NOT FOUND OR v_student_branch IS DISTINCT FROM NEW.branch_id THEN
    RAISE EXCEPTION 'submission_student_must_be_own_profile_in_assessment_branch' USING ERRCODE='42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.enrollments e
    WHERE e.institution_id=NEW.institution_id AND e.branch_id=NEW.branch_id
      AND e.batch_id=v_assessment.batch_id AND e.student_profile_id=NEW.student_profile_id
      AND e.status='active' AND e.starts_at<=NEW.submitted_at
      AND (e.ends_at IS NULL OR e.ends_at>NEW.submitted_at)
  ) THEN
    RAISE EXCEPTION 'submission_student_must_be_enrolled_in_assessment_batch' USING ERRCODE='42501';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION app_private.guard_assessment_submission_scope() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER assessment_submissions_scope_guard
BEFORE INSERT ON public.assessment_submissions
FOR EACH ROW EXECUTE FUNCTION app_private.guard_assessment_submission_scope();

CREATE FUNCTION app_private.guard_fee_invoice_student_branch()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_student_branch uuid;
BEGIN
  SELECT branch_id INTO v_student_branch FROM public.student_profiles
  WHERE id=NEW.student_profile_id AND institution_id=NEW.institution_id;
  IF NOT FOUND OR v_student_branch IS DISTINCT FROM NEW.branch_id THEN
    RAISE EXCEPTION 'invoice_student_must_belong_to_invoice_branch' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION app_private.guard_fee_invoice_student_branch() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER fee_invoice_student_branch_guard
BEFORE INSERT OR UPDATE OF institution_id,branch_id,student_profile_id ON public.fee_invoices
FOR EACH ROW EXECUTE FUNCTION app_private.guard_fee_invoice_student_branch();

CREATE FUNCTION app_private.guard_certificate_student_branch()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_student_branch uuid;
BEGIN
  SELECT branch_id INTO v_student_branch FROM public.student_profiles
  WHERE id=NEW.student_profile_id AND institution_id=NEW.institution_id;
  IF NOT FOUND OR v_student_branch IS DISTINCT FROM NEW.branch_id THEN
    RAISE EXCEPTION 'certificate_student_must_belong_to_certificate_branch' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION app_private.guard_certificate_student_branch() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER certificate_student_branch_guard
BEFORE INSERT OR UPDATE OF institution_id,branch_id,student_profile_id ON public.learner_certificates
FOR EACH ROW EXECUTE FUNCTION app_private.guard_certificate_student_branch();
