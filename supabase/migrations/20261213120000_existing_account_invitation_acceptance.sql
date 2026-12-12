-- Existing confirmed Auth accounts can accept an admin-created invitation without
-- an Auth Admin user lookup or client-supplied user id. auth.uid() and the
-- confirmed auth.users.email are the identity proof. No role value is accepted.
CREATE FUNCTION public.get_invitation_context(p_invitation_id uuid)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
  SELECT jsonb_build_object(
    'invitationId', i.id,
    'status', i.status,
    'expiresAt', i.expires_at,
    'institutionName', inst.display_name,
    'role', i.requested_role,
    'scope', i.scope_type,
    'branchName', b.display_name
  )
  FROM public.invitations i
  JOIN public.institutions inst ON inst.id = i.institution_id
  LEFT JOIN public.branches b ON b.id = i.branch_id AND b.institution_id = i.institution_id
  JOIN auth.users u ON u.id = auth.uid()
  WHERE i.id = p_invitation_id
    AND u.email_confirmed_at IS NOT NULL
    AND lower(u.email) = i.target_email
    AND i.status IN ('delivery_pending', 'sent', 'accepted', 'expired', 'revoked', 'delivery_failed')
$$;

CREATE FUNCTION public.accept_invitation_by_identity(p_invitation_id uuid)
RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_email text;
  v_inv public.invitations%ROWTYPE;
  v_membership_id uuid;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'authenticated actor required';
  END IF;
  SELECT lower(u.email) INTO v_email FROM auth.users u
  WHERE u.id = v_actor AND u.email_confirmed_at IS NOT NULL;
  IF v_email IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'confirmed email is required';
  END IF;

  SELECT i.* INTO v_inv FROM public.invitations i
  WHERE i.id = p_invitation_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('status', 'rejected');
  END IF;
  IF v_inv.target_email <> v_email THEN
    INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code)
    VALUES (v_inv.institution_id, v_inv.branch_id, v_actor, 'invitation.acceptance_rejected', 'invitation', v_inv.id, v_inv.request_id, 'rejected', 'identity_mismatch')
    ON CONFLICT DO NOTHING;
    RETURN jsonb_build_object('status', 'rejected');
  END IF;
  IF v_inv.status = 'accepted' THEN
    IF v_inv.target_user_id = v_actor THEN RETURN jsonb_build_object('status', 'already_used'); END IF;
    RETURN jsonb_build_object('status', 'rejected');
  END IF;
  IF v_inv.status = 'revoked' THEN RETURN jsonb_build_object('status', 'revoked'); END IF;
  IF v_inv.status = 'expired' OR v_inv.expires_at <= statement_timestamp() THEN
    UPDATE public.invitations SET status = 'expired' WHERE id = v_inv.id AND status <> 'expired';
    INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code)
    VALUES (v_inv.institution_id, v_inv.branch_id, v_actor, 'invitation.expired', 'invitation', v_inv.id, v_inv.request_id, 'rejected', 'expired')
    ON CONFLICT DO NOTHING;
    RETURN jsonb_build_object('status', 'expired');
  END IF;

  IF v_inv.status = 'delivery_pending' THEN
    IF EXISTS (SELECT 1 FROM public.institution_memberships im
      WHERE im.institution_id = v_inv.institution_id AND im.user_id = v_actor) THEN
      INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code)
      VALUES (v_inv.institution_id, v_inv.branch_id, v_actor, 'invitation.acceptance_rejected', 'invitation', v_inv.id, v_inv.request_id, 'rejected', 'already_member')
      ON CONFLICT DO NOTHING;
      RETURN jsonb_build_object('status', 'already_member');
    END IF;
    INSERT INTO public.institution_memberships (institution_id, user_id, status, invited_at)
    VALUES (v_inv.institution_id, v_actor, 'invited', statement_timestamp())
    RETURNING id INTO v_membership_id;
    IF v_inv.scope_type = 'branch' THEN
      INSERT INTO public.branch_memberships (institution_id, branch_id, institution_membership_id, user_id, status, invited_at)
      VALUES (v_inv.institution_id, v_inv.branch_id, v_membership_id, v_actor, 'invited', statement_timestamp());
    END IF;
    UPDATE public.invitations SET target_user_id = v_actor, membership_id = v_membership_id,
      status = 'sent', sent_at = statement_timestamp()
    WHERE id = v_inv.id;
    INSERT INTO public.provisioning_events (institution_id, branch_id, actor_user_id, subject_user_id, invitation_id, event_type)
    VALUES (v_inv.institution_id, v_inv.branch_id, v_actor, v_actor, v_inv.id, 'invitation_sent');
    INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome)
    VALUES (v_inv.institution_id, v_inv.branch_id, v_actor, 'invitation.identity_linked', 'invitation', v_inv.id, v_inv.request_id, 'accepted');
  ELSIF v_inv.status <> 'sent' OR v_inv.target_user_id IS DISTINCT FROM v_actor THEN
    RETURN jsonb_build_object('status', 'rejected');
  END IF;

  RETURN public.accept_invitation(p_invitation_id);
END;
$$;

-- SECURITY DEFINER is required to verify auth.users and perform the atomic,
-- RLS-protected membership/role transition. Both functions have a fixed safe
-- search_path and expose only the invitee's minimal context/result.
REVOKE ALL ON FUNCTION public.get_invitation_context(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.accept_invitation_by_identity(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_invitation_context(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.accept_invitation_by_identity(uuid) TO authenticated;
