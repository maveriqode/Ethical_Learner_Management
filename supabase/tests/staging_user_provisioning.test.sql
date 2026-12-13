BEGIN;
SELECT plan(23);

SELECT ok(
  has_function_privilege('authenticated','public.authorize_staging_user_creation(uuid,uuid,public.app_role,text)','EXECUTE'),
  'authenticated callers may request staging account preflight'
);
SELECT ok(
  NOT has_function_privilege('anon','public.authorize_staging_user_creation(uuid,uuid,public.app_role,text)','EXECUTE'),
  'anonymous callers cannot request staging account preflight'
);
SELECT ok(
  has_function_privilege('authenticated','public.provision_staging_user(uuid,uuid,uuid,public.app_role,text)','EXECUTE'),
  'authenticated callers may invoke the guarded provisioning RPC'
);
SELECT ok(
  NOT has_function_privilege('anon','public.provision_staging_user(uuid,uuid,uuid,public.app_role,text)','EXECUTE'),
  'anonymous callers cannot invoke the provisioning RPC'
);
SELECT ok(
  has_function_privilege('authenticated','public.list_managed_user_accounts(uuid)','EXECUTE'),
  'authenticated callers may request their authorized tenant user list'
);
SELECT ok(
  NOT has_function_privilege('anon','public.list_managed_user_accounts(uuid)','EXECUTE'),
  'anonymous callers cannot enumerate tenant user accounts'
);
SELECT ok(
  has_function_privilege('authenticated','public.can_reset_staging_user_password(uuid,uuid)','EXECUTE'),
  'authenticated callers may request a server-side password-reset authorization check'
);
SELECT ok(
  NOT has_function_privilege('anon','public.can_reset_staging_user_password(uuid,uuid)','EXECUTE'),
  'anonymous callers cannot request password-reset authorization'
);
SELECT ok(
  NOT has_table_privilege('authenticated','app_private.user_login_ids','SELECT'),
  'login ID mappings remain private from authenticated browser clients'
);
SELECT ok(
  position('nqautevgnztparltgcup.supabase.co' in pg_get_functiondef(
    'public.provision_staging_user(uuid,uuid,uuid,public.app_role,text)'::regprocedure
  )) > 0,
  'role provisioning is cryptographically scoped to the staging JWT issuer'
);


SELECT ok(
  has_function_privilege('authenticated','public.find_staging_auth_user_by_email(text)','EXECUTE'),
  'authenticated Super Admin sessions may resolve verified staging identities'
);
SELECT ok(
  NOT has_function_privilege('anon','public.find_staging_auth_user_by_email(text)','EXECUTE'),
  'anonymous callers cannot resolve existing Auth identities'
);
SELECT ok(
  has_function_privilege('authenticated','public.authorize_staging_user_attachment(uuid,uuid,uuid,public.app_role,text)','EXECUTE'),
  'authenticated callers may request guarded existing-account attachment'
);
SELECT ok(
  NOT has_function_privilege('anon','public.authorize_staging_user_attachment(uuid,uuid,uuid,public.app_role,text)','EXECUTE'),
  'anonymous callers cannot authorize existing-account attachment'
);

SELECT ok(
  has_function_privilege('service_role','public.create_pending_staging_user(uuid,uuid,uuid,public.app_role,text,uuid)','EXECUTE'),
  'only the server-side service role can create pending first-login accounts'
);
SELECT ok(
  NOT has_function_privilege('authenticated','public.create_pending_staging_user(uuid,uuid,uuid,public.app_role,text,uuid)','EXECUTE'),
  'browser users cannot create or alter pending provisioning records'
);
SELECT ok(
  has_function_privilege('service_role','public.complete_staging_user_first_login(uuid)','EXECUTE'),
  'the trusted first-login handler can activate the pending account after password change'
);
SELECT ok(
  NOT has_function_privilege('authenticated','public.complete_staging_user_first_login(uuid)','EXECUTE'),
  'users cannot directly activate their own pending tenant role'
);
SELECT ok(
  NOT has_table_privilege('authenticated','app_private.staging_pending_user_provisioning','SELECT'),
  'pending provisioning records remain private from browser clients'
);
SELECT ok(
  NOT has_table_privilege('authenticated','app_private.user_login_ids','SELECT'),
  'Login ID aliases remain private from browser clients'
);
SELECT ok(
  has_function_privilege('service_role','public.get_staging_user_login_id(uuid)','EXECUTE'),
  'server-side provisioning can retrieve the generated Login ID'
);

SELECT ok(
  position('INSERT INTO public.student_profiles' in pg_get_functiondef(
    'app_private.complete_staging_user_first_login(uuid)'::regprocedure
  )) > 0,
  'first-login activation creates a tenant-scoped student profile for student accounts'
);
SELECT is(
  (
    SELECT count(*)::integer
    FROM public.role_assignments ra
    JOIN public.institution_memberships im
      ON im.id=ra.institution_membership_id
     AND im.institution_id=ra.institution_id
     AND im.user_id=ra.user_id
    WHERE ra.role='student'
      AND ra.status='active'
      AND im.status='active'
      AND NOT EXISTS (
        SELECT 1 FROM public.student_profiles sp
        WHERE sp.institution_id=ra.institution_id
          AND sp.user_id=ra.user_id
      )
  ),
  0,
  'active student role assignments always have a linked student profile'
);

SELECT * FROM finish();
ROLLBACK;
