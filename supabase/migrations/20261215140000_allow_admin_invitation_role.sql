ALTER TABLE public.invitations
  DROP CONSTRAINT IF EXISTS invitations_requested_role_check;
ALTER TABLE public.invitations
  ADD CONSTRAINT invitations_requested_role_check
  CHECK (requested_role = ANY (ARRAY[
    'admin'::public.app_role,
    'admissions'::public.app_role,
    'finance'::public.app_role,
    'mentor'::public.app_role,
    'student'::public.app_role
  ]));
