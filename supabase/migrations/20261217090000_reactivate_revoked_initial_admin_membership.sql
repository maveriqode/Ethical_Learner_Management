-- Permit safe re-onboarding of a previously revoked initial Institution Admin.
-- Active, invited and suspended memberships remain blocked; only a revoked
-- membership and its matching revoked admin assignment may be reactivated.
CREATE OR REPLACE FUNCTION public.create_initial_admin_activation(
  p_request_id uuid,
  p_institution_id uuid,
  p_target_email text,
  p_activation_code_hash text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_email text := lower(btrim(p_target_email));
  v_existing_user_id uuid;
  v_existing_auth_account boolean := false;
  v_activation_id uuid;
  v_expires_at timestamptz;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'authenticated actor required';
  END IF;
  IF NOT app_private.actor_is_super_admin() THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'platform super admin required';
  END IF;
  IF p_request_id IS NULL OR p_institution_id IS NULL
     OR v_email IS NULL OR length(v_email) NOT BETWEEN 3 AND 254
     OR v_email !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'
     OR p_activation_code_hash IS NULL
     OR p_activation_code_hash !~ '^[a-f0-9]{64}$' THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid initial administrator activation request';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(p_institution_id::text, 0));

  IF NOT EXISTS (
    SELECT 1 FROM public.institutions i
    WHERE i.id = p_institution_id AND i.status = 'active'
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'institution is not active';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.role_assignments ra
    WHERE ra.institution_id = p_institution_id
      AND ra.role = 'admin' AND ra.scope_type = 'institution' AND ra.status = 'active'
      AND ra.starts_at <= statement_timestamp()
      AND (ra.ends_at IS NULL OR ra.ends_at > statement_timestamp())
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '23505', MESSAGE = 'institution already has an active administrator';
  END IF;

  SELECT u.id,
         (u.email_confirmed_at IS NOT NULL AND coalesce(u.encrypted_password, '') <> '')
    INTO v_existing_user_id, v_existing_auth_account
  FROM auth.users u
  WHERE lower(u.email) = v_email
  ORDER BY u.created_at
  LIMIT 1;
  v_existing_auth_account := coalesce(v_existing_auth_account, false);

  IF v_existing_user_id IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.role_assignments ra
    WHERE ra.user_id = v_existing_user_id
      AND ra.role = 'super_admin' AND ra.scope_type = 'platform'
      AND ra.status = 'active'
      AND ra.starts_at <= statement_timestamp()
      AND (ra.ends_at IS NULL OR ra.ends_at > statement_timestamp())
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'platform super admin cannot be an initial tenant administrator';
  END IF;

  -- A revoked membership is eligible for re-onboarding. Active, invited and
  -- suspended memberships are deliberately not silently reactivated.
  IF v_existing_user_id IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.institution_memberships im
    WHERE im.institution_id = p_institution_id
      AND im.user_id = v_existing_user_id
      AND im.status <> 'revoked'
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '23505', MESSAGE = 'target already has a non-revoked institution membership';
  END IF;

  WITH revoked AS (
    UPDATE app_private.initial_admin_activations
    SET status = 'revoked'
    WHERE institution_id = p_institution_id AND status = 'pending'
    RETURNING id, request_id
  )
  INSERT INTO public.audit_events (
    institution_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code
  )
  SELECT p_institution_id, v_actor, 'initial_admin.activation_revoked',
         'admin_activation', id, request_id, 'rejected', 'replaced_by_new_code'
  FROM revoked
  ON CONFLICT DO NOTHING;

  INSERT INTO app_private.initial_admin_activations (
    request_id, institution_id, target_email, activation_code_hash,
    requested_by, existing_auth_account
  ) VALUES (
    p_request_id, p_institution_id, v_email, p_activation_code_hash,
    v_actor, v_existing_auth_account
  )
  RETURNING id, expires_at INTO v_activation_id, v_expires_at;

  INSERT INTO public.audit_events (
    institution_id, actor_user_id, action, entity_type, entity_id, request_id, outcome
  ) VALUES (
    p_institution_id, v_actor, 'initial_admin.activation_created',
    'admin_activation', v_activation_id, p_request_id, 'accepted'
  );

  RETURN jsonb_build_object('activationId', v_activation_id, 'expiresAt', v_expires_at);
END;
$$;

CREATE OR REPLACE FUNCTION public.activate_initial_admin(
  p_activation_id uuid,
  p_activation_code_hash text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_activation app_private.initial_admin_activations%ROWTYPE;
  v_email text;
  v_encrypted_password text;
  v_membership_id uuid;
  v_membership_status text;
  v_assignment_id uuid;
  v_assignment_status text;
  v_login_id text;
  v_membership_reactivated boolean := false;
  v_assignment_reactivated boolean := false;
  v_now timestamptz := statement_timestamp();
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'authenticated actor required';
  END IF;

  SELECT a.* INTO v_activation
  FROM app_private.initial_admin_activations a
  WHERE a.id = p_activation_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'rejected');
  END IF;

  IF v_activation.status = 'activated' AND v_activation.activated_by = v_actor THEN
    SELECT l.login_id INTO v_login_id FROM app_private.user_login_ids l WHERE l.user_id = v_actor;
    RETURN jsonb_build_object('status', 'already_used', 'loginId', v_login_id);
  END IF;

  IF v_activation.status <> 'pending' THEN
    RETURN jsonb_build_object('status', v_activation.status);
  END IF;

  IF v_activation.expires_at <= v_now THEN
    UPDATE app_private.initial_admin_activations SET status = 'expired' WHERE id = v_activation.id;
    INSERT INTO public.audit_events (
      institution_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code
    ) VALUES (
      v_activation.institution_id, v_actor, 'initial_admin.activation_expired',
      'admin_activation', v_activation.id, v_activation.request_id, 'rejected', 'expired'
    ) ON CONFLICT DO NOTHING;
    RETURN jsonb_build_object('status', 'expired');
  END IF;

  SELECT lower(u.email), u.encrypted_password
  INTO v_email, v_encrypted_password
  FROM auth.users u
  WHERE u.id = v_actor AND u.email_confirmed_at IS NOT NULL;

  IF v_email IS NULL OR v_email <> v_activation.target_email THEN
    RETURN jsonb_build_object('status', 'rejected');
  END IF;

  IF p_activation_code_hash IS NULL
     OR p_activation_code_hash !~ '^[a-f0-9]{64}$'
     OR v_activation.activation_code_hash <> p_activation_code_hash THEN
    UPDATE app_private.initial_admin_activations
    SET attempt_count = least(attempt_count + 1, 5),
        status = CASE WHEN attempt_count + 1 >= 5 THEN 'locked' ELSE status END
    WHERE id = v_activation.id;
    RETURN jsonb_build_object('status', 'rejected');
  END IF;

  IF coalesce(v_encrypted_password, '') = '' THEN
    RETURN jsonb_build_object('status', 'password_required');
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.institutions i
    WHERE i.id = v_activation.institution_id AND i.status = 'active'
  ) THEN
    RETURN jsonb_build_object('status', 'institution_inactive');
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.role_assignments ra
    WHERE ra.institution_id = v_activation.institution_id
      AND ra.role = 'admin' AND ra.scope_type = 'institution' AND ra.status = 'active'
      AND ra.starts_at <= v_now
      AND (ra.ends_at IS NULL OR ra.ends_at > v_now)
  ) THEN
    UPDATE app_private.initial_admin_activations SET status = 'revoked' WHERE id = v_activation.id;
    INSERT INTO public.audit_events (
      institution_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code
    ) VALUES (
      v_activation.institution_id, v_actor, 'initial_admin.activation_rejected',
      'admin_activation', v_activation.id, v_activation.request_id, 'rejected', 'administrator_already_assigned'
    ) ON CONFLICT DO NOTHING;
    RETURN jsonb_build_object('status', 'administrator_already_assigned');
  END IF;

  -- Lock and inspect the existing membership. Only a previously revoked
  -- membership can be reused; suspended/invited memberships require review.
  SELECT im.id, im.status
  INTO v_membership_id, v_membership_status
  FROM public.institution_memberships im
  WHERE im.institution_id = v_activation.institution_id
    AND im.user_id = v_actor
  FOR UPDATE;

  IF FOUND THEN
    IF v_membership_status <> 'revoked' THEN
      UPDATE app_private.initial_admin_activations SET status = 'revoked' WHERE id = v_activation.id;
      INSERT INTO public.audit_events (
        institution_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code
      ) VALUES (
        v_activation.institution_id, v_actor, 'initial_admin.activation_rejected',
        'admin_activation', v_activation.id, v_activation.request_id, 'rejected', 'membership_requires_review'
      ) ON CONFLICT DO NOTHING;
      RETURN jsonb_build_object('status', 'already_member');
    END IF;

    SELECT ra.id, ra.status
    INTO v_assignment_id, v_assignment_status
    FROM public.role_assignments ra
    WHERE ra.user_id = v_actor
      AND ra.role = 'admin'
      AND ra.scope_type = 'institution'
      AND ra.institution_id = v_activation.institution_id
      AND ra.branch_id IS NULL
      AND ra.institution_membership_id = v_membership_id
    FOR UPDATE;

    IF FOUND AND v_assignment_status <> 'revoked' THEN
      UPDATE app_private.initial_admin_activations SET status = 'revoked' WHERE id = v_activation.id;
      INSERT INTO public.audit_events (
        institution_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code
      ) VALUES (
        v_activation.institution_id, v_actor, 'initial_admin.activation_rejected',
        'admin_activation', v_activation.id, v_activation.request_id, 'rejected', 'admin_assignment_requires_review'
      ) ON CONFLICT DO NOTHING;
      RETURN jsonb_build_object('status', 'administrator_assignment_requires_review');
    END IF;

    UPDATE public.institution_memberships
    SET status = 'active', activated_at = v_now, suspended_at = NULL,
        revoked_at = NULL, updated_at = v_now
    WHERE id = v_membership_id;

    v_membership_reactivated := true;

    IF v_assignment_id IS NOT NULL THEN
      UPDATE public.role_assignments
      SET status = 'active', starts_at = v_now, ends_at = NULL,
          assigned_by = v_activation.requested_by, updated_at = v_now
      WHERE id = v_assignment_id
      RETURNING id INTO v_assignment_id;
      v_assignment_reactivated := true;
    ELSE
      INSERT INTO public.role_assignments (
        user_id, role, scope_type, institution_id, branch_id,
        institution_membership_id, status, starts_at, assigned_by
      ) VALUES (
        v_actor, 'admin', 'institution', v_activation.institution_id, NULL,
        v_membership_id, 'active', v_now, v_activation.requested_by
      ) RETURNING id INTO v_assignment_id;
    END IF;
  ELSE
    INSERT INTO public.institution_memberships (
      institution_id, user_id, status, activated_at
    ) VALUES (
      v_activation.institution_id, v_actor, 'active', v_now
    ) RETURNING id INTO v_membership_id;

    INSERT INTO public.role_assignments (
      user_id, role, scope_type, institution_id, branch_id,
      institution_membership_id, status, starts_at, assigned_by
    ) VALUES (
      v_actor, 'admin', 'institution', v_activation.institution_id, NULL,
      v_membership_id, 'active', v_now, v_activation.requested_by
    ) RETURNING id INTO v_assignment_id;
  END IF;

  UPDATE app_private.initial_admin_activations
  SET status = 'activated', activated_by = v_actor,
      membership_id = v_membership_id, activated_at = v_now
  WHERE id = v_activation.id;

  SELECT l.login_id INTO v_login_id
  FROM app_private.user_login_ids l
  WHERE l.user_id = v_actor;

  INSERT INTO public.audit_events (
    institution_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code
  ) VALUES
    (v_activation.institution_id, v_actor, 'initial_admin.activation_accepted',
     'admin_activation', v_activation.id, v_activation.request_id, 'accepted',
     CASE WHEN v_membership_reactivated THEN 'revoked_membership_reactivated' ELSE NULL END),
    (v_activation.institution_id, v_actor,
     CASE WHEN v_assignment_reactivated THEN 'role_assignment.reactivated' ELSE 'role_assignment.created' END,
     'role_assignment', v_assignment_id, v_activation.request_id, 'accepted', NULL);

  RETURN jsonb_build_object(
    'status', 'activated',
    'membershipId', v_membership_id,
    'loginId', v_login_id
  );
END;
$$;

-- Preserve the existing narrow caller grants and private activation-code storage.
REVOKE ALL ON FUNCTION public.create_initial_admin_activation(uuid, uuid, text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.activate_initial_admin(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_initial_admin_activation(uuid, uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.activate_initial_admin(uuid, text) TO authenticated;
