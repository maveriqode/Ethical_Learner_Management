BEGIN;
SELECT plan(5);

INSERT INTO auth.users (id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
VALUES ('a1000000-0000-4000-8000-000000000001','authenticated','authenticated','login-id-test@example.test','',now(),'{}','{}',now(),now());

INSERT INTO public.role_assignments (user_id, role, scope_type, status, starts_at)
VALUES ('a1000000-0000-4000-8000-000000000001','super_admin','platform','active',statement_timestamp());

SELECT ok(
  (SELECT login_id ~ '^EL-[A-F0-9]{12}$' FROM app_private.user_login_ids WHERE user_id='a1000000-0000-4000-8000-000000000001'),
  'active role assignment receives a generated Admin ID'
);

SELECT set_config('test.expected_login_id',(SELECT login_id FROM app_private.user_login_ids WHERE user_id='a1000000-0000-4000-8000-000000000001'),true);
SELECT set_config('request.jwt.claims','{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;

SELECT is(
  public.get_my_login_id(),
  current_setting('test.expected_login_id'),
  'authenticated user can retrieve only their own Admin ID'
);
SELECT ok(NOT has_table_privilege('authenticated','app_private.user_login_ids','SELECT'),
  'authenticated users cannot enumerate private Admin ID mappings');
SELECT ok(NOT has_function_privilege('anon','public.resolve_login_email(text)','EXECUTE'),
  'anonymous users cannot resolve Admin IDs to recovery emails');
SELECT ok(has_function_privilege('service_role','public.resolve_login_email(text)','EXECUTE'),
  'only the server service role can resolve Admin IDs for password auth');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
