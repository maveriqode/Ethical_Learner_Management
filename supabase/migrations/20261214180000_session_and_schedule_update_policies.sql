-- Phase 1F.1: separate insert provenance from staff updates for schedule/session records.

DROP POLICY IF EXISTS attendance_sessions_staff_write ON public.attendance_sessions;
CREATE POLICY attendance_sessions_staff_insert ON public.attendance_sessions FOR INSERT TO authenticated
WITH CHECK (
  created_by=(SELECT auth.uid())
  AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[])
);
CREATE POLICY attendance_sessions_staff_update ON public.attendance_sessions FOR UPDATE TO authenticated
USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]))
WITH CHECK (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));

DROP POLICY IF EXISTS batch_schedules_staff_write ON public.batch_schedules;
CREATE POLICY batch_schedules_staff_insert ON public.batch_schedules FOR INSERT TO authenticated
WITH CHECK (
  created_by=(SELECT auth.uid())
  AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[])
);
CREATE POLICY batch_schedules_staff_update ON public.batch_schedules FOR UPDATE TO authenticated
USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]))
WITH CHECK (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));
