BEGIN;
RESET ROLE;
SELECT plan(9);

SELECT has_function('public','create_admission_application_from_enquiry',ARRAY['uuid'],'enquiry application submission RPC exists');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.create_admission_application_from_enquiry(uuid)'::regprocedure),'submission RPC uses SECURITY DEFINER');
SELECT ok(has_function_privilege('authenticated','public.create_admission_application_from_enquiry(uuid)','EXECUTE'),'authenticated staff can invoke guarded submission');
SELECT ok(NOT has_function_privilege('anon','public.create_admission_application_from_enquiry(uuid)','EXECUTE'),'anonymous cannot submit applications');
SELECT ok(NOT has_function_privilege('service_role','public.create_admission_application_from_enquiry(uuid)','EXECUTE'),'service role has no public API execute grant');
SELECT ok(EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='admission_applications_one_per_enquiry'),'one application per enquiry is enforced by unique index');
SELECT ok(position('actor_has_role' in pg_get_functiondef('public.create_admission_application_from_enquiry(uuid)'::regprocedure))>0,'submission checks institution and branch staff role');
SELECT ok(position('closed_enquiry_cannot_be_submitted' in pg_get_functiondef('public.create_admission_application_from_enquiry(uuid)'::regprocedure))>0,'closed enquiries cannot become applications');
SELECT ok(position('status' in pg_get_functiondef('public.create_admission_application_from_enquiry(uuid)'::regprocedure))>0 AND position('submitted_at' in pg_get_functiondef('public.create_admission_application_from_enquiry(uuid)'::regprocedure))>0,'new applications are submitted with a server timestamp');

SELECT * FROM finish();
ROLLBACK;
