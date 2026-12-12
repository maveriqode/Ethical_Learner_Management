-- Tenant and security foundation for the independent management OS.
-- This migration is applied only to a disposable LOCAL Supabase stack during Phase 1B.
-- Every public table is explicitly RLS-enabled before any Data API SELECT grant.

CREATE SCHEMA IF NOT EXISTS app_private;
REVOKE ALL ON SCHEMA app_private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA app_private TO authenticated;

CREATE TYPE public.app_role AS ENUM (
  'super_admin', 'admin', 'admissions', 'finance', 'mentor', 'student'
);

CREATE TABLE public.institutions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE CHECK (slug = lower(btrim(slug)) AND slug ~ '^[a-z0-9][a-z0-9-]{1,62}$'),
  display_name text NOT NULL CHECK (length(btrim(display_name)) BETWEEN 1 AND 160),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'suspended', 'closed')),
  timezone text NOT NULL DEFAULT 'Asia/Kolkata' CHECK (length(timezone) BETWEEN 1 AND 80),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.branches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  slug text NOT NULL CHECK (slug = lower(btrim(slug)) AND slug ~ '^[a-z0-9][a-z0-9-]{1,62}$'),
  display_name text NOT NULL CHECK (length(btrim(display_name)) BETWEEN 1 AND 160),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'suspended', 'closed')),
  timezone text CHECK (timezone IS NULL OR length(timezone) BETWEEN 1 AND 80),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT branches_id_institution_key UNIQUE (id, institution_id),
  CONSTRAINT branches_institution_slug_key UNIQUE (institution_id, slug)
);

CREATE TABLE public.user_profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE RESTRICT,
  display_name text CHECK (display_name IS NULL OR length(btrim(display_name)) BETWEEN 1 AND 120),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.institution_memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'invited' CHECK (status IN ('invited', 'active', 'suspended', 'revoked')),
  invited_at timestamptz,
  activated_at timestamptz,
  suspended_at timestamptz,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT institution_memberships_id_institution_user_key UNIQUE (id, institution_id, user_id),
  CONSTRAINT institution_memberships_institution_user_key UNIQUE (institution_id, user_id),
  CONSTRAINT institution_memberships_state_timestamps CHECK (
    (status <> 'invited' OR invited_at IS NOT NULL)
    AND (status <> 'active' OR activated_at IS NOT NULL)
    AND (status <> 'suspended' OR suspended_at IS NOT NULL)
    AND (status <> 'revoked' OR revoked_at IS NOT NULL)
  )
);

CREATE TABLE public.branch_memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  institution_membership_id uuid NOT NULL,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'invited' CHECK (status IN ('invited', 'active', 'suspended', 'revoked')),
  invited_at timestamptz,
  activated_at timestamptz,
  suspended_at timestamptz,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT branch_memberships_branch_tenant_fkey
    FOREIGN KEY (branch_id, institution_id) REFERENCES public.branches(id, institution_id) ON DELETE RESTRICT,
  CONSTRAINT branch_memberships_institution_membership_fkey
    FOREIGN KEY (institution_membership_id, institution_id, user_id)
    REFERENCES public.institution_memberships(id, institution_id, user_id) ON DELETE RESTRICT,
  CONSTRAINT branch_memberships_id_tenant_branch_user_key UNIQUE (id, institution_id, branch_id, user_id),
  CONSTRAINT branch_memberships_tenant_branch_user_key UNIQUE (institution_id, branch_id, user_id),
  CONSTRAINT branch_memberships_state_timestamps CHECK (
    (status <> 'invited' OR invited_at IS NOT NULL)
    AND (status <> 'active' OR activated_at IS NOT NULL)
    AND (status <> 'suspended' OR suspended_at IS NOT NULL)
    AND (status <> 'revoked' OR revoked_at IS NOT NULL)
  )
);

CREATE TABLE public.role_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  role public.app_role NOT NULL,
  scope_type text NOT NULL CHECK (scope_type IN ('platform', 'institution', 'branch')),
  institution_id uuid REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid,
  institution_membership_id uuid,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'suspended', 'revoked')),
  starts_at timestamptz NOT NULL DEFAULT now(),
  ends_at timestamptz,
  assigned_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT role_assignments_scope_check CHECK (
    (scope_type = 'platform' AND role = 'super_admin' AND institution_id IS NULL AND branch_id IS NULL AND institution_membership_id IS NULL)
    OR (scope_type = 'institution' AND role NOT IN ('super_admin','mentor') AND institution_id IS NOT NULL AND branch_id IS NULL AND institution_membership_id IS NOT NULL)
    OR (scope_type = 'branch' AND role <> 'super_admin' AND institution_id IS NOT NULL AND branch_id IS NOT NULL AND institution_membership_id IS NOT NULL)
  ),
  CONSTRAINT role_assignments_branch_tenant_fkey
    FOREIGN KEY (branch_id, institution_id) REFERENCES public.branches(id, institution_id) ON DELETE RESTRICT,
  CONSTRAINT role_assignments_membership_fkey
    FOREIGN KEY (institution_membership_id, institution_id, user_id)
    REFERENCES public.institution_memberships(id, institution_id, user_id) ON DELETE RESTRICT,
  CONSTRAINT role_assignments_id_tenant_user_key UNIQUE (id, institution_id, user_id),
  CONSTRAINT role_assignments_unique_scope UNIQUE NULLS NOT DISTINCT
    (user_id, role, scope_type, institution_id, branch_id),
  CONSTRAINT role_assignments_valid_interval CHECK (ends_at IS NULL OR ends_at > starts_at)
);

CREATE TABLE public.student_profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid,
  user_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  display_name text NOT NULL CHECK (length(btrim(display_name)) BETWEEN 1 AND 120),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'paused', 'completed', 'withdrawn')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT student_profiles_branch_tenant_fkey
    FOREIGN KEY (branch_id, institution_id) REFERENCES public.branches(id, institution_id) ON DELETE RESTRICT,
  CONSTRAINT student_profiles_institution_membership_fkey
    FOREIGN KEY (institution_id, user_id) REFERENCES public.institution_memberships(institution_id, user_id) ON DELETE RESTRICT,
  CONSTRAINT student_profiles_id_tenant_user_key UNIQUE (id, institution_id, user_id),
  CONSTRAINT student_profiles_id_tenant_key UNIQUE (id, institution_id)
);

CREATE TABLE public.batches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  code text NOT NULL CHECK (length(btrim(code)) BETWEEN 1 AND 80),
  display_name text NOT NULL CHECK (length(btrim(display_name)) BETWEEN 1 AND 160),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('draft', 'active', 'completed', 'cancelled')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT batches_branch_tenant_fkey
    FOREIGN KEY (branch_id, institution_id) REFERENCES public.branches(id, institution_id) ON DELETE RESTRICT,
  CONSTRAINT batches_id_tenant_branch_key UNIQUE (id, institution_id, branch_id),
  CONSTRAINT batches_branch_code_key UNIQUE (institution_id, branch_id, code)
);

CREATE TABLE public.enrollments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  batch_id uuid NOT NULL,
  student_profile_id uuid NOT NULL,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'suspended', 'completed', 'withdrawn')),
  starts_at timestamptz NOT NULL DEFAULT now(),
  ends_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT enrollments_batch_tenant_branch_fkey
    FOREIGN KEY (batch_id, institution_id, branch_id) REFERENCES public.batches(id, institution_id, branch_id) ON DELETE RESTRICT,
  CONSTRAINT enrollments_student_tenant_fkey
    FOREIGN KEY (student_profile_id, institution_id) REFERENCES public.student_profiles(id, institution_id) ON DELETE RESTRICT,
  CONSTRAINT enrollments_id_tenant_batch_student_key UNIQUE (id, institution_id, branch_id, batch_id, student_profile_id),
  CONSTRAINT enrollments_one_student_per_batch UNIQUE (batch_id, student_profile_id),
  CONSTRAINT enrollments_valid_interval CHECK (ends_at IS NULL OR ends_at > starts_at)
);

CREATE TABLE public.mentor_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  batch_id uuid NOT NULL,
  mentor_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'suspended', 'revoked', 'ended')),
  starts_at timestamptz NOT NULL DEFAULT now(),
  ends_at timestamptz,
  assigned_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT mentor_assignments_batch_tenant_branch_fkey
    FOREIGN KEY (batch_id, institution_id, branch_id) REFERENCES public.batches(id, institution_id, branch_id) ON DELETE RESTRICT,
  CONSTRAINT mentor_assignments_branch_membership_fkey
    FOREIGN KEY (institution_id, branch_id, mentor_user_id)
    REFERENCES public.branch_memberships(institution_id, branch_id, user_id) ON DELETE RESTRICT,
  CONSTRAINT mentor_assignments_id_tenant_branch_batch_key UNIQUE (id, institution_id, branch_id, batch_id),
  CONSTRAINT mentor_assignments_valid_interval CHECK (ends_at IS NULL OR ends_at > starts_at)
);

CREATE TABLE public.invitations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL UNIQUE,
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid,
  scope_type text NOT NULL CHECK (scope_type IN ('institution', 'branch')),
  target_email text NOT NULL CHECK (target_email = lower(btrim(target_email)) AND length(target_email) BETWEEN 3 AND 254),
  requested_role public.app_role NOT NULL CHECK (requested_role IN ('admissions', 'finance', 'mentor')),
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  target_user_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  membership_id uuid,
  status text NOT NULL DEFAULT 'delivery_pending'
    CHECK (status IN ('delivery_pending', 'sent', 'delivery_failed', 'accepted', 'revoked', 'expired')),
  delivery_error_code text CHECK (delivery_error_code IS NULL OR delivery_error_code IN ('provider_unavailable', 'identity_conflict', 'delivery_failed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  sent_at timestamptz,
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '1 hour'),
  accepted_at timestamptz,
  revoked_at timestamptz,
  CONSTRAINT invitations_scope_check CHECK (
    (scope_type = 'institution' AND branch_id IS NULL)
    OR (scope_type = 'branch' AND branch_id IS NOT NULL)
  ),
  CONSTRAINT invitations_mentor_branch_scope_check CHECK (requested_role <> 'mentor' OR scope_type = 'branch'),
  CONSTRAINT invitations_branch_tenant_fkey
    FOREIGN KEY (branch_id, institution_id) REFERENCES public.branches(id, institution_id) ON DELETE RESTRICT,
  CONSTRAINT invitations_requester_membership_fkey
    FOREIGN KEY (institution_id, requested_by) REFERENCES public.institution_memberships(institution_id, user_id) ON DELETE RESTRICT,
  CONSTRAINT invitations_member_link_fkey
    FOREIGN KEY (membership_id, institution_id, target_user_id)
    REFERENCES public.institution_memberships(id, institution_id, user_id) ON DELETE RESTRICT,
  CONSTRAINT invitations_id_tenant_branch_key UNIQUE (id, institution_id, branch_id)
);

CREATE UNIQUE INDEX invitations_one_open_institution_target
  ON public.invitations (institution_id, target_email)
  WHERE branch_id IS NULL AND status IN ('delivery_pending', 'sent');
CREATE UNIQUE INDEX invitations_one_open_branch_target
  ON public.invitations (institution_id, branch_id, target_email)
  WHERE branch_id IS NOT NULL AND status IN ('delivery_pending', 'sent');

CREATE TABLE public.access_change_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL UNIQUE,
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid,
  membership_id uuid NOT NULL,
  target_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  operation text NOT NULL CHECK (operation IN ('grant_role', 'revoke_role', 'suspend_membership', 'revoke_membership', 'reactivate_membership')),
  requested_role public.app_role,
  requested_scope_type text CHECK (requested_scope_type IS NULL OR requested_scope_type IN ('institution', 'branch')),
  requested_branch_id uuid,
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'applied', 'rejected', 'cancelled')),
  decision_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  decision_reason_code text CHECK (decision_reason_code IS NULL OR decision_reason_code ~ '^[a-z0-9_]{1,64}$'),
  applied_role_assignment_id uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  decided_at timestamptz,
  applied_at timestamptz,
  CONSTRAINT access_change_requests_membership_fkey
    FOREIGN KEY (membership_id, institution_id, target_user_id)
    REFERENCES public.institution_memberships(id, institution_id, user_id) ON DELETE RESTRICT,
  CONSTRAINT access_change_requests_branch_tenant_fkey
    FOREIGN KEY (branch_id, institution_id) REFERENCES public.branches(id, institution_id) ON DELETE RESTRICT,
  CONSTRAINT access_change_requests_requested_branch_fkey
    FOREIGN KEY (requested_branch_id, institution_id) REFERENCES public.branches(id, institution_id) ON DELETE RESTRICT,
  CONSTRAINT access_change_requests_role_assignment_fkey
    FOREIGN KEY (applied_role_assignment_id, institution_id, target_user_id)
    REFERENCES public.role_assignments(id, institution_id, user_id) ON DELETE RESTRICT,
  CONSTRAINT access_change_requests_operation_shape CHECK (
    (operation = 'grant_role' AND requested_role IN ('admin', 'admissions', 'finance', 'mentor')
      AND requested_scope_type IS NOT NULL
      AND ((requested_scope_type = 'institution' AND requested_branch_id IS NULL AND requested_role <> 'mentor')
        OR (requested_scope_type = 'branch' AND requested_branch_id IS NOT NULL)))
    OR (operation = 'revoke_role' AND requested_role IN ('admin', 'admissions', 'finance', 'mentor')
      AND requested_scope_type IS NOT NULL
      AND ((requested_scope_type = 'institution' AND requested_branch_id IS NULL AND requested_role <> 'mentor')
        OR (requested_scope_type = 'branch' AND requested_branch_id IS NOT NULL)))
    OR (operation IN ('suspend_membership', 'revoke_membership', 'reactivate_membership')
      AND requested_role IS NULL AND requested_scope_type IS NULL AND requested_branch_id IS NULL)
  ),
  CONSTRAINT access_change_requests_id_tenant_key UNIQUE (id, institution_id)
);

CREATE UNIQUE INDEX access_change_requests_one_pending_role_operation
  ON public.access_change_requests (membership_id, operation, requested_role, requested_scope_type, requested_branch_id)
  WHERE status = 'pending' AND requested_role IS NOT NULL;
CREATE UNIQUE INDEX access_change_requests_one_pending_membership_operation
  ON public.access_change_requests (membership_id, operation)
  WHERE status = 'pending' AND requested_role IS NULL;

CREATE TABLE public.provisioning_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid,
  actor_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  subject_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  invitation_id uuid REFERENCES public.invitations(id) ON DELETE RESTRICT,
  access_change_request_id uuid REFERENCES public.access_change_requests(id) ON DELETE RESTRICT,
  event_type text NOT NULL CHECK (event_type IN (
    'invitation_requested', 'invitation_sent', 'invitation_delivery_failed', 'invitation_accepted', 'invitation_expired', 'invitation_revoked',
    'access_change_requested', 'access_change_applied', 'access_change_rejected'
  )),
  event_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT provisioning_events_branch_tenant_fkey
    FOREIGN KEY (branch_id, institution_id) REFERENCES public.branches(id, institution_id) ON DELETE RESTRICT,
  CONSTRAINT provisioning_events_invitation_tenant_fkey
    FOREIGN KEY (invitation_id, institution_id, branch_id)
    REFERENCES public.invitations(id, institution_id, branch_id) ON DELETE RESTRICT,
  CONSTRAINT provisioning_events_access_change_tenant_fkey
    FOREIGN KEY (access_change_request_id, institution_id)
    REFERENCES public.access_change_requests(id, institution_id) ON DELETE RESTRICT,
  CONSTRAINT provisioning_events_one_source CHECK (
    (invitation_id IS NOT NULL AND access_change_request_id IS NULL)
    OR (invitation_id IS NULL AND access_change_request_id IS NOT NULL)
  )
);

CREATE TABLE public.audit_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid,
  actor_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  action text NOT NULL CHECK (action ~ '^[a-z][a-z0-9_.]{1,95}$'),
  entity_type text NOT NULL CHECK (entity_type ~ '^[a-z][a-z0-9_]{1,63}$'),
  entity_id uuid,
  request_id uuid,
  outcome text NOT NULL CHECK (outcome IN ('accepted', 'rejected', 'failed')),
  reason_code text CHECK (reason_code IS NULL OR reason_code ~ '^[a-z0-9_]{1,64}$'),
  occurred_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT audit_events_branch_tenant_fkey
    FOREIGN KEY (branch_id, institution_id) REFERENCES public.branches(id, institution_id) ON DELETE RESTRICT,
  CONSTRAINT audit_events_request_action_key UNIQUE NULLS NOT DISTINCT (request_id, action, entity_type, entity_id)
);

-- Indexes for tenant joins, RLS predicates, and the access paths used by the local API.
CREATE INDEX institution_memberships_user_status_idx ON public.institution_memberships (user_id, status, institution_id);
CREATE INDEX institution_memberships_institution_status_idx ON public.institution_memberships (institution_id, status, user_id);
CREATE INDEX branch_memberships_user_status_idx ON public.branch_memberships (user_id, status, institution_id, branch_id);
CREATE INDEX branch_memberships_branch_status_idx ON public.branch_memberships (institution_id, branch_id, status, user_id);
CREATE INDEX role_assignments_actor_scope_status_idx ON public.role_assignments (user_id, institution_id, branch_id, status, role);
CREATE INDEX role_assignments_scope_role_status_idx ON public.role_assignments (institution_id, branch_id, role, status, user_id);
CREATE INDEX student_profiles_user_tenant_idx ON public.student_profiles (user_id, institution_id) WHERE user_id IS NOT NULL;
CREATE INDEX student_profiles_branch_status_idx ON public.student_profiles (institution_id, branch_id, status);
CREATE INDEX batches_branch_status_idx ON public.batches (institution_id, branch_id, status);
CREATE INDEX enrollments_student_status_idx ON public.enrollments (student_profile_id, status, batch_id);
CREATE INDEX enrollments_batch_status_idx ON public.enrollments (institution_id, branch_id, batch_id, status, student_profile_id);
CREATE INDEX mentor_assignments_actor_status_idx ON public.mentor_assignments (mentor_user_id, status, institution_id, branch_id, batch_id);
CREATE INDEX mentor_assignments_batch_status_idx ON public.mentor_assignments (institution_id, branch_id, batch_id, status, mentor_user_id);
CREATE INDEX invitations_scope_status_expiry_idx ON public.invitations (institution_id, branch_id, status, expires_at);
CREATE INDEX invitations_target_status_idx ON public.invitations (target_user_id, status, expires_at) WHERE target_user_id IS NOT NULL;
CREATE INDEX access_change_requests_target_status_idx ON public.access_change_requests (target_user_id, status, institution_id, branch_id);
CREATE INDEX access_change_requests_requester_status_idx ON public.access_change_requests (requested_by, status, created_at DESC);
CREATE INDEX provisioning_events_tenant_time_idx ON public.provisioning_events (institution_id, branch_id, event_at DESC);
CREATE INDEX audit_events_tenant_time_idx ON public.audit_events (institution_id, branch_id, occurred_at DESC);
CREATE INDEX audit_events_actor_time_idx ON public.audit_events (actor_user_id, occurred_at DESC);

-- RLS helpers are SECURITY DEFINER only to perform non-recursive authorization lookups
-- over protected membership/assignment tables. They return booleans, use auth.uid(),
-- contain no dynamic SQL, have a fixed safe search_path, and are not Data API exposed.
CREATE FUNCTION app_private.actor_has_active_membership(p_institution_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.institution_memberships AS im
    WHERE im.institution_id = p_institution_id
      AND im.user_id = (SELECT auth.uid())
      AND im.status = 'active'
  );
$$;

CREATE FUNCTION app_private.actor_has_role(
  p_institution_id uuid,
  p_branch_id uuid,
  p_roles public.app_role[]
)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
  SELECT p_institution_id IS NOT NULL AND EXISTS (
    SELECT 1
    FROM public.role_assignments AS ra
    JOIN public.institution_memberships AS im
      ON im.id = ra.institution_membership_id
     AND im.institution_id = ra.institution_id
     AND im.user_id = ra.user_id
    WHERE ra.user_id = (SELECT auth.uid())
      AND ra.institution_id = p_institution_id
      AND ra.role = ANY (p_roles)
      AND ra.status = 'active'
      AND ra.starts_at <= statement_timestamp()
      AND (ra.ends_at IS NULL OR ra.ends_at > statement_timestamp())
      AND im.status = 'active'
      AND (
        ra.scope_type = 'institution'
        OR (
          ra.scope_type = 'branch'
          AND p_branch_id IS NOT NULL
          AND ra.branch_id = p_branch_id
          AND EXISTS (
            SELECT 1 FROM public.branch_memberships AS bm
            WHERE bm.institution_id = ra.institution_id
              AND bm.branch_id = ra.branch_id
              AND bm.user_id = ra.user_id
              AND bm.status = 'active'
          )
        )
      )
  );
$$;

CREATE FUNCTION app_private.actor_can_access_batch(p_batch_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.batches AS b
    WHERE b.id = p_batch_id
      AND (
        app_private.actor_has_role(b.institution_id, b.branch_id, ARRAY['admin', 'admissions']::public.app_role[])
        OR (
          app_private.actor_has_role(b.institution_id, b.branch_id, ARRAY['mentor']::public.app_role[])
          AND EXISTS (
            SELECT 1 FROM public.mentor_assignments AS ma
            WHERE ma.institution_id = b.institution_id AND ma.branch_id = b.branch_id AND ma.batch_id = b.id
              AND ma.mentor_user_id = (SELECT auth.uid()) AND ma.status = 'active'
              AND ma.starts_at <= statement_timestamp() AND (ma.ends_at IS NULL OR ma.ends_at > statement_timestamp())
          )
        )
        OR EXISTS (
          SELECT 1
          FROM public.enrollments AS e
          JOIN public.student_profiles AS sp ON sp.id = e.student_profile_id AND sp.institution_id = e.institution_id
          WHERE e.batch_id = b.id AND e.institution_id = b.institution_id AND e.branch_id = b.branch_id
            AND e.status = 'active' AND sp.user_id = (SELECT auth.uid())
            AND app_private.actor_has_active_membership(b.institution_id)
        )
      )
  );
$$;

CREATE FUNCTION app_private.actor_can_access_student(p_student_profile_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.student_profiles AS sp
    WHERE sp.id = p_student_profile_id
      AND (
        (sp.user_id = (SELECT auth.uid()) AND app_private.actor_has_active_membership(sp.institution_id))
        OR app_private.actor_has_role(sp.institution_id, sp.branch_id, ARRAY['admin', 'admissions']::public.app_role[])
        OR EXISTS (
          SELECT 1
          FROM public.enrollments AS e
          JOIN public.batches AS b ON b.id = e.batch_id AND b.institution_id = e.institution_id AND b.branch_id = e.branch_id
          JOIN public.mentor_assignments AS ma ON ma.batch_id = b.id AND ma.institution_id = b.institution_id AND ma.branch_id = b.branch_id
          WHERE e.student_profile_id = sp.id AND e.institution_id = sp.institution_id
            AND e.status = 'active' AND ma.mentor_user_id = (SELECT auth.uid()) AND ma.status = 'active'
            AND ma.starts_at <= statement_timestamp() AND (ma.ends_at IS NULL OR ma.ends_at > statement_timestamp())
            AND app_private.actor_has_role(b.institution_id, b.branch_id, ARRAY['mentor']::public.app_role[])
        )
      )
  );
$$;

CREATE FUNCTION app_private.actor_can_access_membership(
  p_membership_id uuid,
  p_institution_id uuid,
  p_user_id uuid
)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
  SELECT p_user_id = (SELECT auth.uid())
    OR app_private.actor_has_role(p_institution_id, NULL, ARRAY['admin']::public.app_role[])
    OR EXISTS (
      SELECT 1
      FROM public.branch_memberships AS target_branch
      WHERE target_branch.institution_membership_id = p_membership_id
        AND target_branch.status = 'active'
        AND app_private.actor_has_role(p_institution_id, target_branch.branch_id, ARRAY['admin']::public.app_role[])
    );
$$;

CREATE FUNCTION app_private.actor_can_access_invitation(p_invitation_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.invitations AS i
    WHERE i.id = p_invitation_id
      AND (
        i.requested_by = (SELECT auth.uid())
        OR i.target_user_id = (SELECT auth.uid())
        OR app_private.actor_has_role(i.institution_id, i.branch_id, ARRAY['admin']::public.app_role[])
      )
  );
$$;

CREATE FUNCTION app_private.actor_can_access_change_request(p_request_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.access_change_requests AS acr
    WHERE acr.id = p_request_id
      AND (
        acr.requested_by = (SELECT auth.uid())
        OR acr.target_user_id = (SELECT auth.uid())
        OR app_private.actor_has_role(acr.institution_id, acr.branch_id, ARRAY['admin']::public.app_role[])
        OR (acr.branch_id IS NULL AND app_private.actor_has_role(acr.institution_id, NULL, ARRAY['admin']::public.app_role[]))
      )
  );
$$;

-- Authenticated and institution administrators can read permitted rows. No browser role
-- receives table INSERT/UPDATE/DELETE privileges; mutations go through the RPCs below.
ALTER TABLE public.institutions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.branches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.institution_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.branch_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.role_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.student_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.enrollments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.mentor_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.access_change_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.provisioning_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_events ENABLE ROW LEVEL SECURITY;

CREATE POLICY institutions_read_member ON public.institutions FOR SELECT TO authenticated
  USING (app_private.actor_has_active_membership(id));

CREATE POLICY branches_read_scoped ON public.branches FOR SELECT TO authenticated
  USING (
    app_private.actor_has_role(institution_id, NULL, ARRAY['admin', 'admissions', 'finance']::public.app_role[])
    OR app_private.actor_has_role(institution_id, id, ARRAY['admin', 'admissions', 'finance', 'mentor']::public.app_role[])
    OR EXISTS (
      SELECT 1 FROM public.student_profiles AS sp
      WHERE sp.institution_id = branches.institution_id AND sp.branch_id = branches.id
        AND sp.user_id = (SELECT auth.uid()) AND app_private.actor_has_active_membership(branches.institution_id)
    )
    OR EXISTS (
      SELECT 1 FROM public.enrollments AS e JOIN public.batches AS b
        ON b.id = e.batch_id AND b.institution_id = e.institution_id AND b.branch_id = e.branch_id
      WHERE e.institution_id = branches.institution_id AND e.branch_id = branches.id
        AND e.status = 'active' AND app_private.actor_can_access_batch(b.id)
    )
  );

CREATE POLICY user_profiles_read_self_or_scoped ON public.user_profiles FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.institution_memberships AS im
      WHERE im.user_id = user_profiles.user_id
        AND (
          app_private.actor_has_role(im.institution_id, NULL, ARRAY['admin']::public.app_role[])
          OR EXISTS (
            SELECT 1 FROM public.branch_memberships AS bm
            WHERE bm.institution_membership_id = im.id
              AND app_private.actor_has_role(im.institution_id, bm.branch_id, ARRAY['admin', 'admissions']::public.app_role[])
          )
        )
    )
    OR EXISTS (
      SELECT 1 FROM public.student_profiles AS sp
      WHERE sp.user_id = user_profiles.user_id AND app_private.actor_can_access_student(sp.id)
    )
  );

CREATE POLICY institution_memberships_read_scoped ON public.institution_memberships FOR SELECT TO authenticated
  USING (app_private.actor_can_access_membership(id, institution_id, user_id));

CREATE POLICY branch_memberships_read_scoped ON public.branch_memberships FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR app_private.actor_has_role(institution_id, branch_id, ARRAY['admin']::public.app_role[])
  );

CREATE POLICY role_assignments_read_scoped ON public.role_assignments FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR app_private.actor_has_role(institution_id, branch_id, ARRAY['admin']::public.app_role[])
  );

CREATE POLICY student_profiles_read_scoped ON public.student_profiles FOR SELECT TO authenticated
  USING (app_private.actor_can_access_student(id));

CREATE POLICY batches_read_scoped ON public.batches FOR SELECT TO authenticated
  USING (app_private.actor_can_access_batch(id));

CREATE POLICY enrollments_read_scoped ON public.enrollments FOR SELECT TO authenticated
  USING (
    app_private.actor_has_role(institution_id, branch_id, ARRAY['admin', 'admissions']::public.app_role[])
    OR app_private.actor_can_access_batch(batch_id) AND app_private.actor_can_access_student(student_profile_id)
  );

CREATE POLICY mentor_assignments_read_scoped ON public.mentor_assignments FOR SELECT TO authenticated
  USING (
    mentor_user_id = (SELECT auth.uid())
    OR app_private.actor_has_role(institution_id, branch_id, ARRAY['admin']::public.app_role[])
  );

CREATE POLICY invitations_read_scoped ON public.invitations FOR SELECT TO authenticated
  USING (app_private.actor_can_access_invitation(id));

CREATE POLICY access_change_requests_read_scoped ON public.access_change_requests FOR SELECT TO authenticated
  USING (app_private.actor_can_access_change_request(id));

CREATE POLICY provisioning_events_read_scoped ON public.provisioning_events FOR SELECT TO authenticated
  USING (
    actor_user_id = (SELECT auth.uid()) OR subject_user_id = (SELECT auth.uid())
    OR app_private.actor_has_role(institution_id, branch_id, ARRAY['admin']::public.app_role[])
    OR (branch_id IS NULL AND institution_id IS NOT NULL
      AND app_private.actor_has_role(institution_id, NULL, ARRAY['admin']::public.app_role[]))
  );

CREATE POLICY audit_events_read_scoped ON public.audit_events FOR SELECT TO authenticated
  USING (
    app_private.actor_has_role(institution_id, branch_id, ARRAY['admin']::public.app_role[])
    OR (branch_id IS NULL AND institution_id IS NOT NULL
      AND app_private.actor_has_role(institution_id, NULL, ARRAY['admin']::public.app_role[]))
  );

REVOKE ALL ON TABLE
  public.institutions, public.branches, public.user_profiles, public.institution_memberships,
  public.branch_memberships, public.role_assignments, public.student_profiles, public.batches,
  public.enrollments, public.mentor_assignments, public.invitations, public.access_change_requests,
  public.provisioning_events, public.audit_events
FROM PUBLIC, anon, authenticated;

GRANT SELECT ON TABLE
  public.institutions, public.branches, public.user_profiles, public.institution_memberships,
  public.branch_memberships, public.role_assignments, public.student_profiles, public.batches,
  public.enrollments, public.mentor_assignments, public.invitations, public.access_change_requests,
  public.provisioning_events, public.audit_events
TO authenticated;

-- Any exposed database object with RLS disabled stops this migration/test run.
DO $$
DECLARE
  v_unprotected text;
BEGIN
  SELECT string_agg(format('%I.%I', n.nspname, c.relname), ', ' ORDER BY c.relname)
    INTO v_unprotected
  FROM pg_catalog.pg_class AS c
  JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind IN ('r', 'p')
    AND c.relname = ANY (ARRAY[
      'institutions', 'branches', 'user_profiles', 'institution_memberships', 'branch_memberships',
      'role_assignments', 'student_profiles', 'batches', 'enrollments', 'mentor_assignments',
      'invitations', 'access_change_requests', 'provisioning_events', 'audit_events'
    ])
    AND NOT c.relrowsecurity;
  IF v_unprotected IS NOT NULL THEN
    RAISE EXCEPTION 'RLS must be enabled for every exposed application table: %', v_unprotected;
  END IF;
END;
$$;

-- Invitation creation is one atomic, idempotent operation. The invitation ID is an
-- identifier, not a bearer secret. The Auth-generated email link is single-use.
CREATE FUNCTION public.request_invitation(
  p_request_id uuid,
  p_institution_id uuid,
  p_branch_id uuid,
  p_target_email text,
  p_role public.app_role
)
RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_actor_email text;
  v_email text := lower(btrim(p_target_email));
  v_scope text;
  v_invitation_id uuid;
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'authenticated actor required'; END IF;
  IF p_request_id IS NULL OR p_institution_id IS NULL OR v_email IS NULL OR length(v_email) NOT BETWEEN 3 AND 254 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid invitation request';
  END IF;
  IF p_role NOT IN ('admissions', 'finance', 'mentor') THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'role must be provisioned through its approved workflow';
  END IF;
  IF p_role = 'mentor' AND p_branch_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'mentor invitations require a branch scope';
  END IF;
  IF p_branch_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.branches b WHERE b.id = p_branch_id AND b.institution_id = p_institution_id AND b.status = 'active'
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'branch is not active in the requested institution';
  END IF;
  v_scope := CASE WHEN p_branch_id IS NULL THEN 'institution' ELSE 'branch' END;
  IF NOT app_private.actor_has_role(p_institution_id, p_branch_id, ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'invitation scope is not authorized';
  END IF;
  SELECT lower(u.email) INTO v_actor_email FROM auth.users u WHERE u.id = v_actor;
  IF v_actor_email IS NULL OR v_actor_email = v_email THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'self-invitation is not permitted';
  END IF;
  SELECT i.id INTO v_invitation_id FROM public.invitations i WHERE i.request_id = p_request_id AND i.requested_by = v_actor;
  IF v_invitation_id IS NOT NULL THEN RETURN v_invitation_id; END IF;

  INSERT INTO public.invitations (
    request_id, institution_id, branch_id, scope_type, target_email, requested_role, requested_by
  ) VALUES (
    p_request_id, p_institution_id, p_branch_id, v_scope, v_email, p_role, v_actor
  ) RETURNING id INTO v_invitation_id;

  INSERT INTO public.provisioning_events (institution_id, branch_id, actor_user_id, invitation_id, event_type)
  VALUES (p_institution_id, p_branch_id, v_actor, v_invitation_id, 'invitation_requested');
  INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome)
  VALUES (p_institution_id, p_branch_id, v_actor, 'invitation.requested', 'invitation', v_invitation_id, p_request_id, 'accepted');
  RETURN v_invitation_id;
END;
$$;

CREATE FUNCTION public.record_invitation_delivery(
  p_invitation_id uuid,
  p_target_user_id uuid,
  p_delivery_error_code text DEFAULT NULL
)
RETURNS text
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_inv public.invitations%ROWTYPE;
  v_target_email text;
  v_membership_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'authenticated actor required'; END IF;
  SELECT i.* INTO v_inv FROM public.invitations i
  WHERE i.id = p_invitation_id AND i.requested_by = auth.uid()
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'invitation is unavailable'; END IF;
  IF NOT app_private.actor_has_role(v_inv.institution_id, v_inv.branch_id, ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'invitation delivery scope is no longer authorized';
  END IF;
  IF v_inv.status = 'sent' AND p_target_user_id = v_inv.target_user_id THEN RETURN 'sent'; END IF;
  IF v_inv.status <> 'delivery_pending' THEN RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'invitation is not awaiting delivery'; END IF;

  IF p_delivery_error_code IS NOT NULL THEN
    IF p_delivery_error_code NOT IN ('provider_unavailable', 'identity_conflict', 'delivery_failed') THEN
      RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid delivery error code';
    END IF;
    UPDATE public.invitations SET status = 'delivery_failed', delivery_error_code = p_delivery_error_code
    WHERE id = v_inv.id;
    INSERT INTO public.provisioning_events (institution_id, branch_id, actor_user_id, invitation_id, event_type)
    VALUES (v_inv.institution_id, v_inv.branch_id, auth.uid(), v_inv.id, 'invitation_delivery_failed');
    INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code)
    VALUES (v_inv.institution_id, v_inv.branch_id, auth.uid(), 'invitation.delivery_failed', 'invitation', v_inv.id, v_inv.request_id, 'failed', p_delivery_error_code);
    RETURN 'delivery_failed';
  END IF;

  SELECT lower(u.email) INTO v_target_email FROM auth.users u
  WHERE u.id = p_target_user_id AND u.email_confirmed_at IS NULL;
  IF p_target_user_id IS NULL OR v_target_email IS DISTINCT FROM v_inv.target_email THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'invitation identity does not match';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.institution_memberships im
    WHERE im.institution_id = v_inv.institution_id AND im.user_id = p_target_user_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '23505', MESSAGE = 'membership already exists; use approved access change';
  END IF;

  INSERT INTO public.institution_memberships (institution_id, user_id, status, invited_at)
  VALUES (v_inv.institution_id, p_target_user_id, 'invited', statement_timestamp())
  RETURNING id INTO v_membership_id;
  IF v_inv.scope_type = 'branch' THEN
    INSERT INTO public.branch_memberships (institution_id, branch_id, institution_membership_id, user_id, status, invited_at)
    VALUES (v_inv.institution_id, v_inv.branch_id, v_membership_id, p_target_user_id, 'invited', statement_timestamp());
  END IF;
  UPDATE public.invitations SET target_user_id = p_target_user_id, membership_id = v_membership_id,
    status = 'sent', sent_at = statement_timestamp(), delivery_error_code = NULL
  WHERE id = v_inv.id;
  INSERT INTO public.provisioning_events (institution_id, branch_id, actor_user_id, subject_user_id, invitation_id, event_type)
  VALUES (v_inv.institution_id, v_inv.branch_id, auth.uid(), p_target_user_id, v_inv.id, 'invitation_sent');
  INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome)
  VALUES (v_inv.institution_id, v_inv.branch_id, auth.uid(), 'invitation.sent', 'invitation', v_inv.id, v_inv.request_id, 'accepted');
  RETURN 'sent';
END;
$$;

CREATE FUNCTION public.accept_invitation(p_invitation_id uuid)
RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_inv public.invitations%ROWTYPE;
  v_confirmed_email text;
  v_membership_id uuid;
  v_assignment_id uuid;
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'authenticated actor required'; END IF;
  SELECT i.* INTO v_inv FROM public.invitations i WHERE i.id = p_invitation_id FOR UPDATE;
  IF NOT FOUND OR v_inv.target_user_id IS DISTINCT FROM v_actor THEN
    RETURN jsonb_build_object('status', 'rejected');
  END IF;
  IF v_inv.status = 'accepted' THEN RETURN jsonb_build_object('status', 'already_used'); END IF;
  IF v_inv.status = 'revoked' THEN RETURN jsonb_build_object('status', 'revoked'); END IF;
  IF v_inv.status <> 'sent' THEN RETURN jsonb_build_object('status', 'rejected'); END IF;

  IF v_inv.expires_at <= statement_timestamp() THEN
    UPDATE public.invitations SET status = 'expired' WHERE id = v_inv.id;
    UPDATE public.institution_memberships SET status = 'revoked', revoked_at = statement_timestamp(), updated_at = statement_timestamp()
      WHERE id = v_inv.membership_id AND status = 'invited';
    UPDATE public.branch_memberships SET status = 'revoked', revoked_at = statement_timestamp(), updated_at = statement_timestamp()
      WHERE institution_membership_id = v_inv.membership_id AND status = 'invited';
    INSERT INTO public.provisioning_events (institution_id, branch_id, actor_user_id, subject_user_id, invitation_id, event_type)
    VALUES (v_inv.institution_id, v_inv.branch_id, v_actor, v_actor, v_inv.id, 'invitation_expired');
    INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code)
    VALUES (v_inv.institution_id, v_inv.branch_id, v_actor, 'invitation.expired', 'invitation', v_inv.id, v_inv.request_id, 'rejected', 'expired');
    RETURN jsonb_build_object('status', 'expired');
  END IF;

  SELECT lower(u.email) INTO v_confirmed_email FROM auth.users u
  WHERE u.id = v_actor AND u.email_confirmed_at IS NOT NULL;
  IF v_confirmed_email IS DISTINCT FROM v_inv.target_email THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'authenticated identity does not match the invitation';
  END IF;
  SELECT im.id INTO v_membership_id FROM public.institution_memberships im
  WHERE im.id = v_inv.membership_id AND im.institution_id = v_inv.institution_id
    AND im.user_id = v_actor AND im.status = 'invited'
  FOR UPDATE;
  IF v_membership_id IS NULL THEN RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'invitation membership is not pending'; END IF;

  INSERT INTO public.user_profiles (user_id) VALUES (v_actor) ON CONFLICT (user_id) DO NOTHING;
  UPDATE public.institution_memberships SET status = 'active', activated_at = statement_timestamp(), updated_at = statement_timestamp()
    WHERE id = v_membership_id;
  UPDATE public.branch_memberships SET status = 'active', activated_at = statement_timestamp(), updated_at = statement_timestamp()
    WHERE institution_membership_id = v_membership_id AND status = 'invited';

  INSERT INTO public.role_assignments (
    user_id, role, scope_type, institution_id, branch_id, institution_membership_id, status, starts_at, assigned_by
  ) VALUES (
    v_actor, v_inv.requested_role, v_inv.scope_type, v_inv.institution_id, v_inv.branch_id,
    v_membership_id, 'active', statement_timestamp(), v_inv.requested_by
  ) RETURNING id INTO v_assignment_id;
  UPDATE public.invitations SET status = 'accepted', accepted_at = statement_timestamp() WHERE id = v_inv.id;
  INSERT INTO public.provisioning_events (institution_id, branch_id, actor_user_id, subject_user_id, invitation_id, event_type)
  VALUES (v_inv.institution_id, v_inv.branch_id, v_actor, v_actor, v_inv.id, 'invitation_accepted');
  INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome)
  VALUES (v_inv.institution_id, v_inv.branch_id, v_actor, 'invitation.accepted', 'invitation', v_inv.id, v_inv.request_id, 'accepted');
  INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome)
  VALUES (v_inv.institution_id, v_inv.branch_id, v_actor, 'role_assignment.created', 'role_assignment', v_assignment_id, v_inv.request_id, 'accepted');
  RETURN jsonb_build_object('status', 'accepted', 'membershipId', v_membership_id);
END;
$$;

CREATE FUNCTION public.revoke_invitation(p_invitation_id uuid, p_reason_code text)
RETURNS text
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_inv public.invitations%ROWTYPE;
  v_now timestamptz := statement_timestamp();
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'authenticated actor required'; END IF;
  IF p_reason_code IS NULL OR p_reason_code !~ '^[a-z0-9_]{1,64}$' THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'a controlled reason code is required';
  END IF;
  SELECT i.* INTO v_inv FROM public.invitations i WHERE i.id = p_invitation_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_inv.institution_id, v_inv.branch_id, ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'invitation is unavailable';
  END IF;
  IF v_inv.status = 'revoked' THEN RETURN 'revoked'; END IF;
  IF v_inv.status NOT IN ('delivery_pending', 'delivery_failed', 'sent') THEN
    RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'only an unused invitation can be revoked';
  END IF;
  UPDATE public.invitations SET status = 'revoked', revoked_at = v_now WHERE id = v_inv.id;
  UPDATE public.institution_memberships SET status = 'revoked', revoked_at = v_now, updated_at = v_now
    WHERE id = v_inv.membership_id AND status = 'invited';
  UPDATE public.branch_memberships SET status = 'revoked', revoked_at = v_now, updated_at = v_now
    WHERE institution_membership_id = v_inv.membership_id AND status = 'invited';
  INSERT INTO public.provisioning_events (institution_id, branch_id, actor_user_id, subject_user_id, invitation_id, event_type)
  VALUES (v_inv.institution_id, v_inv.branch_id, auth.uid(), v_inv.target_user_id, v_inv.id, 'invitation_revoked');
  INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code)
  VALUES (v_inv.institution_id, v_inv.branch_id, auth.uid(), 'invitation.revoked', 'invitation', v_inv.id, v_inv.request_id, 'accepted', p_reason_code);
  RETURN 'revoked';
END;
$$;

CREATE FUNCTION public.request_access_change(
  p_request_id uuid,
  p_membership_id uuid,
  p_operation text,
  p_role public.app_role DEFAULT NULL,
  p_scope_type text DEFAULT NULL,
  p_branch_id uuid DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_membership public.institution_memberships%ROWTYPE;
  v_scope_branch uuid;
  v_request_id uuid;
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'authenticated actor required'; END IF;
  IF p_request_id IS NULL OR p_membership_id IS NULL OR p_operation NOT IN ('grant_role', 'revoke_role', 'suspend_membership', 'revoke_membership', 'reactivate_membership') THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid access change request';
  END IF;
  SELECT im.* INTO v_membership FROM public.institution_memberships im WHERE im.id = p_membership_id;
  IF NOT FOUND OR v_membership.user_id = v_actor THEN RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'self or unknown membership changes are prohibited'; END IF;
  IF EXISTS (SELECT 1 FROM public.access_change_requests acr WHERE acr.request_id = p_request_id AND acr.requested_by = v_actor) THEN
    SELECT acr.id INTO v_request_id FROM public.access_change_requests acr WHERE acr.request_id = p_request_id AND acr.requested_by = v_actor;
    RETURN v_request_id;
  END IF;

  IF p_operation IN ('grant_role', 'revoke_role') THEN
    IF p_role NOT IN ('admin', 'admissions', 'finance', 'mentor') OR p_scope_type NOT IN ('institution', 'branch')
       OR (p_scope_type = 'institution' AND p_branch_id IS NOT NULL)
       OR (p_role = 'mentor' AND p_scope_type <> 'branch')
       OR (p_scope_type = 'branch' AND p_branch_id IS NULL) THEN
      RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'role or scope requires a separate approved workflow';
    END IF;
    v_scope_branch := p_branch_id;
    IF NOT app_private.actor_has_role(v_membership.institution_id, v_scope_branch, ARRAY['admin']::public.app_role[]) THEN
      RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'role change scope is not authorized';
    END IF;
    IF p_operation = 'grant_role' AND v_membership.status <> 'active' THEN
      RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'roles can only be granted to active memberships';
    END IF;
    IF p_scope_type = 'branch' AND NOT EXISTS (
      SELECT 1 FROM public.branch_memberships bm
      WHERE bm.institution_id = v_membership.institution_id AND bm.branch_id = p_branch_id
        AND bm.user_id = v_membership.user_id AND bm.status = 'active'
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'target must have active branch membership';
    END IF;
    IF p_operation = 'revoke_role' AND NOT EXISTS (
      SELECT 1 FROM public.role_assignments ra
      WHERE ra.institution_membership_id = v_membership.id AND ra.role = p_role
        AND ra.scope_type = p_scope_type AND ra.institution_id = v_membership.institution_id
        AND ra.branch_id IS NOT DISTINCT FROM p_branch_id AND ra.status = 'active'
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'active role assignment not found';
    END IF;
  ELSE
    v_scope_branch := NULL;
    IF NOT app_private.actor_has_role(v_membership.institution_id, NULL, ARRAY['admin']::public.app_role[]) THEN
      RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'membership changes require an institution administrator';
    END IF;
    IF p_role IS NOT NULL OR p_scope_type IS NOT NULL OR p_branch_id IS NOT NULL THEN
      RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'membership change cannot include a role scope';
    END IF;
    IF (p_operation = 'suspend_membership' AND v_membership.status <> 'active')
      OR (p_operation = 'revoke_membership' AND v_membership.status NOT IN ('active', 'suspended'))
      OR (p_operation = 'reactivate_membership' AND v_membership.status <> 'suspended') THEN
      RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'membership state does not allow the requested change';
    END IF;
  END IF;

  INSERT INTO public.access_change_requests (
    request_id, institution_id, branch_id, membership_id, target_user_id, operation,
    requested_role, requested_scope_type, requested_branch_id, requested_by
  ) VALUES (
    p_request_id, v_membership.institution_id, v_scope_branch, v_membership.id, v_membership.user_id,
    p_operation, p_role, p_scope_type, p_branch_id, v_actor
  ) RETURNING id INTO v_request_id;
  INSERT INTO public.provisioning_events (institution_id, branch_id, actor_user_id, subject_user_id, access_change_request_id, event_type)
  VALUES (v_membership.institution_id, v_scope_branch, v_actor, v_membership.user_id, v_request_id, 'access_change_requested');
  INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome)
  VALUES (v_membership.institution_id, v_scope_branch, v_actor, 'access_change.requested', 'access_change_request', v_request_id, p_request_id, 'accepted');
  RETURN v_request_id;
END;
$$;

CREATE FUNCTION public.decide_access_change(
  p_request_id uuid,
  p_approve boolean,
  p_reason_code text
)
RETURNS text
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_actor uuid := auth.uid();
  v_req public.access_change_requests%ROWTYPE;
  v_assignment_id uuid;
  v_outcome text;
  v_membership_status text;
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'authenticated actor required'; END IF;
  SELECT acr.* INTO v_req FROM public.access_change_requests acr WHERE acr.id = p_request_id FOR UPDATE;
  IF NOT FOUND OR v_req.status <> 'pending' THEN RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'request is not pending'; END IF;
  IF v_actor = v_req.requested_by OR v_actor = v_req.target_user_id THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'requester and target cannot approve';
  END IF;
  IF p_reason_code IS NULL OR p_reason_code !~ '^[a-z0-9_]{1,64}$' THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'a controlled reason code is required';
  END IF;
  IF v_req.operation IN ('suspend_membership', 'revoke_membership', 'reactivate_membership') THEN
    IF NOT app_private.actor_has_role(v_req.institution_id, NULL, ARRAY['admin']::public.app_role[]) THEN
      RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'membership decision requires an institution administrator';
    END IF;
  ELSIF NOT app_private.actor_has_role(v_req.institution_id, v_req.requested_branch_id, ARRAY['admin']::public.app_role[]) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'role decision scope is not authorized';
  END IF;

  IF p_approve THEN
    SELECT im.status INTO v_membership_status FROM public.institution_memberships im
    WHERE im.id = v_req.membership_id AND im.institution_id = v_req.institution_id
      AND im.user_id = v_req.target_user_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'target membership no longer exists'; END IF;
    IF (v_req.operation = 'grant_role' AND v_membership_status <> 'active')
      OR (v_req.operation = 'suspend_membership' AND v_membership_status <> 'active')
      OR (v_req.operation = 'revoke_membership' AND v_membership_status NOT IN ('active','suspended'))
      OR (v_req.operation = 'reactivate_membership' AND v_membership_status <> 'suspended') THEN
      RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'target membership state changed; submit a new request';
    END IF;
    IF v_req.operation = 'grant_role' AND v_req.requested_scope_type = 'branch' AND NOT EXISTS (
      SELECT 1 FROM public.branch_memberships bm WHERE bm.institution_id = v_req.institution_id
        AND bm.branch_id = v_req.requested_branch_id AND bm.user_id = v_req.target_user_id AND bm.status = 'active'
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'target branch membership is no longer active';
    END IF;
    IF v_req.operation = 'grant_role' THEN
      INSERT INTO public.role_assignments (
        user_id, role, scope_type, institution_id, branch_id, institution_membership_id, status, starts_at, assigned_by
      ) VALUES (
        v_req.target_user_id, v_req.requested_role, v_req.requested_scope_type, v_req.institution_id,
        v_req.requested_branch_id, v_req.membership_id, 'active', statement_timestamp(), v_actor
      ) ON CONFLICT (user_id, role, scope_type, institution_id, branch_id)
      DO UPDATE SET status = 'active', starts_at = statement_timestamp(), ends_at = NULL,
        assigned_by = v_actor, updated_at = statement_timestamp()
      RETURNING id INTO v_assignment_id;
    ELSIF v_req.operation = 'revoke_role' THEN
      UPDATE public.role_assignments SET status = 'revoked', ends_at = statement_timestamp(), updated_at = statement_timestamp(), assigned_by = v_actor
      WHERE institution_membership_id = v_req.membership_id AND role = v_req.requested_role
        AND scope_type = v_req.requested_scope_type AND institution_id = v_req.institution_id
        AND branch_id IS NOT DISTINCT FROM v_req.requested_branch_id AND status = 'active'
      RETURNING id INTO v_assignment_id;
      IF v_assignment_id IS NULL THEN RAISE EXCEPTION USING ERRCODE = '55000', MESSAGE = 'role assignment is no longer active'; END IF;
    ELSIF v_req.operation = 'suspend_membership' THEN
      UPDATE public.institution_memberships SET status = 'suspended', suspended_at = statement_timestamp(), updated_at = statement_timestamp()
      WHERE id = v_req.membership_id AND status = 'active';
      UPDATE public.branch_memberships SET status = 'suspended', suspended_at = statement_timestamp(), updated_at = statement_timestamp()
      WHERE institution_membership_id = v_req.membership_id AND status = 'active';
      UPDATE public.role_assignments SET status = 'suspended', updated_at = statement_timestamp(), assigned_by = v_actor
      WHERE institution_membership_id = v_req.membership_id AND status = 'active';
    ELSIF v_req.operation = 'revoke_membership' THEN
      UPDATE public.institution_memberships SET status = 'revoked', revoked_at = statement_timestamp(), updated_at = statement_timestamp()
      WHERE id = v_req.membership_id AND status IN ('active', 'suspended');
      UPDATE public.branch_memberships SET status = 'revoked', revoked_at = statement_timestamp(), updated_at = statement_timestamp()
      WHERE institution_membership_id = v_req.membership_id AND status IN ('active', 'suspended');
      UPDATE public.role_assignments SET status = 'revoked', ends_at = statement_timestamp(), updated_at = statement_timestamp(), assigned_by = v_actor
      WHERE institution_membership_id = v_req.membership_id AND status IN ('active', 'suspended');
    ELSIF v_req.operation = 'reactivate_membership' THEN
      UPDATE public.institution_memberships SET status = 'active', activated_at = statement_timestamp(), suspended_at = NULL, updated_at = statement_timestamp()
      WHERE id = v_req.membership_id AND status = 'suspended';
      UPDATE public.branch_memberships SET status = 'active', activated_at = statement_timestamp(), suspended_at = NULL, updated_at = statement_timestamp()
      WHERE institution_membership_id = v_req.membership_id AND status = 'suspended';
      UPDATE public.role_assignments SET status = 'active', updated_at = statement_timestamp(), assigned_by = v_actor
      WHERE institution_membership_id = v_req.membership_id AND status = 'suspended';
    END IF;
    v_outcome := 'applied';
    INSERT INTO public.provisioning_events (institution_id, branch_id, actor_user_id, subject_user_id, access_change_request_id, event_type)
    VALUES (v_req.institution_id, v_req.branch_id, v_actor, v_req.target_user_id, v_req.id, 'access_change_applied');
    INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code)
    VALUES (v_req.institution_id, v_req.branch_id, v_actor, 'access_change.applied', 'access_change_request', v_req.id, v_req.request_id, 'accepted', p_reason_code);
  ELSE
    v_outcome := 'rejected';
    INSERT INTO public.provisioning_events (institution_id, branch_id, actor_user_id, subject_user_id, access_change_request_id, event_type)
    VALUES (v_req.institution_id, v_req.branch_id, v_actor, v_req.target_user_id, v_req.id, 'access_change_rejected');
    INSERT INTO public.audit_events (institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome, reason_code)
    VALUES (v_req.institution_id, v_req.branch_id, v_actor, 'access_change.rejected', 'access_change_request', v_req.id, v_req.request_id, 'rejected', p_reason_code);
  END IF;
  UPDATE public.access_change_requests SET status = v_outcome, decision_by = v_actor, decision_reason_code = p_reason_code,
    applied_role_assignment_id = v_assignment_id, decided_at = statement_timestamp(),
    applied_at = CASE WHEN p_approve THEN statement_timestamp() ELSE NULL END
  WHERE id = v_req.id;
  RETURN v_outcome;
END;
$$;

CREATE FUNCTION public.get_current_access_context()
RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = pg_catalog, pg_temp
AS $$
  SELECT jsonb_build_object(
    'userId', (SELECT auth.uid()),
    'memberships', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'institutionId', im.institution_id,
        'membershipId', im.id,
        'membershipStatus', im.status,
        'roles', COALESCE((
          SELECT jsonb_agg(jsonb_build_object(
            'role', ra.role, 'scope', ra.scope_type, 'branchId', ra.branch_id, 'status', ra.status,
            'startsAt', ra.starts_at, 'endsAt', ra.ends_at
          ) ORDER BY ra.role, ra.scope_type, ra.branch_id)
          FROM public.role_assignments ra WHERE ra.institution_membership_id = im.id
        ), '[]'::jsonb),
        'branches', COALESCE((
          SELECT jsonb_agg(jsonb_build_object('branchId', bm.branch_id, 'status', bm.status) ORDER BY bm.branch_id)
          FROM public.branch_memberships bm WHERE bm.institution_membership_id = im.id
        ), '[]'::jsonb)
      ) ORDER BY im.institution_id)
      FROM public.institution_memberships im WHERE im.user_id = (SELECT auth.uid())
    ), '[]'::jsonb)
  );
$$;

-- Prevent PostgreSQL's default PUBLIC EXECUTE on every new function. Internal helpers
-- are callable only in authenticated RLS context; mutations are narrow RPC entry points.
REVOKE ALL ON FUNCTION app_private.actor_has_active_membership(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION app_private.actor_has_role(uuid, uuid, public.app_role[]) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION app_private.actor_can_access_batch(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION app_private.actor_can_access_student(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION app_private.actor_can_access_membership(uuid, uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION app_private.actor_can_access_invitation(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION app_private.actor_can_access_change_request(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION app_private.actor_has_active_membership(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.actor_has_role(uuid, uuid, public.app_role[]) TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.actor_can_access_batch(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.actor_can_access_student(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.actor_can_access_membership(uuid, uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.actor_can_access_invitation(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION app_private.actor_can_access_change_request(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.request_invitation(uuid, uuid, uuid, text, public.app_role) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_invitation_delivery(uuid, uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.accept_invitation(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.revoke_invitation(uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.request_access_change(uuid, uuid, text, public.app_role, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.decide_access_change(uuid, boolean, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_current_access_context() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_invitation(uuid, uuid, uuid, text, public.app_role) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_invitation_delivery(uuid, uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.accept_invitation(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.revoke_invitation(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_access_change(uuid, uuid, text, public.app_role, text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.decide_access_change(uuid, boolean, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_current_access_context() TO authenticated;
