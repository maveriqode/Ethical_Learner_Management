BEGIN;
RESET ROLE;
SELECT plan(146);

SELECT has_table('public','fee_invoices','fee_invoices table exists');
SELECT has_table('public','fee_receipts','fee_receipts table exists');
SELECT has_table('public','assessments','assessments table exists');
SELECT has_table('public','assessment_submissions','assessment_submissions table exists');
SELECT has_table('public','live_class_sessions','live_class_sessions table exists');
SELECT has_table('public','learner_certificates','learner_certificates table exists');
SELECT has_table('public','institution_announcements','institution_announcements table exists');
SELECT has_table('public','user_notifications','user_notifications table exists');

SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.fee_invoices'::regclass),'fee invoices has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.fee_receipts'::regclass),'fee receipts has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.assessments'::regclass),'assessments has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.assessment_submissions'::regclass),'assessment submissions has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.live_class_sessions'::regclass),'live classes has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.learner_certificates'::regclass),'certificates has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.institution_announcements'::regclass),'announcements has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.user_notifications'::regclass),'notifications has RLS');

SELECT ok((SELECT count(*)>0 FROM pg_policies WHERE schemaname='public' AND tablename='fee_invoices'),'fee invoices has policies');
SELECT ok((SELECT count(*)>0 FROM pg_policies WHERE schemaname='public' AND tablename='fee_receipts'),'fee receipts has policies');
SELECT ok((SELECT count(*)>0 FROM pg_policies WHERE schemaname='public' AND tablename='assessments'),'assessments has policies');
SELECT ok((SELECT count(*)>0 FROM pg_policies WHERE schemaname='public' AND tablename='assessment_submissions'),'submissions has policies');
SELECT ok((SELECT count(*)>0 FROM pg_policies WHERE schemaname='public' AND tablename='live_class_sessions'),'live classes has policies');
SELECT ok((SELECT count(*)>0 FROM pg_policies WHERE schemaname='public' AND tablename='learner_certificates'),'certificates has policies');
SELECT ok((SELECT count(*)>0 FROM pg_policies WHERE schemaname='public' AND tablename='institution_announcements'),'announcements has policies');
SELECT ok((SELECT count(*)>0 FROM pg_policies WHERE schemaname='public' AND tablename='user_notifications'),'notifications has policies');

SELECT ok((SELECT count(*)=1 FROM pg_policies WHERE schemaname='public' AND tablename='assessment_submissions' AND policyname='assessment_submissions_student_insert' AND with_check LIKE '%marks_awarded%' AND with_check LIKE '%graded_by%'),'student submission insert cannot forge grading fields');
SELECT ok((SELECT count(*)=1 FROM pg_policies WHERE schemaname='public' AND tablename='fee_receipts' AND policyname='fee_receipts_finance_insert' AND with_check LIKE '%recorded%' ),'receipt insert is constrained to recorded finance entries');
SELECT ok((SELECT count(*)=1 FROM pg_policies WHERE schemaname='public' AND tablename='institution_announcements' AND policyname='announcements_scoped_read' AND qual LIKE '%actor_has_role%'),'announcement visibility requires branch role scope');
SELECT ok((SELECT count(*)=1 FROM pg_policies WHERE schemaname='public' AND tablename='user_notifications' AND policyname='notifications_recipient_read'),'notification inbox is recipient scoped');
SELECT ok((SELECT count(*)=1 FROM pg_policies WHERE schemaname='public' AND tablename='learner_certificates' AND policyname='certificates_scoped_read'),'certificate reads are learner/staff scoped');
SELECT ok((SELECT count(*)=1 FROM pg_policies WHERE schemaname='public' AND tablename='fee_receipts' AND policyname='fee_receipts_finance_read'),'receipt reads are finance scoped');
SELECT ok((SELECT count(*)=1 FROM pg_policies WHERE schemaname='public' AND tablename='assessments' AND policyname='assessments_batch_read'),'assessment reads use batch access');
SELECT ok((SELECT count(*)=1 FROM pg_policies WHERE schemaname='public' AND tablename='live_class_sessions' AND policyname='live_class_batch_read'),'live class reads use batch access');

SELECT ok((SELECT count(*)=1 FROM pg_policies WHERE schemaname='public' AND tablename='attendance_records' AND policyname='attendance_records_staff_insert' AND with_check LIKE '%status%'),'attendance inserts require an open session');
SELECT ok((SELECT count(*)=1 FROM pg_policies WHERE schemaname='public' AND tablename='attendance_records' AND policyname='attendance_records_staff_update' AND qual LIKE '%status%'),'attendance updates are blocked after session lock');
SELECT ok((SELECT count(*)=1 FROM pg_policies WHERE schemaname='public' AND tablename='assessment_submissions' AND policyname='assessment_submissions_student_insert' AND with_check LIKE '%published%'),'learner submissions require a published assessment window');

SELECT ok((SELECT count(*)=1 FROM pg_trigger WHERE tgname='fee_receipts_balance_guard' AND NOT tgisinternal),'fee receipt overpayment guard is installed');
SELECT ok((SELECT count(*)=1 FROM pg_trigger WHERE tgname='fee_receipts_audit' AND NOT tgisinternal),'fee receipt audit trigger is installed');

SELECT ok(has_function_privilege('authenticated','public.assign_mentor_to_batch(uuid,uuid,timestamp with time zone,timestamp with time zone)','EXECUTE'),'authenticated may invoke guarded mentor assignment RPC');
SELECT ok(has_function_privilege('authenticated','public.end_mentor_batch_assignment(uuid)','EXECUTE'),'authenticated may invoke guarded mentor assignment end RPC');

SELECT ok((SELECT count(*)=1 FROM pg_policies WHERE schemaname='public' AND tablename='assessment_submissions' AND policyname='assessment_submissions_scoped_read' AND qual LIKE '%actor_can_access_batch%'),'mentor submission reads are batch-assignment scoped');

SELECT ok((SELECT count(*)=1 FROM pg_trigger WHERE tgname='institution_announcement_fanout' AND NOT tgisinternal),'published announcements fan out to in-app notifications');
SELECT ok((SELECT count(*)=1 FROM information_schema.columns WHERE table_schema='public' AND table_name='user_notifications' AND column_name='source_entity_id'),'notification source entity is stored for idempotency');

SELECT ok(has_function_privilege('authenticated','public.issue_learner_certificate(uuid)','EXECUTE'),'authenticated may invoke admin-guarded certificate issue RPC');
SELECT ok(has_function_privilege('authenticated','public.revoke_learner_certificate(uuid)','EXECUTE'),'authenticated may invoke admin-guarded certificate revoke RPC');

SELECT ok(has_function_privilege('authenticated','public.issue_fee_invoice(uuid)','EXECUTE'),'authenticated may invoke finance-guarded invoice issue RPC');
SELECT ok(has_function_privilege('authenticated','public.void_fee_invoice(uuid)','EXECUTE'),'authenticated may invoke finance-guarded invoice void RPC');

SELECT ok(NOT has_table_privilege('authenticated','public.fee_invoices','UPDATE'),'invoice changes are restricted to guarded RPCs');
SELECT ok(NOT has_table_privilege('authenticated','public.learner_certificates','UPDATE'),'certificate lifecycle changes are restricted to guarded RPCs');
SELECT ok(NOT has_table_privilege('authenticated','public.user_notifications','UPDATE'),'notification content cannot be edited by recipients');
SELECT ok(has_column_privilege('authenticated','public.user_notifications','read_at','UPDATE'),'recipients can update only their notification read marker');

SELECT ok(has_function_privilege('authenticated','public.create_academic_batch(uuid,uuid,text,text)','EXECUTE'),'authenticated may invoke role-guarded batch creation RPC');

SELECT ok(has_function_privilege('authenticated','public.grade_assessment_submission(uuid,numeric,text)','EXECUTE'),'authenticated may invoke batch-scoped assessment grading RPC');

SELECT ok((SELECT count(*)=1 FROM pg_trigger WHERE tgname='fee_invoice_insert_guard' AND NOT tgisinternal),'fee invoices must start in draft');
SELECT ok((SELECT count(*)=1 FROM pg_trigger WHERE tgname='institution_announcement_insert_guard' AND NOT tgisinternal),'announcements must start in draft for publish fan-out');

SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='fee_invoice_student_branch_guard' AND NOT tgisinternal),'fee invoice student must belong to invoice branch');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='certificate_student_branch_guard' AND NOT tgisinternal),'certificate student must belong to certificate branch');

SELECT ok(has_function_privilege('authenticated','app_private.actor_is_super_admin()','EXECUTE'),'authenticated can evaluate platform super-admin identity helper');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='institutions' AND policyname='institutions_read_platform_or_member' AND qual LIKE '%actor_is_super_admin%'),'platform super-admin can read institution directory through RLS');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='branches' AND policyname='branches_read_platform_or_scoped' AND qual LIKE '%actor_is_super_admin%'),'platform super-admin can read branch directory through RLS');

SELECT ok(position('platformRoles' in pg_get_functiondef('public.get_current_access_context()'::regprocedure))>0,'access context includes platform-scoped role assignments');

SELECT ok(to_regclass('public.guardian_relationships') IS NOT NULL,'guardian relationship register table exists');
SELECT ok(to_regclass('public.guardian_consent_records') IS NOT NULL,'guardian consent register table exists');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.guardian_relationships'::regclass),'guardian relationship register has RLS enabled');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.guardian_consent_records'::regclass),'guardian consent register has RLS enabled');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='guardian_relationships' AND policyname='guardian_relationships_staff_read'),'guardian relationship reads are staff-scoped');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='guardian_consent_records' AND policyname='guardian_consent_staff_read'),'guardian consent reads are staff-scoped');
SELECT ok(NOT has_table_privilege('authenticated','public.guardian_relationships','INSERT'),'guardian relationships cannot be inserted directly by authenticated clients');
SELECT ok(NOT has_table_privilege('authenticated','public.guardian_consent_records','UPDATE'),'guardian consent cannot be updated directly by authenticated clients');
SELECT ok(has_function_privilege('authenticated','public.create_guardian_relationship(uuid,text,text,text,text,text,text)','EXECUTE'),'authorized staff can create guardian relationship requests');
SELECT ok(has_function_privilege('authenticated','public.verify_guardian_relationship(uuid,text)','EXECUTE'),'authorized staff can verify guardian relationships through guarded RPC');
SELECT ok(has_function_privilege('authenticated','public.record_guardian_consent(uuid,text,text,text,text,text,timestamptz)','EXECUTE'),'authorized staff can record purpose-specific consent through guarded RPC');
SELECT ok(has_function_privilege('authenticated','public.withdraw_guardian_consent(uuid)','EXECUTE'),'authorized staff can withdraw consent through guarded RPC');
SELECT ok(position('guardian_verification_independent_reviewer_required' in pg_get_functiondef('public.verify_guardian_relationship(uuid,text)'::regprocedure))>0,'guardian relationship verification requires an independent reviewer');
SELECT ok(position('guardian.consent_expired' in pg_get_functiondef('public.record_guardian_consent(uuid,text,text,text,text,text,timestamptz)'::regprocedure))>0,'consent expiry transitions are audited');


SELECT has_table('public','fee_invoice_installments','invoice installment schedule table exists');
SELECT has_table('public','fee_receipt_installment_allocations','receipt installment allocation table exists');
SELECT has_table('public','fee_refund_requests','refund request ledger table exists');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.fee_invoice_installments'::regclass),'invoice installments has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.fee_receipt_installment_allocations'::regclass),'receipt allocations has RLS');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.fee_refund_requests'::regclass),'refund requests has RLS');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='fee_invoice_installments' AND policyname='fee_installments_scoped_read'),'installment reads are owner/finance scoped');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='fee_receipt_installment_allocations' AND policyname='fee_allocations_scoped_read'),'allocation reads are owner/finance scoped');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='fee_refund_requests' AND policyname='fee_refunds_scoped_read'),'refund reads are owner/finance scoped');
SELECT ok(has_function_privilege('authenticated','public.create_fee_invoice_installments(uuid,jsonb)','EXECUTE'),'authenticated can invoke guarded installment schedule RPC');
SELECT ok(has_function_privilege('authenticated','public.request_fee_refund(uuid,bigint,text,text)','EXECUTE'),'authenticated can invoke guarded refund request RPC');
SELECT ok(has_function_privilege('authenticated','public.decide_fee_refund(uuid,boolean,text)','EXECUTE'),'authenticated can invoke guarded refund decision RPC');
SELECT ok(has_function_privilege('authenticated','public.record_fee_refund(uuid,text)','EXECUTE'),'authenticated can invoke guarded manual refund evidence RPC');
SELECT ok(NOT has_function_privilege('anon','public.create_fee_invoice_installments(uuid,jsonb)','EXECUTE'),'anonymous cannot create installment schedules');
SELECT ok(NOT has_function_privilege('anon','public.request_fee_refund(uuid,bigint,text,text)','EXECUTE'),'anonymous cannot request refunds');
SELECT ok(NOT has_function_privilege('anon','public.decide_fee_refund(uuid,boolean,text)','EXECUTE'),'anonymous cannot decide refunds');
SELECT ok(NOT has_function_privilege('anon','public.record_fee_refund(uuid,text)','EXECUTE'),'anonymous cannot record refunds');
SELECT ok(NOT has_table_privilege('authenticated','public.fee_invoice_installments','INSERT'),'installment schedules cannot be inserted directly');
SELECT ok(NOT has_table_privilege('authenticated','public.fee_invoice_installments','UPDATE'),'installment balances cannot be updated directly');
SELECT ok(NOT has_table_privilege('authenticated','public.fee_invoice_installments','DELETE'),'installment schedules cannot be deleted directly');
SELECT ok(NOT has_table_privilege('authenticated','public.fee_receipt_installment_allocations','INSERT'),'receipt allocations cannot be inserted directly');
SELECT ok(NOT has_table_privilege('authenticated','public.fee_receipt_installment_allocations','UPDATE'),'receipt allocations cannot be updated directly');
SELECT ok(NOT has_table_privilege('authenticated','public.fee_receipt_installment_allocations','DELETE'),'receipt allocations cannot be deleted directly');
SELECT ok(NOT has_table_privilege('authenticated','public.fee_refund_requests','INSERT'),'refund requests cannot be inserted directly');
SELECT ok(NOT has_table_privilege('authenticated','public.fee_refund_requests','UPDATE'),'refund decisions cannot be updated directly');
SELECT ok(NOT has_table_privilege('authenticated','public.fee_refund_requests','DELETE'),'refund requests cannot be deleted directly');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.create_fee_invoice_installments(uuid,jsonb)'::regprocedure),'installment schedule RPC uses security definer');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.request_fee_refund(uuid,bigint,text,text)'::regprocedure),'refund request RPC uses security definer');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.decide_fee_refund(uuid,boolean,text)'::regprocedure),'refund decision RPC uses security definer');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.record_fee_refund(uuid,text)'::regprocedure),'refund evidence RPC uses security definer');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='fee_receipts_allocate_installments' AND NOT tgisinternal),'receipt insertion allocates against scheduled installments');
SELECT ok(position('refund_requester_cannot_approve' in pg_get_functiondef('public.decide_fee_refund(uuid,boolean,text)'::regprocedure))>0,'refund requester cannot approve their own request');
SELECT ok(position('refund_evidence_reference_required' in pg_get_functiondef('public.record_fee_refund(uuid,text)'::regprocedure))>0,'manual refund processing requires evidence reference');
SELECT ok(position('installment_amounts_must_equal_invoice_total' in pg_get_functiondef('public.create_fee_invoice_installments(uuid,jsonb)'::regprocedure))>0,'installment schedule must equal invoice total');
SELECT ok((SELECT qual NOT LIKE '%actor_can_access_student%' FROM pg_policies WHERE schemaname='public' AND tablename='fee_refund_requests' AND policyname='fee_refunds_scoped_read'),'refund evidence and internal decision data are finance-only');


SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='app_private.actor_is_super_admin()'::regprocedure),'platform super-admin helper uses security definer');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='institutions' AND policyname='institutions_read_platform_or_member' AND qual LIKE '%actor_is_super_admin%'),'institution directory read is platform scoped');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='branches' AND policyname='branches_read_platform_or_scoped' AND qual LIKE '%actor_is_super_admin%'),'branch directory read is platform scoped');
SELECT ok(has_function_privilege('authenticated','public.provision_institution_with_admin(text,text,text,text,text,text)','EXECUTE'),'authenticated can invoke guarded institution provisioning RPC');
SELECT ok(has_function_privilege('authenticated','public.create_institution_branch(uuid,text,text,text)','EXECUTE'),'authenticated can invoke guarded branch creation RPC');
SELECT ok(has_function_privilege('authenticated','public.set_institution_status(uuid,text,text)','EXECUTE'),'authenticated can invoke guarded institution lifecycle RPC');
SELECT ok(has_function_privilege('authenticated','public.set_branch_status(uuid,text,text)','EXECUTE'),'authenticated can invoke guarded branch lifecycle RPC');
SELECT ok(NOT has_function_privilege('anon','public.provision_institution_with_admin(text,text,text,text,text,text)','EXECUTE'),'anonymous cannot provision institutions');
SELECT ok(NOT has_function_privilege('anon','public.create_institution_branch(uuid,text,text,text)','EXECUTE'),'anonymous cannot create branches');
SELECT ok(NOT has_function_privilege('anon','public.set_institution_status(uuid,text,text)','EXECUTE'),'anonymous cannot change institution lifecycle');
SELECT ok(NOT has_function_privilege('anon','public.set_branch_status(uuid,text,text)','EXECUTE'),'anonymous cannot change branch lifecycle');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.provision_institution_with_admin(text,text,text,text,text,text)'::regprocedure),'institution provisioning RPC uses security definer');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.create_institution_branch(uuid,text,text,text)'::regprocedure),'branch creation RPC uses security definer');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.set_institution_status(uuid,text,text)'::regprocedure),'institution lifecycle RPC uses security definer');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.set_branch_status(uuid,text,text)'::regprocedure),'branch lifecycle RPC uses security definer');
SELECT ok(NOT has_table_privilege('authenticated','public.institutions','INSERT'),'institutions cannot be inserted directly');
SELECT ok(NOT has_table_privilege('authenticated','public.institutions','UPDATE'),'institution lifecycle cannot be updated directly');
SELECT ok(NOT has_table_privilege('authenticated','public.institutions','DELETE'),'institutions cannot be deleted directly');
SELECT ok(NOT has_table_privilege('authenticated','public.branches','INSERT'),'branches cannot be inserted directly');
SELECT ok(NOT has_table_privilege('authenticated','public.branches','UPDATE'),'branch lifecycle cannot be updated directly');
SELECT ok(NOT has_table_privilege('authenticated','public.branches','DELETE'),'branches cannot be deleted directly');
SELECT ok(position('initial_admin_assignment_requires_verified_onboarding' in pg_get_functiondef('public.provision_institution_with_admin(text,text,text,text,text,text)'::regprocedure))>0,'inline administrator assignment requires verified onboarding');
SELECT ok(position('adminAssignmentRequired' in pg_get_functiondef('public.provision_institution_with_admin(text,text,text,text,text,text)'::regprocedure))>0,'provisioning response exposes separate administrator onboarding requirement');
SELECT ok(position('closed_institution_is_terminal' in pg_get_functiondef('public.set_institution_status(uuid,text,text)'::regprocedure))>0,'closed institutions cannot be reactivated');
SELECT ok(position('closed_branch_is_terminal' in pg_get_functiondef('public.set_branch_status(uuid,text,text)'::regprocedure))>0,'closed branches cannot be reactivated');
SELECT ok(position('platform_super_admin_required' in pg_get_functiondef('public.provision_institution_with_admin(text,text,text,text,text,text)'::regprocedure))>0,'institution provisioning requires platform super-admin');
SELECT ok(position('institution_not_active' in pg_get_functiondef('public.create_institution_branch(uuid,text,text,text)'::regprocedure))>0,'branches cannot be created under a suspended institution');
SELECT ok(position('platform_super_admin_required' in pg_get_functiondef('public.set_branch_status(uuid,text,text)'::regprocedure))>0,'branch lifecycle changes require platform super-admin');
SELECT ok(position('i.status=''active''' in pg_get_functiondef('app_private.actor_has_role(uuid,uuid,public.app_role[])'::regprocedure))>0,'tenant role helper denies suspended institutions');
SELECT ok(position('b.status=''active''' in pg_get_functiondef('app_private.actor_has_role(uuid,uuid,public.app_role[])'::regprocedure))>0,'tenant role helper denies suspended branches');
SELECT ok(position('b.status=''active''' in pg_get_functiondef('public.get_current_access_context()'::regprocedure))>0,'access context lists only active branches');
SELECT ok(position('i.status=''active''' in pg_get_functiondef('public.get_current_access_context()'::regprocedure))>0,'access context omits suspended institutions');


SELECT ok(NOT has_table_privilege('authenticated','public.fee_receipts','UPDATE'),'manual receipts are append-only for authenticated clients');
SELECT ok(NOT has_table_privilege('authenticated','public.fee_receipts','DELETE'),'manual receipts cannot be deleted by authenticated clients');
SELECT ok(NOT has_table_privilege('authenticated','public.fee_receipts','TRUNCATE'),'manual receipts cannot be truncated by authenticated clients');
SELECT ok(pg_get_functiondef('public.record_fee_refund(uuid,text)'::regprocedure) LIKE '%FROM public.fee_invoices%FOR UPDATE%',
  'manual refund processing serializes against concurrent refund reservations');

SELECT ok(position('overdue' in pg_get_functiondef('app_private.guard_fee_receipt_insert()'::regprocedure))>0,'overdue invoices remain eligible for manual receipt reconciliation');

SELECT * FROM finish();
ROLLBACK;
