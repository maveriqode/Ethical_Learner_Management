-- Platform audit visibility and institution workspace settings.
-- Super Admin receives a narrow audit-only read path; tenant data remains isolated.
-- Institution settings are changed only through an audited, role-checked RPC.

DROP POLICY IF EXISTS audit_events_platform_read ON public.audit_events;
CREATE POLICY audit_events_platform_read
  ON public.audit_events
  FOR SELECT
  TO authenticated
  USING (app_private.actor_is_super_admin());

CREATE OR REPLACE FUNCTION public.update_institution_workspace_settings(
  p_institution_id uuid,
  p_display_name text,
  p_timezone text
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
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;

  IF NOT app_private.actor_has_role(
    p_institution_id,
    NULL,
    ARRAY['admin']::public.app_role[]
  ) THEN
    RAISE EXCEPTION 'institution_admin_required' USING ERRCODE = '42501';
  END IF;

  IF p_institution_id IS NULL
     OR length(v_display_name) NOT BETWEEN 1 AND 160
     OR length(v_timezone) NOT BETWEEN 1 AND 80 THEN
    RAISE EXCEPTION 'invalid_institution_settings' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_timezone_names AS tz WHERE tz.name = v_timezone
  ) THEN
    RAISE EXCEPTION 'invalid_timezone' USING ERRCODE = '22023';
  END IF;

  UPDATE public.institutions
     SET display_name = v_display_name,
         timezone = v_timezone,
         updated_at = statement_timestamp()
   WHERE id = p_institution_id
     AND status <> 'closed';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'institution_not_found_or_closed' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.audit_events (
    institution_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code
  ) VALUES (
    p_institution_id, v_actor, 'institution.settings_updated', 'institution',
    p_institution_id, gen_random_uuid(), 'accepted', 'settings_updated'
  );
END;
$$;

REVOKE ALL ON FUNCTION public.update_institution_workspace_settings(uuid, text, text)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.update_institution_workspace_settings(uuid, text, text)
  TO authenticated;
