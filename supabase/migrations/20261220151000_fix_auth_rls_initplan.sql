-- Cache auth.uid() once per RLS statement instead of evaluating per row.
DROP POLICY IF EXISTS branches_read_platform_or_scoped ON public.branches;
CREATE POLICY branches_read_platform_or_scoped
  ON public.branches FOR SELECT TO authenticated
  USING (
    app_private.actor_is_super_admin()
    OR app_private.actor_has_role(institution_id, NULL::uuid, ARRAY['admin','admissions','finance']::public.app_role[])
    OR app_private.actor_has_role(institution_id, id, ARRAY['admin','admissions','finance','mentor']::public.app_role[])
    OR EXISTS (
      SELECT 1 FROM public.student_profiles sp
      WHERE sp.institution_id = branches.institution_id
        AND sp.branch_id = branches.id
        AND sp.user_id = (SELECT auth.uid())
        AND app_private.actor_has_active_membership(branches.institution_id)
    )
    OR EXISTS (
      SELECT 1
      FROM public.enrollments e
      JOIN public.batches b
        ON b.id = e.batch_id
       AND b.institution_id = e.institution_id
       AND b.branch_id = e.branch_id
      WHERE e.institution_id = branches.institution_id
        AND e.branch_id = branches.id
        AND e.status = 'active'
        AND app_private.actor_can_access_batch(b.id)
    )
  );

DROP POLICY IF EXISTS courses_admin_insert ON public.courses;
CREATE POLICY courses_admin_insert
  ON public.courses FOR INSERT TO authenticated
  WITH CHECK (
    created_by = (SELECT auth.uid())
    AND app_private.actor_has_role(institution_id, branch_id, ARRAY['admin']::public.app_role[])
  );
