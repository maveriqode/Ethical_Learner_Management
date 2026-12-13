BEGIN;
RESET ROLE;
SELECT plan(39);

SELECT has_table('public','admission_enquiries','admission_enquiries table exists');
SELECT has_table('public','admission_applications','admission_applications table exists');
SELECT has_table('public','courses','courses table exists');
SELECT has_table('public','mentor_profiles','mentor_profiles table exists');
SELECT has_table('public','batch_schedules','batch_schedules table exists');
SELECT has_table('public','attendance_sessions','attendance_sessions table exists');
SELECT has_table('public','attendance_records','attendance_records table exists');
SELECT has_table('public','learner_contacts','learner_contacts table exists');
SELECT has_table('public','private_document_metadata','private_document_metadata table exists');

SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.admission_enquiries'::regclass),'admission enquiries has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.admission_applications'::regclass),'admission applications has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.courses'::regclass),'courses has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.mentor_profiles'::regclass),'mentor profiles has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.batch_schedules'::regclass),'batch schedules has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.attendance_sessions'::regclass),'attendance sessions has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.attendance_records'::regclass),'attendance records has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.learner_contacts'::regclass),'learner contacts has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.private_document_metadata'::regclass),'private document metadata has RLS');

SELECT ok((SELECT count(*) > 0 FROM pg_policies WHERE schemaname='public' AND tablename='admission_enquiries'),'admission enquiries has policies');
SELECT ok((SELECT count(*) > 0 FROM pg_policies WHERE schemaname='public' AND tablename='admission_applications'),'admission applications has policies');
SELECT ok((SELECT count(*) > 0 FROM pg_policies WHERE schemaname='public' AND tablename='courses'),'courses has policies');
SELECT ok((SELECT count(*) > 0 FROM pg_policies WHERE schemaname='public' AND tablename='mentor_profiles'),'mentor profiles has policies');
SELECT ok((SELECT count(*) > 0 FROM pg_policies WHERE schemaname='public' AND tablename='batch_schedules'),'batch schedules has policies');
SELECT ok((SELECT count(*) > 0 FROM pg_policies WHERE schemaname='public' AND tablename='attendance_sessions'),'attendance sessions has policies');
SELECT ok((SELECT count(*) > 0 FROM pg_policies WHERE schemaname='public' AND tablename='attendance_records'),'attendance records has policies');
SELECT ok((SELECT count(*) > 0 FROM pg_policies WHERE schemaname='public' AND tablename='learner_contacts'),'learner contacts has policies');
SELECT ok((SELECT count(*) > 0 FROM pg_policies WHERE schemaname='public' AND tablename='private_document_metadata'),'private document metadata has policies');

SELECT ok((SELECT count(*)=2 FROM pg_trigger WHERE tgname IN ('admission_enquiries_audit','admission_applications_audit') AND NOT tgisinternal),'admission lifecycle audit triggers are installed');
SELECT ok((SELECT count(*)=1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='app_private' AND p.proname='actor_can_manage_student'),'learner management helper exists');
SELECT ok((SELECT count(*)=1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='app_private' AND p.proname='audit_academic_change'),'academic audit trigger function exists');

SELECT ok((SELECT count(*)=1 FROM pg_trigger WHERE tgname='admission_application_review_guard' AND NOT tgisinternal),'admission decisions require independent review trigger');

SELECT ok(has_function_privilege('authenticated','public.convert_approved_admission_application(uuid,uuid)','EXECUTE'),'authenticated may invoke guarded admission conversion RPC');
SELECT ok((SELECT pg_get_constraintdef(oid) LIKE '%student%' FROM pg_constraint WHERE conrelid='public.invitations'::regclass AND conname='invitations_requested_role_check'),'student is an allowed invitation role');
SELECT ok((SELECT pg_get_constraintdef(oid) LIKE '%student%' FROM pg_constraint WHERE conrelid='public.invitations'::regclass AND conname='invitations_student_branch_scope_check'),'student invitations require branch scope');

SELECT ok((SELECT count(*)=1 FROM pg_trigger WHERE tgname='admission_application_review_guard' AND (tgtype & 2)=2 AND NOT tgisinternal),'admission review guard also protects inserts');

SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='enrollments_student_branch_guard' AND NOT tgisinternal),'enrollment student profile must match its branch');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='attendance_records_scope_guard' AND NOT tgisinternal),'attendance requires an enrolled learner in the matching open session');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='assessment_submissions_scope_guard' AND NOT tgisinternal),'assessment submissions require own enrolled learner and server timestamp');

SELECT ok(position('accepted_verified_student_invitation_required' in pg_get_functiondef('public.convert_approved_admission_application(uuid,uuid)'::regprocedure))>0,'admission conversion requires accepted branch-scoped student invitation');

SELECT * FROM finish();
ROLLBACK;
