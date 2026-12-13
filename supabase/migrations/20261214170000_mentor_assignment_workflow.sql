-- Phase 1F: administrator-controlled mentor-to-batch assignment lifecycle.

CREATE UNIQUE INDEX IF NOT EXISTS mentor_assignments_one_active_pair
ON public.mentor_assignments(batch_id,mentor_user_id)
WHERE status='active';

CREATE OR REPLACE FUNCTION public.assign_mentor_to_batch(
  p_batch_id uuid,
  p_mentor_user_id uuid,
  p_starts_at timestamptz DEFAULT statement_timestamp(),
  p_ends_at timestamptz DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_institution_id uuid;
  v_branch_id uuid;
  v_assignment_id uuid;
BEGIN
  IF p_ends_at IS NOT NULL AND p_ends_at<=p_starts_at THEN
    RAISE EXCEPTION 'invalid_assignment_interval' USING ERRCODE='22007';
  END IF;

  SELECT institution_id,branch_id INTO v_institution_id,v_branch_id
  FROM public.batches WHERE id=p_batch_id AND status IN ('active','draft');
  IF NOT FOUND THEN RAISE EXCEPTION 'batch_not_found' USING ERRCODE='23503'; END IF;

  IF NOT app_private.actor_has_role(v_institution_id,v_branch_id,ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION 'administrator_required' USING ERRCODE='42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.branch_memberships bm
    JOIN public.institution_memberships im ON im.id=bm.institution_membership_id
      AND im.institution_id=bm.institution_id AND im.user_id=bm.user_id
    JOIN public.role_assignments ra ON ra.user_id=bm.user_id
      AND ra.institution_id=bm.institution_id AND ra.branch_id=bm.branch_id
      AND ra.institution_membership_id=im.id
    WHERE bm.institution_id=v_institution_id AND bm.branch_id=v_branch_id
      AND bm.user_id=p_mentor_user_id AND bm.status='active' AND im.status='active'
      AND ra.role='mentor' AND ra.scope_type='branch' AND ra.status='active'
      AND ra.starts_at<=statement_timestamp() AND (ra.ends_at IS NULL OR ra.ends_at>statement_timestamp())
  ) THEN
    RAISE EXCEPTION 'active_branch_mentor_required' USING ERRCODE='23514';
  END IF;

  INSERT INTO public.mentor_assignments(institution_id,branch_id,batch_id,mentor_user_id,status,starts_at,ends_at,assigned_by)
  VALUES(v_institution_id,v_branch_id,p_batch_id,p_mentor_user_id,'active',p_starts_at,p_ends_at,auth.uid())
  RETURNING id INTO v_assignment_id;

  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_institution_id,v_branch_id,auth.uid(),'academic.mentor.assigned','mentor_assignments',v_assignment_id,gen_random_uuid(),'accepted');
  RETURN v_assignment_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.end_mentor_batch_assignment(p_assignment_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_institution_id uuid;
  v_branch_id uuid;
BEGIN
  SELECT institution_id,branch_id INTO v_institution_id,v_branch_id
  FROM public.mentor_assignments WHERE id=p_assignment_id AND status='active' FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;
  IF NOT app_private.actor_has_role(v_institution_id,v_branch_id,ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION 'administrator_required' USING ERRCODE='42501';
  END IF;

  UPDATE public.mentor_assignments
  SET status='ended',ends_at=statement_timestamp(),updated_at=statement_timestamp()
  WHERE id=p_assignment_id AND status='active';

  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_institution_id,v_branch_id,auth.uid(),'academic.mentor.assignment_ended','mentor_assignments',p_assignment_id,gen_random_uuid(),'accepted');
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.assign_mentor_to_batch(uuid,uuid,timestamptz,timestamptz) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.end_mentor_batch_assignment(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.assign_mentor_to_batch(uuid,uuid,timestamptz,timestamptz) TO authenticated;
GRANT EXECUTE ON FUNCTION public.end_mentor_batch_assignment(uuid) TO authenticated;
