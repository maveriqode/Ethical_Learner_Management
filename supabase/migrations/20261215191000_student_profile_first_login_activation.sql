-- Ensure direct-provisioned student accounts receive their academic profile
-- at first-login activation. Also repair already-activated student accounts
-- that were missing the profile row. This migration is staging-safe and
-- preserves institution/branch scoping.

CREATE OR REPLACE FUNCTION app_private.complete_staging_user_first_login(p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'app_private', 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_pending app_private.staging_pending_user_provisioning%ROWTYPE;
  v_membership_id uuid;
  v_assignment_id uuid;
  v_now timestamptz := statement_timestamp();
  v_login_id text;
BEGIN
  SELECT * INTO v_pending
  FROM app_private.staging_pending_user_provisioning
  WHERE user_id=p_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    SELECT l.login_id INTO v_login_id FROM app_private.user_login_ids l WHERE l.user_id=p_user_id;
    IF v_login_id IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.institution_memberships im
      JOIN public.role_assignments ra ON ra.institution_membership_id=im.id AND ra.user_id=im.user_id
      WHERE im.user_id=p_user_id AND im.status='active' AND ra.status='active'
    ) THEN
      RETURN jsonb_build_object('status','already_activated','loginId',v_login_id);
    END IF;
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='pending account setup is unavailable';
  END IF;

  IF v_pending.expires_at<=v_now THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='pending account setup has expired';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id=p_user_id AND u.raw_app_meta_data->>'must_change_password'='true'
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='first-login password setup is not required';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.institution_memberships im
    WHERE im.institution_id=v_pending.institution_id AND im.user_id=p_user_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='account already belongs to this institution';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.institutions i
    WHERE i.id=v_pending.institution_id AND i.status='active'
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='institution is unavailable';
  END IF;
  IF v_pending.branch_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.branches b
    WHERE b.id=v_pending.branch_id
      AND b.institution_id=v_pending.institution_id
      AND b.status='active'
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='branch is unavailable';
  END IF;

  INSERT INTO public.user_profiles(user_id,display_name)
  VALUES(p_user_id,v_pending.display_name)
  ON CONFLICT(user_id) DO UPDATE
    SET display_name=excluded.display_name,updated_at=v_now;

  INSERT INTO public.institution_memberships(institution_id,user_id,status,activated_at)
  VALUES(v_pending.institution_id,p_user_id,'active',v_now)
  RETURNING id INTO v_membership_id;

  IF v_pending.branch_id IS NOT NULL THEN
    INSERT INTO public.branch_memberships(
      institution_id,branch_id,institution_membership_id,user_id,status,activated_at
    ) VALUES(
      v_pending.institution_id,v_pending.branch_id,v_membership_id,p_user_id,'active',v_now
    );
  END IF;

  INSERT INTO public.role_assignments(
    user_id,role,scope_type,institution_id,branch_id,institution_membership_id,
    status,starts_at,assigned_by
  ) VALUES(
    p_user_id,v_pending.role,
    CASE WHEN v_pending.branch_id IS NULL THEN 'institution' ELSE 'branch' END,
    v_pending.institution_id,v_pending.branch_id,v_membership_id,
    'active',v_now,v_pending.created_by
  ) RETURNING id INTO v_assignment_id;

  IF v_pending.role='student' THEN
    INSERT INTO public.student_profiles(
      institution_id,branch_id,user_id,display_name,status
    ) VALUES(
      v_pending.institution_id,v_pending.branch_id,p_user_id,v_pending.display_name,'active'
    )
    ON CONFLICT (institution_id,user_id) WHERE user_id IS NOT NULL
    DO UPDATE SET
      branch_id=excluded.branch_id,
      display_name=excluded.display_name,
      status='active',
      updated_at=v_now;
  END IF;

  SELECT l.login_id INTO v_login_id
  FROM app_private.user_login_ids l WHERE l.user_id=p_user_id;

  INSERT INTO public.audit_events(
    institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code
  ) VALUES(
    v_pending.institution_id,v_pending.branch_id,v_pending.created_by,
    'staging.user_first_login_activated','role_assignment',v_assignment_id,
    gen_random_uuid(),'accepted',NULL
  );

  DELETE FROM app_private.staging_pending_user_provisioning WHERE user_id=p_user_id;
  RETURN jsonb_build_object(
    'status','activated','loginId',v_login_id,'membershipId',v_membership_id
  );
END;
$function$;

REVOKE ALL ON FUNCTION app_private.complete_staging_user_first_login(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION app_private.complete_staging_user_first_login(uuid) TO service_role;

-- Repair student accounts that completed first-login activation before this fix.
INSERT INTO public.student_profiles(
  institution_id,branch_id,user_id,display_name,status
)
SELECT
  ra.institution_id,
  ra.branch_id,
  ra.user_id,
  COALESCE(
    NULLIF(btrim(up.display_name),''),
    NULLIF(btrim(u.raw_user_meta_data->>'display_name'),''),
    'Learner'
  ),
  'active'
FROM public.role_assignments ra
JOIN public.institution_memberships im
  ON im.id=ra.institution_membership_id
 AND im.institution_id=ra.institution_id
 AND im.user_id=ra.user_id
JOIN auth.users u ON u.id=ra.user_id
LEFT JOIN public.user_profiles up ON up.user_id=ra.user_id
WHERE ra.role='student'
  AND ra.status='active'
  AND im.status='active'
  AND NOT EXISTS (
    SELECT 1 FROM public.student_profiles sp
    WHERE sp.institution_id=ra.institution_id
      AND sp.user_id=ra.user_id
  )
ON CONFLICT (institution_id,user_id) WHERE user_id IS NOT NULL
DO NOTHING;
