BEGIN;
SELECT plan(23);

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  'a2000000-0000-4000-8000-000000000001',
  'authenticated', 'authenticated', 'platform-admin-test@example.test',
  'platform-password-hash', statement_timestamp(), '{}', '{}', now(), now()
);

INSERT INTO public.institutions(id, slug, display_name, status)
VALUES ('a2000000-0000-4000-8000-000000000010', 'activation-tenant', 'Activation Tenant', 'active');

INSERT INTO public.role_assignments(user_id, role, scope_type, status, starts_at)
VALUES ('a2000000-0000-4000-8000-000000000001', 'super_admin', 'platform', 'active', statement_timestamp());

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"a2000000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT set_config(
  'test.activation_id',
  (public.create_initial_admin_activation(
    'a2000000-0000-4000-8000-000000000020',
    'a2000000-0000-4000-8000-000000000010',
    'first-admin-test@example.test',
    repeat('a', 64)
  )->>'activationId'),
  true
);

SELECT ok(
  current_setting('test.activation_id') ~ '^[0-9a-f-]{36}$',
  'Super Admin can create a one-time initial admin activation'
);

RESET ROLE;
SET LOCAL ROLE service_role;

SELECT ok(
  public.prepare_initial_admin_activation(
    current_setting('test.activation_id')::uuid,
    'first-admin-test@example.test',
    repeat('b', 64)
  ) IS NULL,
  'an incorrect activation code is rejected'
);

SELECT is(
  public.prepare_initial_admin_activation(
    current_setting('test.activation_id')::uuid,
    'first-admin-test@example.test',
    repeat('a', 64)
  )->>'needsPasswordSetup',
  'true',
  'a valid activation code permits an OTP request and requires a new password'
);

RESET ROLE;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  'a2000000-0000-4000-8000-000000000002',
  'authenticated', 'authenticated', 'first-admin-test@example.test',
  '', NULL, '{}', '{}', now(), now()
);

UPDATE auth.users
SET email_confirmed_at = statement_timestamp()
WHERE id = 'a2000000-0000-4000-8000-000000000002';

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"a2000000-0000-4000-8000-000000000002","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT is(
  public.get_initial_admin_activation_context(current_setting('test.activation_id')::uuid)->>'needsPasswordSetup',
  'true',
  'verified recipient sees password setup required for a new account'
);

SELECT is(
  public.activate_initial_admin(current_setting('test.activation_id')::uuid, repeat('a', 64))->>'status',
  'password_required',
  'activation cannot grant access before a password is set'
);

RESET ROLE;
UPDATE auth.users
SET encrypted_password = 'new-admin-password-hash'
WHERE id = 'a2000000-0000-4000-8000-000000000002';

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"a2000000-0000-4000-8000-000000000002","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT is(
  public.activate_initial_admin(current_setting('test.activation_id')::uuid, repeat('a', 64))->>'status',
  'activated',
  'verified recipient with a password can activate the institution role'
);

SELECT ok(
  public.get_my_login_id() ~ '^EL-[A-F0-9]{12}$',
  'activation creates an Admin ID through the existing role-assignment trigger'
);

SELECT is(
  (SELECT status FROM public.institution_memberships
   WHERE institution_id = 'a2000000-0000-4000-8000-000000000010'
     AND user_id = 'a2000000-0000-4000-8000-000000000002'),
  'active',
  'institution membership is active only after successful activation'
);

SELECT set_config(
  'test.original_membership_id',
  (SELECT id::text FROM public.institution_memberships
   WHERE institution_id = 'a2000000-0000-4000-8000-000000000010'
     AND user_id = 'a2000000-0000-4000-8000-000000000002'),
  true
);

SELECT is(
  (SELECT count(*)::integer FROM public.role_assignments
   WHERE institution_id = 'a2000000-0000-4000-8000-000000000010'
     AND user_id = 'a2000000-0000-4000-8000-000000000002'
     AND role = 'admin' AND status = 'active'),
  1,
  'exactly one Institution Admin role is created'
);

SELECT is(
  public.activate_initial_admin(current_setting('test.activation_id')::uuid, repeat('a', 64))->>'status',
  'already_used',
  'an activation code cannot be replayed'
);

RESET ROLE;

-- Simulate a prior admin account whose tenant membership and assignment were
-- revoked. Re-onboarding must reuse those rows instead of violating the
-- institution/user and role/scope unique constraints.
UPDATE public.institution_memberships
SET status = 'revoked', revoked_at = statement_timestamp(), updated_at = statement_timestamp()
WHERE institution_id = 'a2000000-0000-4000-8000-000000000010'
  AND user_id = 'a2000000-0000-4000-8000-000000000002';

UPDATE public.role_assignments
SET status = 'revoked', ends_at = statement_timestamp(), updated_at = statement_timestamp()
WHERE institution_id = 'a2000000-0000-4000-8000-000000000010'
  AND user_id = 'a2000000-0000-4000-8000-000000000002'
  AND role = 'admin' AND scope_type = 'institution';

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"a2000000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT set_config(
  'test.reactivation_id',
  (public.create_initial_admin_activation(
    'a2000000-0000-4000-8000-000000000021',
    'a2000000-0000-4000-8000-000000000010',
    'first-admin-test@example.test',
    repeat('c', 64)
  )->>'activationId'),
  true
);

SELECT ok(
  current_setting('test.reactivation_id') ~ '^[0-9a-f-]{36}
  'legacy first-admin invitation request RPC is disabled'
);

SELECT ok(
  NOT has_function_privilege('authenticated', 'public.record_initial_admin_invitation_delivery(uuid,uuid,text)', 'EXECUTE'),
  'legacy first-admin invitation delivery RPC is disabled'
);

SELECT ok(
  NOT has_function_privilege('anon', 'public.prepare_initial_admin_activation(uuid,text,text)', 'EXECUTE'),
  'anonymous callers cannot invoke the activation-code verifier directly'
);

SELECT ok(
  has_function_privilege('service_role', 'public.prepare_initial_admin_activation(uuid,text,text)', 'EXECUTE'),
  'only the trusted service role can invoke the activation-code verifier'
);

SELECT ok(
  NOT has_table_privilege('authenticated', 'app_private.initial_admin_activations', 'SELECT'),
  'activation records and code hashes remain private'
);

SELECT * FROM finish();
ROLLBACK;
,
  'Super Admin can issue a fresh activation for a previously revoked membership'
);

RESET ROLE;
SET LOCAL ROLE service_role;

SELECT is(
  public.prepare_initial_admin_activation(
    current_setting('test.reactivation_id')::uuid,
    'first-admin-test@example.test',
    repeat('c', 64)
  )->>'needsPasswordSetup',
  'false',
  'a previously verified Auth account does not need a new password during re-onboarding'
);

RESET ROLE;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"a2000000-0000-4000-8000-000000000002","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT is(
  public.activate_initial_admin(current_setting('test.reactivation_id')::uuid, repeat('c', 64))->>'status',
  'activated',
  'a verified account can reactivate its revoked Institution Admin membership'
);

SELECT is(
  (SELECT id::text FROM public.institution_memberships
   WHERE institution_id = 'a2000000-0000-4000-8000-000000000010'
     AND user_id = 'a2000000-0000-4000-8000-000000000002'),
  current_setting('test.original_membership_id'),
  're-onboarding reuses the original tenant membership row'
);

SELECT is(
  (SELECT status FROM public.institution_memberships
   WHERE institution_id = 'a2000000-0000-4000-8000-000000000010'
     AND user_id = 'a2000000-0000-4000-8000-000000000002'),
  'active',
  'the revoked membership is reactivated with valid lifecycle timestamps'
);

SELECT is(
  (SELECT count(*)::integer FROM public.role_assignments
   WHERE institution_id = 'a2000000-0000-4000-8000-000000000010'
     AND user_id = 'a2000000-0000-4000-8000-000000000002'
     AND role = 'admin' AND status = 'active'),
  1,
  'exactly one Institution Admin role is active after re-onboarding'
);

SELECT is(
  (SELECT count(*)::integer FROM public.role_assignments
   WHERE institution_id = 'a2000000-0000-4000-8000-000000000010'
     AND user_id = 'a2000000-0000-4000-8000-000000000002'
     AND role = 'admin' AND scope_type = 'institution'),
  1,
  're-onboarding does not create a duplicate role assignment'
);

SELECT is(
  public.activate_initial_admin(current_setting('test.reactivation_id')::uuid, repeat('c', 64))->>'status',
  'already_used',
  'the reactivation code remains single-use'
);

RESET ROLE;

SELECT ok(
  NOT has_function_privilege('authenticated', 'public.request_initial_admin_invitation(uuid,uuid,text)', 'EXECUTE'),

  'legacy first-admin invitation request RPC is disabled'
);

SELECT ok(
  NOT has_function_privilege('authenticated', 'public.record_initial_admin_invitation_delivery(uuid,uuid,text)', 'EXECUTE'),
  'legacy first-admin invitation delivery RPC is disabled'
);

SELECT ok(
  NOT has_function_privilege('anon', 'public.prepare_initial_admin_activation(uuid,text,text)', 'EXECUTE'),
  'anonymous callers cannot invoke the activation-code verifier directly'
);

SELECT ok(
  has_function_privilege('service_role', 'public.prepare_initial_admin_activation(uuid,text,text)', 'EXECUTE'),
  'only the trusted service role can invoke the activation-code verifier'
);

SELECT ok(
  NOT has_table_privilege('authenticated', 'app_private.initial_admin_activations', 'SELECT'),
  'activation records and code hashes remain private'
);

SELECT * FROM finish();
ROLLBACK;
