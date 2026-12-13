-- Phase 1K: branch-scoped batch creation through a role-checked audited RPC.

CREATE FUNCTION public.create_academic_batch(
  p_institution_id uuid,
  p_branch_id uuid,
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
  IF NOT app_private.actor_has_role(p_institution_id,p_branch_id,ARRAY['admin','admissions']::public.app_role[]) THEN
    RAISE EXCEPTION 'admissions_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF length(btrim(p_code)) NOT BETWEEN 1 AND 80 OR length(btrim(p_display_name)) NOT BETWEEN 1 AND 160 THEN
    RAISE EXCEPTION 'invalid_batch_details' USING ERRCODE='22023';
  END IF;

  INSERT INTO public.batches(institution_id,branch_id,code,display_name,status)
  VALUES(p_institution_id,p_branch_id,btrim(p_code),btrim(p_display_name),'active')
  RETURNING id INTO v_batch_id;

  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(p_institution_id,p_branch_id,auth.uid(),'academic.batch.created','batches',v_batch_id,gen_random_uuid(),'accepted');
  RETURN v_batch_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_academic_batch(uuid,uuid,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_academic_batch(uuid,uuid,text,text) TO authenticated;
