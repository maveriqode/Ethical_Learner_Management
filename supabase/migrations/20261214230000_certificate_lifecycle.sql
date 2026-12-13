-- Phase 1I: explicit administrator issue/revoke lifecycle for certificate drafts.

CREATE FUNCTION public.issue_learner_certificate(p_certificate_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_institution_id uuid;
  v_branch_id uuid;
  v_status text;
BEGIN
  SELECT institution_id,branch_id,status INTO v_institution_id,v_branch_id,v_status
  FROM public.learner_certificates WHERE id=p_certificate_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'certificate_not_found' USING ERRCODE='23503'; END IF;
  IF NOT app_private.actor_has_role(v_institution_id,v_branch_id,ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION 'administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_status<>'draft' THEN RAISE EXCEPTION 'certificate_not_in_draft' USING ERRCODE='23514'; END IF;

  UPDATE public.learner_certificates
  SET status='issued',issued_at=statement_timestamp(),issued_by=auth.uid()
  WHERE id=p_certificate_id;

  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_institution_id,v_branch_id,auth.uid(),'academic.certificate.issued','learner_certificates',p_certificate_id,gen_random_uuid(),'accepted');
  RETURN true;
END;
$$;

CREATE FUNCTION public.revoke_learner_certificate(p_certificate_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_institution_id uuid;
  v_branch_id uuid;
  v_status text;
BEGIN
  SELECT institution_id,branch_id,status INTO v_institution_id,v_branch_id,v_status
  FROM public.learner_certificates WHERE id=p_certificate_id FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;
  IF NOT app_private.actor_has_role(v_institution_id,v_branch_id,ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION 'administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_status<>'issued' THEN RAISE EXCEPTION 'only_issued_certificates_can_be_revoked' USING ERRCODE='23514'; END IF;

  UPDATE public.learner_certificates SET status='revoked' WHERE id=p_certificate_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_institution_id,v_branch_id,auth.uid(),'academic.certificate.revoked','learner_certificates',p_certificate_id,gen_random_uuid(),'accepted');
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.issue_learner_certificate(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.revoke_learner_certificate(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.issue_learner_certificate(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.revoke_learner_certificate(uuid) TO authenticated;
