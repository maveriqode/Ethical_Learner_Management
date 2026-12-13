-- Phase 1J.1: keep privileged financial/certificate transitions inside guarded RPCs.
REVOKE UPDATE ON public.fee_invoices FROM authenticated;
REVOKE UPDATE ON public.learner_certificates FROM authenticated;
REVOKE UPDATE ON public.user_notifications FROM authenticated;
GRANT UPDATE(read_at) ON public.user_notifications TO authenticated;

CREATE OR REPLACE FUNCTION public.end_mentor_batch_assignment(p_assignment_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_institution_id uuid;
  v_branch_id uuid;
  v_starts_at timestamptz;
BEGIN
  SELECT institution_id,branch_id,starts_at INTO v_institution_id,v_branch_id,v_starts_at
  FROM public.mentor_assignments WHERE id=p_assignment_id AND status='active' FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;
  IF NOT app_private.actor_has_role(v_institution_id,v_branch_id,ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION 'administrator_required' USING ERRCODE='42501';
  END IF;

  UPDATE public.mentor_assignments
  SET status='ended',ends_at=GREATEST(statement_timestamp(),v_starts_at+interval '1 microsecond'),
      updated_at=statement_timestamp()
  WHERE id=p_assignment_id AND status='active';

  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_institution_id,v_branch_id,auth.uid(),'academic.mentor.assignment_ended','mentor_assignments',p_assignment_id,gen_random_uuid(),'accepted');
  RETURN true;
END;
$$;
