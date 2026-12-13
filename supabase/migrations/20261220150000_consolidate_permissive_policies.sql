-- Consolidate overlapping SELECT policies and split ALL write policies.
-- The combined predicates preserve the existing tenant/platform access model.

DROP POLICY IF EXISTS audit_events_platform_read ON public.audit_events;
DROP POLICY IF EXISTS audit_events_read_scoped ON public.audit_events;
CREATE POLICY audit_events_read_platform_or_tenant
  ON public.audit_events FOR SELECT TO authenticated
  USING (
    app_private.actor_is_super_admin()
    OR app_private.actor_has_role(institution_id, branch_id, ARRAY['admin']::public.app_role[])
    OR (
      branch_id IS NULL
      AND institution_id IS NOT NULL
      AND app_private.actor_has_role(institution_id, NULL::uuid, ARRAY['admin']::public.app_role[])
    )
  );

DROP POLICY IF EXISTS branches_platform_read ON public.branches;
DROP POLICY IF EXISTS branches_read_scoped ON public.branches;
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
        AND sp.user_id = auth.uid()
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

DROP POLICY IF EXISTS institutions_platform_read ON public.institutions;
DROP POLICY IF EXISTS institutions_read_member ON public.institutions;
CREATE POLICY institutions_read_platform_or_member
  ON public.institutions FOR SELECT TO authenticated
  USING (app_private.actor_is_super_admin() OR app_private.actor_has_active_membership(id));

DROP POLICY IF EXISTS courses_admin_write ON public.courses;
CREATE POLICY courses_admin_insert
  ON public.courses FOR INSERT TO authenticated
  WITH CHECK (
    created_by = auth.uid()
    AND app_private.actor_has_role(institution_id, branch_id, ARRAY['admin']::public.app_role[])
  );

DROP POLICY IF EXISTS learner_contacts_staff_write ON public.learner_contacts;
CREATE POLICY learner_contacts_staff_insert
  ON public.learner_contacts FOR INSERT TO authenticated
  WITH CHECK (
    app_private.actor_has_role(
      institution_id,
      (SELECT sp.branch_id FROM public.student_profiles sp WHERE sp.id = learner_contacts.student_profile_id),
      ARRAY['admin','admissions']::public.app_role[]
    )
  );
CREATE POLICY learner_contacts_staff_update
  ON public.learner_contacts FOR UPDATE TO authenticated
  USING (
    app_private.actor_has_role(
      institution_id,
      (SELECT sp.branch_id FROM public.student_profiles sp WHERE sp.id = learner_contacts.student_profile_id),
      ARRAY['admin','admissions']::public.app_role[]
    )
  )
  WITH CHECK (
    app_private.actor_has_role(
      institution_id,
      (SELECT sp.branch_id FROM public.student_profiles sp WHERE sp.id = learner_contacts.student_profile_id),
      ARRAY['admin','admissions']::public.app_role[]
    )
  );
CREATE POLICY learner_contacts_staff_delete
  ON public.learner_contacts FOR DELETE TO authenticated
  USING (
    app_private.actor_has_role(
      institution_id,
      (SELECT sp.branch_id FROM public.student_profiles sp WHERE sp.id = learner_contacts.student_profile_id),
      ARRAY['admin','admissions']::public.app_role[]
    )
  );

DROP POLICY IF EXISTS mentor_profiles_admin_write ON public.mentor_profiles;
CREATE POLICY mentor_profiles_admin_insert
  ON public.mentor_profiles FOR INSERT TO authenticated
  WITH CHECK (app_private.actor_has_role(institution_id, branch_id, ARRAY['admin']::public.app_role[]));
CREATE POLICY mentor_profiles_admin_update
  ON public.mentor_profiles FOR UPDATE TO authenticated
  USING (app_private.actor_has_role(institution_id, branch_id, ARRAY['admin']::public.app_role[]))
  WITH CHECK (app_private.actor_has_role(institution_id, branch_id, ARRAY['admin']::public.app_role[]));
CREATE POLICY mentor_profiles_admin_delete
  ON public.mentor_profiles FOR DELETE TO authenticated
  USING (app_private.actor_has_role(institution_id, branch_id, ARRAY['admin']::public.app_role[]));
