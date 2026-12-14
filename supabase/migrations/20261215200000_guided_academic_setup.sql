-- Guided academic setup: connect courses to batches and provide a guarded bulk-enrollment workflow.
-- Existing batches remain valid with course_id NULL; no existing records are rewritten.

ALTER TABLE public.batches
  ADD COLUMN IF NOT EXISTS course_id uuid;

ALTER TABLE public.batches
  ADD CONSTRAINT batches_course_tenant_branch_fkey
  FOREIGN KEY (course_id,institution_id,branch_id)
  REFERENCES public.courses(id,institution_id,branch_id)
  ON DELETE RESTRICT;

CREATE INDEX IF NOT EXISTS batches_course_scope_idx
  ON public.batches(institution_id,branch_id,course_id)
  WHERE course_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.create_academic_batch_for_course(
  p_institution_id uuid,
  p_branch_id uuid,
  p_course_id uuid,
  p_code text,
  p_display_name text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_batch_id uuid;
BEGIN
  IF NOT app_private.actor_has_role(
    p_institution_id,p_branch_id,ARRAY['admin','admissions']::public.app_role[]
  ) THEN
    RAISE EXCEPTION 'admissions_or_administrator_required' USING ERRCODE='42501';
  END IF;

  IF length(btrim(p_code)) NOT BETWEEN 1 AND 80
    OR length(btrim(p_display_name)) NOT BETWEEN 1 AND 160 THEN
    RAISE EXCEPTION 'invalid_batch_details' USING ERRCODE='22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.courses c
    WHERE c.id=p_course_id AND c.institution_id=p_institution_id
      AND c.branch_id=p_branch_id AND c.status='active'
  ) THEN
    RAISE EXCEPTION 'active_course_required' USING ERRCODE='23514';
  END IF;

  INSERT INTO public.batches(institution_id,branch_id,course_id,code,display_name,status)
  VALUES(p_institution_id,p_branch_id,p_course_id,btrim(p_code),btrim(p_display_name),'active')
  RETURNING id INTO v_batch_id;

  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(p_institution_id,p_branch_id,auth.uid(),'academic.batch.created_for_course','batches',v_batch_id,gen_random_uuid(),'accepted');

  RETURN v_batch_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.enroll_students_to_batch(
  p_batch_id uuid,
  p_student_profile_ids uuid[]
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_institution_id uuid;
  v_branch_id uuid;
  v_student_id uuid;
  v_enrollment_id uuid;
  v_existing_status text;
  v_inserted integer := 0;
BEGIN
  IF p_student_profile_ids IS NULL
    OR cardinality(p_student_profile_ids) < 1
    OR cardinality(p_student_profile_ids) > 100 THEN
    RAISE EXCEPTION 'select_between_1_and_100_students' USING ERRCODE='22023';
  END IF;

  SELECT institution_id,branch_id INTO v_institution_id,v_branch_id
  FROM public.batches
  WHERE id=p_batch_id AND status='active'
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'active_batch_required' USING ERRCODE='23514';
  END IF;

  IF NOT app_private.actor_has_role(
    v_institution_id,v_branch_id,ARRAY['admin','admissions']::public.app_role[]
  ) THEN
    RAISE EXCEPTION 'admissions_or_administrator_required' USING ERRCODE='42501';
  END IF;

  FOR v_student_id IN
    SELECT DISTINCT x FROM unnest(p_student_profile_ids) AS x
  LOOP
    IF NOT EXISTS (
      SELECT 1 FROM public.student_profiles sp
      WHERE sp.id=v_student_id AND sp.institution_id=v_institution_id
        AND sp.branch_id=v_branch_id AND sp.status='active'
    ) THEN
      RAISE EXCEPTION 'active_student_in_same_branch_required' USING ERRCODE='23514';
    END IF;

    PERFORM pg_advisory_xact_lock(hashtextextended(p_batch_id::text || ':' || v_student_id::text,0));

    v_enrollment_id := NULL;
    v_existing_status := NULL;
    SELECT id,status INTO v_enrollment_id,v_existing_status
    FROM public.enrollments
    WHERE institution_id=v_institution_id AND branch_id=v_branch_id
      AND batch_id=p_batch_id AND student_profile_id=v_student_id
    FOR UPDATE;

    IF v_enrollment_id IS NULL THEN
      INSERT INTO public.enrollments(institution_id,branch_id,batch_id,student_profile_id,status,starts_at)
      VALUES(v_institution_id,v_branch_id,p_batch_id,v_student_id,'active',statement_timestamp())
      RETURNING id INTO v_enrollment_id;
    ELSIF v_existing_status <> 'active' THEN
      UPDATE public.enrollments
      SET status='active',starts_at=statement_timestamp(),ends_at=NULL,updated_at=statement_timestamp()
      WHERE id=v_enrollment_id;
    ELSE
      CONTINUE;
    END IF;

    INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
    VALUES(v_institution_id,v_branch_id,auth.uid(),'academic.learner.enrolled','enrollments',v_enrollment_id,gen_random_uuid(),'accepted');

    v_inserted := v_inserted + 1;
  END LOOP;

  RETURN v_inserted;
END;
$$;

REVOKE ALL ON FUNCTION public.create_academic_batch_for_course(uuid,uuid,uuid,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.enroll_students_to_batch(uuid,uuid[]) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_academic_batch_for_course(uuid,uuid,uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.enroll_students_to_batch(uuid,uuid[]) TO authenticated;
