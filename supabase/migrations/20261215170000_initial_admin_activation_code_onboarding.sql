-- First Institution Admin onboarding without invitation redirects.
-- Activation codes are high-entropy, single-use secrets; only SHA-256 hashes are stored.

CREATE TABLE app_private.initial_admin_activations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL UNIQUE,
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  target_email text NOT NULL CHECK (
    target_email = lower(btrim(target_email))
    AND length(target_email) BETWEEN 3 AND 254
  ),
  activation_code_hash text NOT NULL CHECK (activation_code_hash ~ '^[a-f0-9]{64}$'),
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'activated', 'expired', 'revoked', 'locked')),
  existing_auth_account boolean NOT NULL DEFAULT false,
  attempt_count integer NOT NULL DEFAULT 0 CHECK (attempt_count BETWEEN 0 AND 5),
  otp_request_count integer NOT NULL DEFAULT 0 CHECK (otp_request_count BETWEEN 0 AND 5),
  last_otp_requested_at timestamptz,
  expires_at timestamptz NOT NULL DEFAULT (statement_timestamp() + interval '24 hours'),
  activated_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  membership_id uuid REFERENCES public.institution_memberships(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  activated_at timestamptz,
  CONSTRAINT initial_admin_activation_state_check CHECK (
    (status <> 'activated' OR (activated_by IS NOT NULL AND membership_id IS NOT NULL AND activated_at IS NOT NULL))
  )
);

CREATE UNIQUE INDEX initial_admin_one_pending_activation_per_institution
  ON app_private.initial_admin_activations (institution_id)
  WHERE status = 'pending';
CREATE INDEX initial_admin_activation_expiry_idx
  ON app_private.initial_admin_activations (expires_at)
  WHERE status = 'pending';

ALTER TABLE app_private.initial_admin_activations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE app_private.initial_admin_activations FROM PUBLIC, anon, authenticated, service_role;

-- The old first-admin email invitation RPCs are no longer an allowed provisioning path.
REVOKE ALL ON FUNCTION public.request_initial_admin_invitation(uuid, uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.record_initial_admin_invitation_delivery(uuid, uuid, text) FROM PUBLIC, anon, authenticated;

-- Revoke outstanding first-admin invitations already created in staging.
WITH revoked AS MATERIALIZED (
  UPDATE public.invitations
  SET status = 'revoked', revoked_at = statement_timestamp()
  WHERE requested_role = 'admin'
    AND status IN ('delivery_pending', 'sent')
  RETURNING id, institution_id, branch_id, requested_by, target_user_id, request_id, membership_id
),
revoke_memberships AS (
  UPDATE public.institution_memberships im
  SET status = 'revoked', revoked_at = statement_timestamp(), updated_at = statement_timestamp()
  FROM revoked r
  WHERE im.id = r.membership_id AND im.status = 'invited'
  RETURNING im.id
),
revoke_branch_memberships AS (
  UPDATE public.branch_memberships bm
  SET status = 'revoked', revoked_at = statement_timestamp(), updated_at = statement_timestamp()
  FROM revoked r
  WHERE bm.institution_membership_id = r.membership_id AND bm.status = 'invited'
  RETURNING bm.id
),
provisioning AS (
  INSERT INTO public.provisioning_events (
    institution_id, branch_id, actor_user_id, subject_user_id, invitation_id, event_type
  )
  SELECT institution_id, branch_id, requested_by, target_user_id, id, 'invitation_revoked'
  FROM revoked
  RETURNING id
)
INSERT INTO public.audit_events (
  institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code
)
SELECT institution_id, branch_id, requested_by, 'initial_admin.invitation_revoked',
       'invitation', id, request_id, 'rejected', 'replaced_by_activation_code'
FROM revoked
ON CONFLICT DO NOTHING;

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

  IF v_existing_user_id IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.institution_memberships im
    WHERE im.institution_id = p_institution_id AND im.user_id = v_existing_user_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '23505', MESSAGE = 'target already has an institution membership';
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

  RETURN jsonb_build_object(
    'activationId', v_activation_id,
    'expiresAt', v_expires_at
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.prepare_initial_admin_activation(
  p_activation_id uuid,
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
  v_activation app_private.initial_admin_activations%ROWTYPE;
  v_email text := lower(btrim(p_target_email));
  v_now timestamptz := statement_timestamp();
BEGIN
  SELECT a.* INTO v_activation
  FROM app_private.initial_admin_activations a
  WHERE a.id = p_activation_id
  FOR UPDATE;

  IF NOT FOUND OR v_activation.status <> 'pending' THEN
    RETURN NULL;
  END IF;

  IF v_activation.expires_at <= v_now THEN
    UPDATE app_private.initial_admin_activations SET status = 'expired' WHERE id = v_activation.id;
    RETURN NULL;
  END IF;

  IF v_email IS DISTINCT FROM v_activation.target_email
     OR p_activation_code_hash IS NULL
     OR p_activation_code_hash !~ '^[a-f0-9]{64}$'
     OR v_activation.activation_code_hash <> p_activation_code_hash THEN
    UPDATE app_private.initial_admin_activations
    SET attempt_count = least(attempt_count + 1, 5),
        status = CASE WHEN attempt_count + 1 >= 5 THEN 'locked' ELSE status END
    WHERE id = v_activation.id;
    RETURN NULL;
  END IF;

  IF v_activation.otp_request_count >= 5 THEN
    UPDATE app_private.initial_admin_activations SET status = 'locked' WHERE id = v_activation.id;
    RETURN NULL;
  END IF;
  IF v_activation.last_otp_requested_at IS NOT NULL
     AND v_activation.last_otp_requested_at > v_now - interval '60 seconds' THEN
    RETURN NULL;
  END IF;

  UPDATE app_private.initial_admin_activations
  SET otp_request_count = otp_request_count + 1,
      last_otp_requested_at = v_now
  WHERE id = v_activation.id;

  RETURN jsonb_build_object('needsPasswordSetup', NOT v_activation.existing_auth_account);
END;
$$;

CREATE OR REPLACE FUNCTION public.get_initial_admin_activation_context(p_activation_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_email text;
  v_activation app_private.initial_admin_activations%ROWTYPE;
  v_institution_name text;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'authenticated actor required';
  END IF;

  SELECT lower(u.email) INTO v_email
  FROM auth.users u
  WHERE u.id = v_actor AND u.email_confirmed_at IS NOT NULL;

  IF v_email IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'verified email is required';
  END IF;

  SELECT a.* INTO v_activation
  FROM app_private.initial_admin_activations a
  WHERE a.id = p_activation_id
    AND a.target_email = v_email
    AND a.status = 'pending'
    AND a.expires_at > statement_timestamp();

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'activation is unavailable';
  END IF;

  SELECT i.display_name INTO v_institution_name
  FROM public.institutions i
  WHERE i.id = v_activation.institution_id AND i.status = 'active';

  IF v_institution_name IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'institution is unavailable';
  END IF;

  RETURN jsonb_build_object(
    'institutionName', v_institution_name,
    'needsPasswordSetup', NOT v_activation.existing_auth_account
  );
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
  v_assignment_id uuid;
  v_login_id text;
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

  IF EXISTS (
    SELECT 1 FROM public.institution_memberships im
    WHERE im.institution_id = v_activation.institution_id AND im.user_id = v_actor
  ) THEN
    UPDATE app_private.initial_admin_activations SET status = 'revoked' WHERE id = v_activation.id;
    INSERT INTO public.audit_events (
      institution_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code
    ) VALUES (
      v_activation.institution_id, v_actor, 'initial_admin.activation_rejected',
      'admin_activation', v_activation.id, v_activation.request_id, 'rejected', 'already_member'
    ) ON CONFLICT DO NOTHING;
    RETURN jsonb_build_object('status', 'already_member');
  END IF;

  INSERT INTO public.user_profiles (user_id)
  VALUES (v_actor)
  ON CONFLICT (user_id) DO NOTHING;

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

  UPDATE app_private.initial_admin_activations
  SET status = 'activated', activated_by = v_actor,
      membership_id = v_membership_id, activated_at = v_now
  WHERE id = v_activation.id;

  SELECT l.login_id INTO v_login_id
  FROM app_private.user_login_ids l
  WHERE l.user_id = v_actor;

  INSERT INTO public.audit_events (
    institution_id, actor_user_id, action, entity_type, entity_id, request_id, outcome
  ) VALUES
    (v_activation.institution_id, v_actor, 'initial_admin.activation_accepted',
     'admin_activation', v_activation.id, v_activation.request_id, 'accepted'),
    (v_activation.institution_id, v_actor, 'role_assignment.created',
     'role_assignment', v_assignment_id, v_activation.request_id, 'accepted');

  RETURN jsonb_build_object(
    'status', 'activated',
    'membershipId', v_membership_id,
    'loginId', v_login_id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_initial_admin_activation(uuid, uuid, text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.prepare_initial_admin_activation(uuid, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_initial_admin_activation_context(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.activate_initial_admin(uuid, text) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.create_initial_admin_activation(uuid, uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.prepare_initial_admin_activation(uuid, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.get_initial_admin_activation_context(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.activate_initial_admin(uuid, text) TO authenticated;
