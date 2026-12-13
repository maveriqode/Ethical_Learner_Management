-- Phase 1E.3: enforce published assessment windows and open attendance sessions.

DROP POLICY IF EXISTS assessment_submissions_student_insert ON public.assessment_submissions;
CREATE POLICY assessment_submissions_student_insert ON public.assessment_submissions FOR INSERT TO authenticated
WITH CHECK (
  EXISTS (
    SELECT 1
    FROM public.student_profiles AS sp
    JOIN public.assessments AS a
      ON a.institution_id=sp.institution_id
     AND a.id=assessment_submissions.assessment_id
     AND a.branch_id=assessment_submissions.branch_id
    WHERE sp.id=assessment_submissions.student_profile_id
      AND sp.user_id=(SELECT auth.uid())
      AND a.status='published'
      AND (a.opens_at IS NULL OR a.opens_at<=statement_timestamp())
      AND (a.closes_at IS NULL OR a.closes_at>=statement_timestamp())
      AND app_private.actor_can_access_batch(a.batch_id)
  )
  AND marks_awarded IS NULL AND feedback IS NULL AND graded_by IS NULL AND graded_at IS NULL
  AND status IN ('submitted','late')
);

DROP POLICY IF EXISTS attendance_records_staff_write ON public.attendance_records;
CREATE POLICY attendance_records_staff_insert ON public.attendance_records FOR INSERT TO authenticated
WITH CHECK (
  marked_by=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.attendance_sessions AS s
    WHERE s.id=session_id AND s.institution_id=attendance_records.institution_id
      AND s.branch_id=attendance_records.branch_id AND s.batch_id=attendance_records.batch_id
      AND s.status='open'
  )
  AND (
    app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[])
    OR (app_private.actor_has_role(institution_id,branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(batch_id))
  )
);
CREATE POLICY attendance_records_staff_update ON public.attendance_records FOR UPDATE TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.attendance_sessions AS s
    WHERE s.id=session_id AND s.institution_id=attendance_records.institution_id
      AND s.branch_id=attendance_records.branch_id AND s.batch_id=attendance_records.batch_id
      AND s.status='open'
  )
  AND (
    app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[])
    OR (app_private.actor_has_role(institution_id,branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(batch_id))
  )
)
WITH CHECK (
  marked_by=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.attendance_sessions AS s
    WHERE s.id=session_id AND s.institution_id=attendance_records.institution_id
      AND s.branch_id=attendance_records.branch_id AND s.batch_id=attendance_records.batch_id
      AND s.status='open'
  )
  AND (
    app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[])
    OR (app_private.actor_has_role(institution_id,branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(batch_id))
  )
);
