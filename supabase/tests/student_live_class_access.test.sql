BEGIN;
SELECT plan(10);

SELECT has_function('public','get_my_live_classes',ARRAY['uuid'],'Student live-class RPC exists');

SELECT ok(to_regprocedure('public.get_my_live_classes()') IS NULL,'Unscoped no-argument live-class RPC has been removed');

SELECT ok(
  (SELECT prosecdef FROM pg_catalog.pg_proc WHERE oid='public.get_my_live_classes(uuid)'::regprocedure),
  'Student live-class RPC is SECURITY DEFINER'
);

SELECT ok(
  (SELECT array_to_string(proconfig,',') LIKE 'search_path=pg_catalog%'
   FROM pg_catalog.pg_proc WHERE oid='public.get_my_live_classes(uuid)'::regprocedure),
  'Student live-class RPC pins a safe search_path'
);

SELECT ok(
  has_function_privilege('authenticated','public.get_my_live_classes(uuid)','EXECUTE'),
  'Authenticated users can call the student live-class RPC'
);

SELECT ok(
  NOT has_function_privilege('anon','public.get_my_live_classes(uuid)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.get_my_live_classes(uuid)','EXECUTE'),
  'Anonymous and service roles cannot call the student live-class RPC'
);

SELECT ok(
  pg_get_functiondef('public.get_my_live_classes(uuid)'::regprocedure) ILIKE '%sp.id = p_student_profile_id%'
  AND pg_get_functiondef('public.get_my_live_classes(uuid)'::regprocedure) ILIKE '%sp.user_id = v_actor%',
  'Live classes are bound to the exact profile owned by the authenticated student'
);

SELECT ok(
  pg_get_functiondef('public.get_my_live_classes(uuid)'::regprocedure) ILIKE '%e.status = ''active''%'
  AND pg_get_functiondef('public.get_my_live_classes(uuid)'::regprocedure) ILIKE '%im.status = ''active''%',
  'Live classes require active membership and active enrollment'
);

SELECT ok(
  pg_get_functiondef('public.get_my_live_classes(uuid)'::regprocedure) ILIKE '%actor_has_role%'
  AND pg_get_functiondef('public.get_my_live_classes(uuid)'::regprocedure) ILIKE '%student%',
  'Live class access requires the active student role'
);

SELECT is(
  pg_get_function_result('public.get_my_live_classes(uuid)'::regprocedure),
  'TABLE(id uuid, title text, provider text, starts_at timestamp with time zone, ends_at timestamp with time zone, status text, join_url text, batch_code text, batch_name text)',
  'Student live-class RPC returns only session and batch details'
);

SELECT * FROM finish();
ROLLBACK;
