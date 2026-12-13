BEGIN;
SELECT plan(14);

SELECT has_function('public','set_course_status',ARRAY['uuid','text'],'Course status RPC exists');
SELECT ok((SELECT prosecdef FROM pg_catalog.pg_proc WHERE oid='public.set_course_status(uuid,text)'::regprocedure),'Course status RPC is SECURITY DEFINER');
SELECT ok((SELECT array_to_string(proconfig,',') LIKE 'search_path=pg_catalog%' FROM pg_catalog.pg_proc WHERE oid='public.set_course_status(uuid,text)'::regprocedure),'Course status RPC pins search_path');
SELECT ok(has_function_privilege('authenticated','public.set_course_status(uuid,text)','EXECUTE'),'Authenticated can execute course status RPC');
SELECT ok(NOT has_function_privilege('anon','public.set_course_status(uuid,text)','EXECUTE') AND NOT has_function_privilege('service_role','public.set_course_status(uuid,text)','EXECUTE'),'Anon and service role cannot execute course status RPC');
SELECT ok(pg_get_functiondef('public.set_course_status(uuid,text)'::regprocedure) ILIKE '%actor_has_role%' AND pg_get_functiondef('public.set_course_status(uuid,text)'::regprocedure) ILIKE '%admin%','Course status RPC checks institution admin scope');

SELECT has_function('public','set_academic_batch_status',ARRAY['uuid','text'],'Batch status RPC exists');
SELECT ok((SELECT prosecdef FROM pg_catalog.pg_proc WHERE oid='public.set_academic_batch_status(uuid,text)'::regprocedure),'Batch status RPC is SECURITY DEFINER');
SELECT ok((SELECT array_to_string(proconfig,',') LIKE 'search_path=pg_catalog%' FROM pg_catalog.pg_proc WHERE oid='public.set_academic_batch_status(uuid,text)'::regprocedure),'Batch status RPC pins search_path');
SELECT ok(has_function_privilege('authenticated','public.set_academic_batch_status(uuid,text)','EXECUTE'),'Authenticated can execute batch status RPC');
SELECT ok(NOT has_function_privilege('anon','public.set_academic_batch_status(uuid,text)','EXECUTE') AND NOT has_function_privilege('service_role','public.set_academic_batch_status(uuid,text)','EXECUTE'),'Anon and service role cannot execute batch status RPC');
SELECT ok(pg_get_functiondef('public.set_academic_batch_status(uuid,text)'::regprocedure) ILIKE '%actor_has_role%' AND pg_get_functiondef('public.set_academic_batch_status(uuid,text)'::regprocedure) ILIKE '%admissions%','Batch status RPC checks admin/admissions scope');

SELECT ok(pg_get_functiondef('public.set_course_status(uuid,text)'::regprocedure) ILIKE '%request_id%' AND pg_get_functiondef('public.set_course_status(uuid,text)'::regprocedure) ILIKE '%gen_random_uuid%','Course status audit events use unique request identifiers');
SELECT ok(pg_get_functiondef('public.set_academic_batch_status(uuid,text)'::regprocedure) ILIKE '%request_id%' AND pg_get_functiondef('public.set_academic_batch_status(uuid,text)'::regprocedure) ILIKE '%gen_random_uuid%','Batch status audit events use unique request identifiers');

SELECT * FROM finish();
ROLLBACK;
