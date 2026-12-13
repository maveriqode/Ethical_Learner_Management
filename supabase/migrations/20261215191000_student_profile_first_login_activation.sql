-- Student profile repair for accounts activated before profile creation was added.
-- The first-login function is defined later, after the pending-provisioning table
-- is created by 20261216220000_direct_temporary_password_onboarding.sql.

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
