BEGIN;
SELECT plan(10);

SELECT has_function(
  'public',
  'update_institution_workspace_settings',
  ARRAY['uuid', 'text', 'text'],
  'Institution settings update RPC exists'
);

SELECT ok(
  (SELECT p.prosecdef FROM pg_catalog.pg_proc p
   JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'update_institution_workspace_settings'),
  'Institution settings RPC is SECURITY DEFINER'
);

SELECT ok(
  (SELECT p.proconfig IS NOT NULL
          AND array_to_string(p.proconfig, ',') LIKE 'search_path=pg_catalog%'
   FROM pg_catalog.pg_proc p
   JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'update_institution_workspace_settings'),
  'Institution settings RPC pins a safe search_path'
);

SELECT ok(
  has_function_privilege('authenticated',
    'public.update_institution_workspace_settings(uuid,text,text)', 'EXECUTE'),
  'Authenticated users can invoke the guarded settings RPC'
);

SELECT ok(
  NOT has_function_privilege('anon',
    'public.update_institution_workspace_settings(uuid,text,text)', 'EXECUTE')
  AND NOT has_function_privilege('service_role',
    'public.update_institution_workspace_settings(uuid,text,text)', 'EXECUTE'),
  'Anonymous and service roles cannot invoke the settings RPC'
);

SELECT ok(
  EXISTS (SELECT 1 FROM pg_catalog.pg_policies
          WHERE schemaname = 'public'
            AND tablename = 'audit_events'
            AND policyname = 'audit_events_read_platform_or_tenant'
            AND roles @> ARRAY['authenticated']::name[]),
  'Platform audit read policy is limited to authenticated sessions and Super Admin predicate'
);

SELECT ok(
  (SELECT qual ILIKE '%actor_is_super_admin%'
   FROM pg_catalog.pg_policies
   WHERE schemaname = 'public' AND tablename = 'audit_events'
     AND policyname = 'audit_events_read_platform_or_tenant'),
  'Platform audit policy checks the active Super Admin predicate'
);

SELECT ok(
  NOT has_table_privilege('authenticated', 'public.institutions', 'UPDATE'),
  'Institution settings cannot bypass the audited RPC through direct table updates'
);

SELECT ok(
  pg_get_functiondef('public.update_institution_workspace_settings(uuid,text,text)'::regprocedure) ILIKE '%request_id%'
  AND pg_get_functiondef('public.update_institution_workspace_settings(uuid,text,text)'::regprocedure) ILIKE '%gen_random_uuid%',
  'Institution settings audit events use a unique request identifier'
);

SELECT ok(
  pg_get_functiondef('public.update_institution_workspace_settings(uuid,text,text)'::regprocedure) ILIKE '%status=''active''%',
  'Institution settings can only update active institutions'
);

SELECT * FROM finish();
ROLLBACK;
