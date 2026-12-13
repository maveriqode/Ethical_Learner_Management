BEGIN;
RESET ROLE;
SELECT plan(94);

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

SELECT ok(has_function_privilege('authenticated','public.convert_approved_admission_application(uuid,uuid,uuid)','EXECUTE'),'authenticated may invoke guarded direct-onboarding admission conversion RPC');
SELECT ok(NOT has_function_privilege('anon','public.convert_approved_admission_application(uuid,uuid,uuid)','EXECUTE'),'anonymous cannot invoke admission conversion');
SELECT ok(
  NOT has_function_privilege('anon','public.convert_approved_admission_application(uuid,uuid)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.convert_approved_admission_application(uuid,uuid)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.convert_approved_admission_application(uuid,uuid)','EXECUTE'),
  'invitation-dependent admission conversion RPC is retired for all API roles'
);

SELECT ok((SELECT count(*)=1 FROM pg_trigger WHERE tgname='admission_application_review_guard' AND (tgtype & 2)=2 AND NOT tgisinternal),'admission review guard also protects inserts');

SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='enrollments_student_branch_guard' AND NOT tgisinternal),'enrollment student profile must match its branch');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='attendance_records_scope_guard' AND NOT tgisinternal),'attendance requires an enrolled learner in the matching open session');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='assessment_submissions_scope_guard' AND NOT tgisinternal),'assessment submissions require own enrolled learner and server timestamp');

SELECT ok(position('active_branch_student_account_required' in pg_get_functiondef('public.convert_approved_admission_application(uuid,uuid,uuid)'::regprocedure))>0,'admission conversion requires an active branch-scoped direct student account');
SELECT ok(position('accepted_verified_student_invitation_required' in pg_get_functiondef('public.convert_approved_admission_application(uuid,uuid,uuid)'::regprocedure))=0,'admission conversion no longer depends on invitation acceptance');


SELECT has_table('public','guardian_relationships','guardian relationship table exists');
SELECT has_table('public','guardian_consent_records','guardian consent table exists');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.guardian_relationships'::regclass),'guardian relationships has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.guardian_consent_records'::regclass),'guardian consent records has RLS');
SELECT ok((SELECT count(*)>0 FROM pg_policies WHERE schemaname='public' AND tablename='guardian_relationships'),'guardian relationships has scoped policies');
SELECT ok((SELECT count(*)>0 FROM pg_policies WHERE schemaname='public' AND tablename='guardian_consent_records'),'guardian consent records has scoped policies');
SELECT ok(has_function_privilege('authenticated','public.create_guardian_relationship(uuid,text,text,text,text,text,text)','EXECUTE'),'authenticated can invoke guarded relationship creation');
SELECT ok(has_function_privilege('authenticated','public.verify_guardian_relationship(uuid,text)','EXECUTE'),'authenticated can invoke guarded relationship verification');
SELECT ok(has_function_privilege('authenticated','public.record_guardian_consent(uuid,text,text,text,text,text,timestamptz)','EXECUTE'),'authenticated can invoke guarded consent recording');
SELECT ok(has_function_privilege('authenticated','public.withdraw_guardian_consent(uuid)','EXECUTE'),'authenticated can invoke guarded consent withdrawal');
SELECT ok(NOT has_table_privilege('authenticated','public.guardian_relationships','INSERT'),'guardian relationship direct insert is revoked');
SELECT ok(NOT has_table_privilege('authenticated','public.guardian_relationships','UPDATE'),'guardian relationship direct update is revoked');
SELECT ok(NOT has_table_privilege('authenticated','public.guardian_relationships','DELETE'),'guardian relationship direct delete is revoked');
SELECT ok(NOT has_table_privilege('authenticated','public.guardian_consent_records','INSERT'),'guardian consent direct insert is revoked');
SELECT ok(NOT has_table_privilege('authenticated','public.guardian_consent_records','UPDATE'),'guardian consent direct update is revoked');
SELECT ok(NOT has_table_privilege('authenticated','public.guardian_consent_records','DELETE'),'guardian consent direct delete is revoked');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.create_guardian_relationship(uuid,text,text,text,text,text,text)'::regprocedure),'relationship creation uses security definer');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.verify_guardian_relationship(uuid,text)'::regprocedure),'relationship verification uses security definer');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.record_guardian_consent(uuid,text,text,text,text,text,timestamptz)'::regprocedure),'consent recording uses security definer');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.withdraw_guardian_consent(uuid)'::regprocedure),'consent withdrawal uses security definer');
SELECT ok(NOT has_function_privilege('anon','public.create_guardian_relationship(uuid,text,text,text,text,text,text)','EXECUTE'),'anonymous cannot create guardian relationships');
SELECT ok(NOT has_function_privilege('anon','public.verify_guardian_relationship(uuid,text)','EXECUTE'),'anonymous cannot verify guardian relationships');
SELECT ok(NOT has_function_privilege('anon','public.record_guardian_consent(uuid,text,text,text,text,text,timestamptz)','EXECUTE'),'anonymous cannot record guardian consent');
SELECT ok(NOT has_function_privilege('anon','public.withdraw_guardian_consent(uuid)','EXECUTE'),'anonymous cannot withdraw guardian consent');


SELECT ok(has_function_privilege('authenticated','public.revoke_guardian_relationship(uuid)','EXECUTE'),'authenticated can invoke guarded guardian relationship revocation');
SELECT ok(NOT has_function_privilege('anon','public.revoke_guardian_relationship(uuid)','EXECUTE'),'anonymous cannot revoke guardian relationships');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.revoke_guardian_relationship(uuid)'::regprocedure),'guardian relationship revocation uses security definer');
SELECT ok(position('lawful_guardian_relationship_required' in pg_get_functiondef('public.record_guardian_consent(uuid,text,text,text,text,text,timestamptz)'::regprocedure))>0,'guardian consent requires an eligible lawful relationship');


SELECT has_table('public','attendance_correction_requests','attendance correction request table exists');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.attendance_correction_requests'::regclass),'attendance correction requests has RLS');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='attendance_correction_requests' AND policyname='attendance_corrections_scoped_read'),'attendance correction reads are staff/batch scoped');
SELECT ok(has_function_privilege('authenticated','public.bulk_mark_attendance(uuid,jsonb)','EXECUTE'),'authenticated can invoke bulk attendance RPC');
SELECT ok(has_function_privilege('authenticated','public.request_attendance_correction(uuid,text,text,text)','EXECUTE'),'authenticated can request attendance correction');
SELECT ok(has_function_privilege('authenticated','public.review_attendance_correction(uuid,boolean,text)','EXECUTE'),'authenticated can review attendance correction');
SELECT ok(NOT has_function_privilege('anon','public.bulk_mark_attendance(uuid,jsonb)','EXECUTE'),'anonymous cannot bulk mark attendance');
SELECT ok(NOT has_function_privilege('anon','public.request_attendance_correction(uuid,text,text,text)','EXECUTE'),'anonymous cannot request attendance correction');
SELECT ok(NOT has_function_privilege('anon','public.review_attendance_correction(uuid,boolean,text)','EXECUTE'),'anonymous cannot review attendance correction');
SELECT ok(NOT has_table_privilege('authenticated','public.attendance_records','INSERT'),'attendance records cannot be inserted directly');
SELECT ok(NOT has_table_privilege('authenticated','public.attendance_records','UPDATE'),'attendance records cannot be updated directly');
SELECT ok(NOT has_table_privilege('authenticated','public.attendance_records','DELETE'),'attendance records cannot be deleted directly');
SELECT ok(NOT has_table_privilege('authenticated','public.attendance_correction_requests','INSERT'),'correction requests cannot be inserted directly');
SELECT ok(NOT has_table_privilege('authenticated','public.attendance_correction_requests','UPDATE'),'correction decisions cannot be updated directly');
SELECT ok(NOT has_table_privilege('authenticated','public.attendance_correction_requests','DELETE'),'correction requests cannot be deleted directly');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.bulk_mark_attendance(uuid,jsonb)'::regprocedure),'bulk attendance RPC uses security definer');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.request_attendance_correction(uuid,text,text,text)'::regprocedure),'attendance correction request uses security definer');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.review_attendance_correction(uuid,boolean,text)'::regprocedure),'attendance correction review uses security definer');
SELECT ok(position('attendance_session_not_open' in pg_get_functiondef('public.bulk_mark_attendance(uuid,jsonb)'::regprocedure))>0,'bulk attendance requires an open session');
SELECT ok(position('attendance_student_must_be_active_in_batch' in pg_get_functiondef('public.bulk_mark_attendance(uuid,jsonb)'::regprocedure))>0,'bulk attendance validates active batch enrollment');
SELECT ok(position('attendance_correction_requires_locked_session' in pg_get_functiondef('public.request_attendance_correction(uuid,text,text,text)'::regprocedure))>0,'attendance correction requires a locked session');
SELECT ok(position('correction_requester_cannot_review' in pg_get_functiondef('public.review_attendance_correction(uuid,boolean,text)'::regprocedure))>0,'correction requester cannot review their own request');
SELECT ok(EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='attendance_correction_one_pending_per_record'),'only one pending correction can exist per attendance record');
SELECT ok(EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.attendance_records'::regclass AND conname='attendance_record_correction_shape'),'attendance correction audit metadata is all-or-none');

SELECT ok(position('NEW.reviewed_by := auth.uid()' in pg_get_functiondef('app_private.guard_admission_application_review()'::regprocedure))>0,'admission reviewer identity is assigned by the database trigger');
SELECT ok(position('NEW.reviewed_at := statement_timestamp()' in pg_get_functiondef('app_private.guard_admission_application_review()'::regprocedure))>0,'admission review timestamp is server-generated and cannot be backdated');

SELECT * FROM finish();
ROLLBACK;
