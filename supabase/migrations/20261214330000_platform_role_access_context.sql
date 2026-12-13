-- Phase 1P.1: include platform-scoped roles in the authenticated access context.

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
      FROM public.institution_memberships im WHERE im.user_id=(SELECT auth.uid())
    ),'[]'::jsonb)
  );
$$;
