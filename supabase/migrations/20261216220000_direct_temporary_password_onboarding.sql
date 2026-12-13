-- Revoke outstanding staff invitations so old emailed links cannot bypass direct credentials.
WITH revoked AS MATERIALIZED (
  UPDATE public.invitations
  SET status='revoked', revoked_at=statement_timestamp()
  WHERE requested_role IN ('admissions','finance','mentor','student')
    AND status IN ('delivery_pending','delivery_failed','sent')
  RETURNING id,institution_id,branch_id,requested_by,target_user_id,request_id,membership_id
),
revoke_memberships AS (
  UPDATE public.institution_memberships im
  SET status='revoked',revoked_at=statement_timestamp(),updated_at=statement_timestamp()
  FROM revoked r
  WHERE im.id=r.membership_id AND im.status='invited'
  RETURNING im.id
),
revoke_branch_memberships AS (
  UPDATE public.branch_memberships bm
  SET status='revoked',revoked_at=statement_timestamp(),updated_at=statement_timestamp()
  FROM revoked r
  WHERE bm.institution_membership_id=r.membership_id AND bm.status='invited'
  RETURNING bm.id
),
provisioning AS (
  INSERT INTO public.provisioning_events(
    institution_id,branch_id,actor_user_id,subject_user_id,invitation_id,event_type
  )
  SELECT institution_id,branch_id,requested_by,target_user_id,id,'invitation_revoked'
  FROM revoked
  RETURNING id
)
INSERT INTO public.audit_events(
  institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code
)
SELECT institution_id,branch_id,requested_by,'staff.invitation_revoked',
       'invitation',id,request_id,'rejected',NULL
FROM revoked
ON CONFLICT DO NOTHING;

-- Direct institution-managed credentials with mandatory first-login password change.
-- Accounts remain without active tenant membership until the first-login password
-- change is completed by the authenticated account owner.

CREATE TABLE IF NOT EXISTS app_private.staging_pending_user_provisioning (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid REFERENCES public.branches(id) ON DELETE RESTRICT,
  role public.app_role NOT NULL CHECK (role IN ('admin','admissions','finance','mentor','student')),
  display_name text NOT NULL CHECK (length(btrim(display_name)) BETWEEN 2 AND 120),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  expires_at timestamptz NOT NULL DEFAULT (statement_timestamp() + interval '7 days')
);

ALTER TABLE app_private.staging_pending_user_provisioning ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE app_private.staging_pending_user_provisioning FROM PUBLIC, anon, authenticated, service_role;
GRANT USAGE ON SCHEMA app_private TO service_role;

CREATE OR REPLACE FUNCTION app_private.create_pending_staging_user(
  p_user_id uuid,
  p_institution_id uuid,
  p_branch_id uuid,
  p_role public.app_role,
  p_display_name text,
  p_created_by uuid
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE v_login_id text;
BEGIN
  IF p_user_id IS NULL OR p_institution_id IS NULL OR p_created_by IS NULL
     OR p_role NOT IN ('admin','admissions','finance','mentor','student')
     OR length(btrim(coalesce(p_display_name,''))) NOT BETWEEN 2 AND 120 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='invalid pending provisioning request';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id=p_user_id
      AND u.email_confirmed_at IS NOT NULL
      AND u.raw_app_meta_data->>'must_change_password'='true'
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='temporary credential account is not ready';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.institutions i WHERE i.id=p_institution_id AND i.status='active') THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='institution is unavailable';
  END IF;
  IF p_role IN ('mentor','student') AND p_branch_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='mentor and student accounts require a branch';
  END IF;
  IF p_branch_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.branches b
    WHERE b.id=p_branch_id AND b.institution_id=p_institution_id AND b.status='active'
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='branch is not active in this institution';
  END IF;
  IF EXISTS (SELECT 1 FROM public.institution_memberships im WHERE im.institution_id=p_institution_id AND im.user_id=p_user_id) THEN
    RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='account already belongs to this institution';
  END IF;
  INSERT INTO app_private.staging_pending_user_provisioning(
    user_id,institution_id,branch_id,role,display_name,created_by
  ) VALUES (p_user_id,p_institution_id,p_branch_id,p_role,btrim(p_display_name),p_created_by);
  -- Allocate the Login ID while the account is still pending; the role trigger
  -- cannot run until after the user changes the temporary password.
  IF NOT EXISTS (SELECT 1 FROM app_private.user_login_ids l WHERE l.user_id=p_user_id) THEN
    LOOP
      v_login_id := 'EL-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12));
      BEGIN
        INSERT INTO app_private.user_login_ids(user_id,login_id)
        VALUES(p_user_id,v_login_id)
        ON CONFLICT(user_id) DO NOTHING;
        EXIT;
      EXCEPTION WHEN unique_violation THEN
        -- Retry if the randomly generated Login ID collides globally.
      END;
      EXIT WHEN EXISTS (SELECT 1 FROM app_private.user_login_ids l WHERE l.user_id=p_user_id);
    END LOOP;
  END IF;
  SELECT l.login_id INTO v_login_id FROM app_private.user_login_ids l WHERE l.user_id=p_user_id;
  IF v_login_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='55000', MESSAGE='login identifier was not generated';
  END IF;
  RETURN v_login_id;
END;
$$;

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

CREATE OR REPLACE FUNCTION app_private.get_staging_user_login_id(p_user_id uuid)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, app_private, pg_temp
AS $$
  SELECT l.login_id FROM app_private.user_login_ids l WHERE l.user_id=p_user_id
$$;

-- Public RPC wrappers are callable only with the service-role key held by Edge Functions.
CREATE OR REPLACE FUNCTION public.create_pending_staging_user(
  p_user_id uuid,p_institution_id uuid,p_branch_id uuid,p_role public.app_role,
  p_display_name text,p_created_by uuid
) RETURNS text
LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, pg_temp
AS 'SELECT app_private.create_pending_staging_user(p_user_id,p_institution_id,p_branch_id,p_role,p_display_name,p_created_by)';

CREATE OR REPLACE FUNCTION public.complete_staging_user_first_login(p_user_id uuid)
RETURNS jsonb
LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, pg_temp
AS 'SELECT app_private.complete_staging_user_first_login(p_user_id)';

CREATE OR REPLACE FUNCTION public.get_staging_user_login_id(p_user_id uuid)
RETURNS text
LANGUAGE sql SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, pg_temp
AS 'SELECT app_private.get_staging_user_login_id(p_user_id)';

REVOKE ALL ON FUNCTION app_private.create_pending_staging_user(uuid,uuid,uuid,public.app_role,text,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION app_private.complete_staging_user_first_login(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION app_private.get_staging_user_login_id(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION app_private.create_pending_staging_user(uuid,uuid,uuid,public.app_role,text,uuid) TO service_role;
GRANT EXECUTE ON FUNCTION app_private.complete_staging_user_first_login(uuid) TO service_role;
GRANT EXECUTE ON FUNCTION app_private.get_staging_user_login_id(uuid) TO service_role;

REVOKE ALL ON FUNCTION public.create_pending_staging_user(uuid,uuid,uuid,public.app_role,text,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.complete_staging_user_first_login(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_staging_user_login_id(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_pending_staging_user(uuid,uuid,uuid,public.app_role,text,uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.complete_staging_user_first_login(uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.get_staging_user_login_id(uuid) TO service_role;
