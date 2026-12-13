-- Ensure every audit event has a unique request identifier.
-- audit_events uses NULLS NOT DISTINCT across request_id/action/entity/entity_id.

CREATE OR REPLACE FUNCTION public.update_institution_workspace_settings(
  p_institution_id uuid, p_display_name text, p_timezone text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_display_name text := btrim(COALESCE(p_display_name, ''));
  v_timezone text := btrim(COALESCE(p_timezone, ''));
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501'; END IF;
  IF NOT app_private.actor_has_role(p_institution_id,NULL,ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION 'institution_admin_required' USING ERRCODE = '42501';
  END IF;
  IF p_institution_id IS NULL OR length(v_display_name) NOT BETWEEN 1 AND 160 OR length(v_timezone) NOT BETWEEN 1 AND 80 THEN
    RAISE EXCEPTION 'invalid_institution_settings' USING ERRCODE = '22023';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_timezone_names AS tz WHERE tz.name = v_timezone) THEN
    RAISE EXCEPTION 'invalid_timezone' USING ERRCODE = '22023';
  END IF;
  UPDATE public.institutions
     SET display_name=v_display_name, timezone=v_timezone, updated_at=statement_timestamp()
   WHERE id=p_institution_id AND status<>'closed';
  IF NOT FOUND THEN RAISE EXCEPTION 'institution_not_found_or_closed' USING ERRCODE = '22023'; END IF;
  INSERT INTO public.audit_events(institution_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
  VALUES(p_institution_id,v_actor,'institution.settings_updated','institution',p_institution_id,gen_random_uuid(),'accepted','settings_updated');
END;
$$;
REVOKE ALL ON FUNCTION public.update_institution_workspace_settings(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.update_institution_workspace_settings(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.set_course_status(p_course_id uuid,p_status text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE v_course public.courses%ROWTYPE; v_actor uuid := auth.uid();
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION 'authentication_required' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_course FROM public.courses WHERE id=p_course_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'course_not_found' USING ERRCODE='P0002'; END IF;
  IF NOT app_private.actor_has_role(v_course.institution_id,v_course.branch_id,ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION 'institution_admin_required' USING ERRCODE='42501';
  END IF;
  IF p_status NOT IN ('draft','active','archived') THEN RAISE EXCEPTION 'invalid_course_status' USING ERRCODE='22023'; END IF;
  IF p_status=v_course.status THEN RETURN v_course.status; END IF;
  IF NOT ((v_course.status='draft' AND p_status IN ('active','archived')) OR (v_course.status='active' AND p_status='archived')) THEN
    RAISE EXCEPTION 'invalid_course_status_transition' USING ERRCODE='55000';
  END IF;
  UPDATE public.courses SET status=p_status,updated_at=statement_timestamp() WHERE id=p_course_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
  VALUES(v_course.institution_id,v_course.branch_id,v_actor,'course.status_updated','course',p_course_id,gen_random_uuid(),'accepted','status_updated');
  RETURN p_status;
END;
$$;
REVOKE ALL ON FUNCTION public.set_course_status(uuid,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.set_course_status(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.set_academic_batch_status(p_batch_id uuid,p_status text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE v_batch public.batches%ROWTYPE; v_actor uuid := auth.uid();
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION 'authentication_required' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_batch FROM public.batches WHERE id=p_batch_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'batch_not_found' USING ERRCODE='P0002'; END IF;
  IF NOT app_private.actor_has_role(v_batch.institution_id,v_batch.branch_id,ARRAY['admin','admissions']::public.app_role[]) THEN
    RAISE EXCEPTION 'admissions_or_admin_role_required' USING ERRCODE='42501';
  END IF;
  IF p_status NOT IN ('draft','active','completed','cancelled') THEN RAISE EXCEPTION 'invalid_batch_status' USING ERRCODE='22023'; END IF;
  IF p_status=v_batch.status THEN RETURN v_batch.status; END IF;
  IF NOT ((v_batch.status='draft' AND p_status IN ('active','cancelled')) OR (v_batch.status='active' AND p_status IN ('completed','cancelled'))) THEN
    RAISE EXCEPTION 'invalid_batch_status_transition' USING ERRCODE='55000';
  END IF;
  IF p_status='cancelled' AND EXISTS(
    SELECT 1 FROM public.enrollments e
    WHERE e.institution_id=v_batch.institution_id AND e.branch_id=v_batch.branch_id
      AND e.batch_id=v_batch.id AND e.status='active'
  ) THEN RAISE EXCEPTION 'batch_has_active_enrollments' USING ERRCODE='55000'; END IF;
  UPDATE public.batches SET status=p_status,updated_at=statement_timestamp() WHERE id=p_batch_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
  VALUES(v_batch.institution_id,v_batch.branch_id,v_actor,'batch.status_updated','batch',p_batch_id,gen_random_uuid(),'accepted','status_updated');
  RETURN p_status;
END;
$$;
REVOKE ALL ON FUNCTION public.set_academic_batch_status(uuid,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.set_academic_batch_status(uuid,text) TO authenticated;
