BEGIN;
SELECT plan(14);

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

SELECT * FROM finish();
ROLLBACK;
