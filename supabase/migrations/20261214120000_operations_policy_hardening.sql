-- Phase 1E.1: tighten self-service and tenant visibility policies.
-- These changes are intentionally additive and safe to apply after 20261214110000.

DROP POLICY IF EXISTS assessment_submissions_student_insert ON public.assessment_submissions;
CREATE POLICY assessment_submissions_student_insert ON public.assessment_submissions FOR INSERT TO authenticated
WITH CHECK (
  app_private.actor_can_access_student(student_profile_id)
  AND marks_awarded IS NULL
  AND feedback IS NULL
  AND graded_by IS NULL
  AND graded_at IS NULL
  AND status IN ('submitted','late')
);

DROP POLICY IF EXISTS fee_receipts_finance_insert ON public.fee_receipts;
CREATE POLICY fee_receipts_finance_insert ON public.fee_receipts FOR INSERT TO authenticated
WITH CHECK (
  recorded_by=(SELECT auth.uid())
  AND status='recorded'
  AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','finance']::public.app_role[])
);

DROP POLICY IF EXISTS announcements_scoped_read ON public.institution_announcements;
CREATE POLICY announcements_scoped_read ON public.institution_announcements FOR SELECT TO authenticated
USING (
  app_private.actor_has_role(
    institution_id,branch_id,
    ARRAY['super_admin','admin','admissions','finance','mentor','student']::public.app_role[]
  )
  AND (
    (status='published' AND (publish_at IS NULL OR publish_at<=now()))
    OR app_private.actor_has_role(institution_id,branch_id,ARRAY['super_admin','admin','admissions','mentor']::public.app_role[])
  )
);

-- Ensure learner-facing rows cannot be inserted with forged grading metadata.
ALTER TABLE public.assessment_submissions
  ADD CONSTRAINT assessment_submission_grade_shape CHECK (
    (marks_awarded IS NULL AND graded_by IS NULL AND graded_at IS NULL)
    OR (graded_by IS NOT NULL AND graded_at IS NOT NULL)
  );
