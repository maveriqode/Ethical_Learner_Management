-- Phase 1E.2: constrain mentor and learner actions to assigned/owned records.

DROP POLICY IF EXISTS fee_invoices_finance_read ON public.fee_invoices;
CREATE POLICY fee_invoices_finance_read ON public.fee_invoices FOR SELECT TO authenticated
USING (
  app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','finance']::public.app_role[])
  OR EXISTS (
    SELECT 1 FROM public.student_profiles AS sp
    WHERE sp.id=student_profile_id AND sp.institution_id=fee_invoices.institution_id
      AND sp.user_id=(SELECT auth.uid())
      AND app_private.actor_has_active_membership(sp.institution_id)
  )
);

DROP POLICY IF EXISTS assessments_staff_insert ON public.assessments;
CREATE POLICY assessments_staff_insert ON public.assessments FOR INSERT TO authenticated
WITH CHECK (
  created_by=(SELECT auth.uid())
  AND (
    app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[])
    OR (app_private.actor_has_role(institution_id,branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(batch_id))
  )
);

DROP POLICY IF EXISTS assessments_staff_update ON public.assessments;
CREATE POLICY assessments_staff_update ON public.assessments FOR UPDATE TO authenticated
USING (
  app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[])
  OR (app_private.actor_has_role(institution_id,branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(batch_id))
)
WITH CHECK (
  app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[])
  OR (app_private.actor_has_role(institution_id,branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(batch_id))
);

DROP POLICY IF EXISTS assessment_submissions_student_insert ON public.assessment_submissions;
CREATE POLICY assessment_submissions_student_insert ON public.assessment_submissions FOR INSERT TO authenticated
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.student_profiles AS sp
    WHERE sp.id=student_profile_id AND sp.institution_id=assessment_submissions.institution_id
      AND sp.user_id=(SELECT auth.uid())
  )
  AND marks_awarded IS NULL AND feedback IS NULL AND graded_by IS NULL AND graded_at IS NULL
  AND status IN ('submitted','late')
);

DROP POLICY IF EXISTS assessment_submissions_staff_update ON public.assessment_submissions;
CREATE POLICY assessment_submissions_staff_update ON public.assessment_submissions FOR UPDATE TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.assessments AS a
    WHERE a.id=assessment_id AND a.institution_id=assessment_submissions.institution_id
      AND a.branch_id=assessment_submissions.branch_id
      AND (
        app_private.actor_has_role(a.institution_id,a.branch_id,ARRAY['admin']::public.app_role[])
        OR (app_private.actor_has_role(a.institution_id,a.branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(a.batch_id))
      )
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.assessments AS a
    WHERE a.id=assessment_id AND a.institution_id=assessment_submissions.institution_id
      AND a.branch_id=assessment_submissions.branch_id
      AND (
        app_private.actor_has_role(a.institution_id,a.branch_id,ARRAY['admin']::public.app_role[])
        OR (app_private.actor_has_role(a.institution_id,a.branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(a.batch_id))
      )
  )
);

DROP POLICY IF EXISTS live_class_staff_insert ON public.live_class_sessions;
CREATE POLICY live_class_staff_insert ON public.live_class_sessions FOR INSERT TO authenticated
WITH CHECK (
  created_by=(SELECT auth.uid())
  AND (
    app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[])
    OR (app_private.actor_has_role(institution_id,branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(batch_id))
  )
);

DROP POLICY IF EXISTS live_class_staff_update ON public.live_class_sessions;
CREATE POLICY live_class_staff_update ON public.live_class_sessions FOR UPDATE TO authenticated
USING (
  app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[])
  OR (app_private.actor_has_role(institution_id,branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(batch_id))
)
WITH CHECK (
  app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[])
  OR (app_private.actor_has_role(institution_id,branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(batch_id))
);

DROP POLICY IF EXISTS certificates_staff_insert ON public.learner_certificates;
CREATE POLICY certificates_staff_insert ON public.learner_certificates FOR INSERT TO authenticated
WITH CHECK (
  status='draft' AND issued_at IS NULL AND issued_by IS NULL
  AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[])
);
