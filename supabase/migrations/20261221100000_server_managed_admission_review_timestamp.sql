-- Keep admission review identity and timestamp server-managed.
-- The reviewer cannot submit or backdate review metadata from the browser.
CREATE OR REPLACE FUNCTION app_private.guard_admission_application_review()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
  IF TG_OP='INSERT' THEN
    IF NEW.status NOT IN ('draft','submitted')
      OR NEW.reviewed_by IS NOT NULL
      OR NEW.reviewed_at IS NOT NULL
      OR NEW.converted_student_profile_id IS NOT NULL
      OR NEW.converted_at IS NOT NULL
    THEN
      RAISE EXCEPTION 'applications_must_start_unreviewed' USING ERRCODE='42501';
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF OLD.status IN ('approved','rejected','withdrawn','converted') THEN
      RAISE EXCEPTION 'application_decision_is_final' USING ERRCODE='23514';
    END IF;
    IF NEW.status='converted' THEN
      RAISE EXCEPTION 'use_approved_admission_conversion_workflow' USING ERRCODE='23514';
    END IF;
    IF NEW.status IN ('approved','rejected') THEN
      IF OLD.status NOT IN ('submitted','under_review')
        OR NEW.created_by=auth.uid()
        OR NOT app_private.actor_has_role(NEW.institution_id,NEW.branch_id,ARRAY['admin','admissions']::public.app_role[])
      THEN
        RAISE EXCEPTION 'independent_admission_reviewer_required' USING ERRCODE='42501';
      END IF;
      NEW.reviewed_by := auth.uid();
      NEW.reviewed_at := statement_timestamp();
    ELSIF NEW.reviewed_by IS DISTINCT FROM OLD.reviewed_by OR NEW.reviewed_at IS DISTINCT FROM OLD.reviewed_at THEN
      RAISE EXCEPTION 'review_metadata_is_server_managed' USING ERRCODE='42501';
    END IF;
  ELSIF NEW.reviewed_by IS DISTINCT FROM OLD.reviewed_by OR NEW.reviewed_at IS DISTINCT FROM OLD.reviewed_at THEN
    RAISE EXCEPTION 'review_metadata_is_server_managed' USING ERRCODE='42501';
  END IF;
  RETURN NEW;
END;
$$;
