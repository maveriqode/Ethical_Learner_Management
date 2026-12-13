-- Phase 1M.1: prevent privileged workflow states from being forged at row creation.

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
        OR NEW.reviewed_by IS DISTINCT FROM auth.uid()
        OR NEW.reviewed_at IS NULL
        OR NEW.created_by=auth.uid()
        OR NOT app_private.actor_has_role(NEW.institution_id,NEW.branch_id,ARRAY['admin','admissions']::public.app_role[])
      THEN
        RAISE EXCEPTION 'independent_admission_reviewer_required' USING ERRCODE='42501';
      END IF;
    ELSIF NEW.reviewed_by IS DISTINCT FROM OLD.reviewed_by OR NEW.reviewed_at IS DISTINCT FROM OLD.reviewed_at THEN
      RAISE EXCEPTION 'review_metadata_is_server_managed' USING ERRCODE='42501';
    END IF;
  ELSIF NEW.reviewed_by IS DISTINCT FROM OLD.reviewed_by OR NEW.reviewed_at IS DISTINCT FROM OLD.reviewed_at THEN
    RAISE EXCEPTION 'review_metadata_is_server_managed' USING ERRCODE='42501';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS admission_application_review_guard ON public.admission_applications;
CREATE TRIGGER admission_application_review_guard
BEFORE INSERT OR UPDATE ON public.admission_applications
FOR EACH ROW EXECUTE FUNCTION app_private.guard_admission_application_review();

CREATE FUNCTION app_private.guard_fee_invoice_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
  IF NEW.status<>'draft' THEN
    RAISE EXCEPTION 'invoice_must_start_as_draft' USING ERRCODE='42501';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION app_private.guard_fee_invoice_insert() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER fee_invoice_insert_guard
BEFORE INSERT ON public.fee_invoices
FOR EACH ROW EXECUTE FUNCTION app_private.guard_fee_invoice_insert();

CREATE FUNCTION app_private.guard_announcement_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
  IF NEW.status<>'draft' THEN
    RAISE EXCEPTION 'announcement_must_start_as_draft' USING ERRCODE='42501';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION app_private.guard_announcement_insert() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER institution_announcement_insert_guard
BEFORE INSERT ON public.institution_announcements
FOR EACH ROW EXECUTE FUNCTION app_private.guard_announcement_insert();
