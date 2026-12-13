-- Phase 1T.1: enforce institution/branch lifecycle status in tenant authorization and access context.

CREATE OR REPLACE FUNCTION app_private.actor_has_role(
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
      ON im.id=ra.institution_membership_id
     AND im.institution_id=ra.institution_id
     AND im.user_id=ra.user_id
    JOIN public.institutions AS i
      ON i.id=ra.institution_id AND i.status='active'
    WHERE ra.user_id=(SELECT auth.uid())
      AND ra.institution_id=p_institution_id
      AND ra.role=ANY(p_roles)
      AND ra.status='active'
      AND ra.starts_at<=statement_timestamp()
      AND (ra.ends_at IS NULL OR ra.ends_at>statement_timestamp())
      AND im.status='active'
      AND (
        ra.scope_type='institution'
        OR (
          ra.scope_type='branch'
          AND p_branch_id IS NOT NULL
          AND ra.branch_id=p_branch_id
          AND EXISTS (
            SELECT 1 FROM public.branches b
            WHERE b.id=p_branch_id AND b.institution_id=p_institution_id AND b.status='active'
          )
          AND EXISTS (
            SELECT 1 FROM public.branch_memberships bm
            WHERE bm.institution_id=ra.institution_id
              AND bm.branch_id=ra.branch_id
              AND bm.user_id=ra.user_id
              AND bm.status='active'
          )
        )
      )
      AND (
        p_branch_id IS NULL
        OR EXISTS (
          SELECT 1 FROM public.branches b
          WHERE b.id=p_branch_id AND b.institution_id=p_institution_id AND b.status='active'
        )
      )
  );
$$;

CREATE OR REPLACE FUNCTION public.get_current_access_context()
RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = pg_catalog, pg_temp
AS $$
  SELECT jsonb_build_object(
    'userId',(SELECT auth.uid()),
    'platformRoles',COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'role',ra.role,'status',ra.status,'startsAt',ra.starts_at,'endsAt',ra.ends_at
      ) ORDER BY ra.role)
      FROM public.role_assignments ra
      WHERE ra.user_id=(SELECT auth.uid()) AND ra.scope_type='platform'
    ),'[]'::jsonb),
    'memberships',COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'institutionId',im.institution_id,
        'membershipId',im.id,
        'membershipStatus',im.status,
        'roles',COALESCE((
          SELECT jsonb_agg(jsonb_build_object(
            'role',ra.role,'scope',ra.scope_type,'branchId',ra.branch_id,'status',ra.status,
            'startsAt',ra.starts_at,'endsAt',ra.ends_at
          ) ORDER BY ra.role,ra.scope_type,ra.branch_id)
          FROM public.role_assignments ra WHERE ra.institution_membership_id=im.id
        ),'[]'::jsonb),
        'branches',COALESCE((
          SELECT jsonb_agg(jsonb_build_object('branchId',b.id,'status',b.status) ORDER BY b.id)
          FROM public.branches b
          WHERE b.institution_id=im.institution_id
            AND b.status='active'
            AND (
              EXISTS (
                SELECT 1 FROM public.branch_memberships bm
                WHERE bm.institution_membership_id=im.id AND bm.branch_id=b.id AND bm.status='active'
              )
              OR EXISTS (
                SELECT 1 FROM public.role_assignments ra
                WHERE ra.institution_membership_id=im.id AND ra.scope_type='institution' AND ra.status='active'
                  AND ra.starts_at<=statement_timestamp()
                  AND (ra.ends_at IS NULL OR ra.ends_at>statement_timestamp())
              )
            )
        ),'[]'::jsonb)
      ) ORDER BY im.institution_id)
      FROM public.institution_memberships im
      JOIN public.institutions i ON i.id=im.institution_id AND i.status='active'
      WHERE im.user_id=(SELECT auth.uid())
    ),'[]'::jsonb)
  );
$$;
