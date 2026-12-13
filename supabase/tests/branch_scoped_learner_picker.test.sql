BEGIN;
SELECT plan(7);

SELECT has_function(
  'public',
  'list_branch_learner_options',
  ARRAY['uuid', 'uuid'],
  'Branch-scoped learner picker RPC exists'
);

SELECT ok(
  (SELECT p.prosecdef FROM pg_catalog.pg_proc p
   JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'list_branch_learner_options'),
  'Learner picker is SECURITY DEFINER'
);

SELECT ok(
  (SELECT p.proconfig IS NOT NULL
          AND array_to_string(p.proconfig, ',') LIKE 'search_path=pg_catalog%'
   FROM pg_catalog.pg_proc p
   JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'list_branch_learner_options'),
  'Learner picker pins a safe search_path'
);

SELECT ok(
  has_function_privilege('authenticated',
    'public.list_branch_learner_options(uuid,uuid)', 'EXECUTE'),
  'Authenticated users can invoke the learner picker'
);

SELECT ok(
  NOT has_function_privilege('anon',
    'public.list_branch_learner_options(uuid,uuid)', 'EXECUTE')
  AND NOT has_function_privilege('service_role',
    'public.list_branch_learner_options(uuid,uuid)', 'EXECUTE'),
  'Anonymous and service roles cannot invoke the learner picker'
);

SELECT ok(
  pg_get_functiondef('public.list_branch_learner_options(uuid,uuid)'::regprocedure)
    ILIKE '%actor_has_role%'
    AND pg_get_functiondef('public.list_branch_learner_options(uuid,uuid)'::regprocedure)
    ILIKE '%finance%',
  'Learner picker enforces the institution and branch role scope'
);

SELECT is(
  pg_get_function_result('public.list_branch_learner_options(uuid,uuid)'::regprocedure),
  'TABLE(student_profile_id uuid, display_name text, status text)',
  'Learner picker returns only minimal learner option fields'
);

SELECT * FROM finish();
ROLLBACK;
