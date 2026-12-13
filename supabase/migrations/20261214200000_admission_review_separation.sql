-- Phase 1G: application decisions require a different reviewer and cannot self-mark conversion.

CREATE FUNCTION app_private.guard_admission_application_review()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
  IF TG_OP='UPDATE' AND NEW.status IS DISTINCT FROM OLD.status THEN
    IF OLD.status IN ('approved','rejected','withdrawn','converted') THEN
      RAISE EXCEPTION 'application_decision_is_final' USING ERRCODE='23514';
    END IF;
    IF NEW.status='converted' THEN
      RAISE EXCEPTION 'use_approved_admission_conversion_workflow' USING ERRCODE='23514';
    END IF;
    IF NEW.status IN ('approved','rejected') THEN
      IF NEW.reviewed_by IS DISTINCT FROM auth.uid()
        OR NEW.reviewed_at IS NULL
        OR NEW.created_by=auth.uid()
        OR NOT app_private.actor_has_role(NEW.institution_id,NEW.branch_id,ARRAY['admin','admissions']::public.app_role[])
      THEN
        RAISE EXCEPTION 'independent_admission_reviewer_required' USING ERRCODE='42501';
      END IF;
    END IF;
  ELSIF TG_OP='UPDATE' AND (
    NEW.reviewed_by IS DISTINCT FROM OLD.reviewed_by
    OR NEW.reviewed_at IS DISTINCT FROM OLD.reviewed_at
  ) THEN
    RAISE EXCEPTION 'review_metadata_is_server_managed' USING ERRCODE='42501';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION app_private.guard_admission_application_review() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER admission_application_review_guard
BEFORE UPDATE ON public.admission_applications
FOR EACH ROW EXECUTE FUNCTION app_private.guard_admission_application_review();
