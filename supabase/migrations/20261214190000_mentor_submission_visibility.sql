-- Phase 1F.2: mentors can read submissions only for their assigned batches.

DROP POLICY IF EXISTS assessment_submissions_scoped_read ON public.assessment_submissions;
CREATE POLICY assessment_submissions_scoped_read ON public.assessment_submissions FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.student_profiles AS sp
    WHERE sp.id=assessment_submissions.student_profile_id
      AND sp.institution_id=assessment_submissions.institution_id
      AND sp.user_id=(SELECT auth.uid())
  )
  OR app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[])
  OR (
    app_private.actor_has_role(institution_id,branch_id,ARRAY['mentor']::public.app_role[])
    AND EXISTS (
      SELECT 1 FROM public.assessments AS a
      WHERE a.id=assessment_submissions.assessment_id
        AND a.institution_id=assessment_submissions.institution_id
        AND a.branch_id=assessment_submissions.branch_id
        AND app_private.actor_can_access_batch(a.batch_id)
    )
  )
);
