BEGIN;
SELECT plan(18);

SELECT is((SELECT count(*)::integer FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='audit_events' AND cmd IN ('SELECT','ALL') AND roles @> ARRAY['authenticated']::name[]),1,'Audit events have one authenticated read policy');
SELECT ok((SELECT qual ILIKE '%actor_is_super_admin%' AND qual ILIKE '%actor_has_role%' FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='audit_events' AND policyname='audit_events_read_platform_or_tenant'),'Audit read combines Super Admin and tenant admin scope');

SELECT is((SELECT count(*)::integer FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='branches' AND cmd IN ('SELECT','ALL') AND roles @> ARRAY['authenticated']::name[]),1,'Branches have one authenticated read policy');
SELECT ok((SELECT qual ILIKE '%actor_is_super_admin%' AND qual ILIKE '%actor_can_access_batch%' FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='branches' AND policyname='branches_read_platform_or_scoped'),'Branch read retains platform, staff, and enrolled-student access');

SELECT is((SELECT count(*)::integer FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='institutions' AND cmd IN ('SELECT','ALL') AND roles @> ARRAY['authenticated']::name[]),1,'Institutions have one authenticated read policy');
SELECT ok((SELECT qual ILIKE '%actor_is_super_admin%' AND qual ILIKE '%actor_has_active_membership%' FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='institutions' AND policyname='institutions_read_platform_or_member'),'Institution read retains Super Admin and member access');

SELECT is((SELECT count(*)::integer FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='courses' AND cmd IN ('SELECT','ALL') AND roles @> ARRAY['authenticated']::name[]),1,'Courses have one authenticated read policy');
SELECT ok(EXISTS(SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='courses' AND policyname='courses_admin_insert' AND cmd='INSERT'),'Course creation remains admin-only');

SELECT is((SELECT count(*)::integer FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='learner_contacts' AND cmd IN ('SELECT','ALL') AND roles @> ARRAY['authenticated']::name[]),1,'Learner contacts have one authenticated read policy');
SELECT ok(EXISTS(SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='learner_contacts' AND policyname='learner_contacts_staff_insert' AND cmd='INSERT'),'Learner contact insert remains scoped');
SELECT ok(EXISTS(SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='learner_contacts' AND policyname='learner_contacts_staff_update' AND cmd='UPDATE'),'Learner contact update remains scoped');
SELECT ok(EXISTS(SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='learner_contacts' AND policyname='learner_contacts_staff_delete' AND cmd='DELETE'),'Learner contact delete remains scoped');

SELECT is((SELECT count(*)::integer FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='mentor_profiles' AND cmd IN ('SELECT','ALL') AND roles @> ARRAY['authenticated']::name[]),1,'Mentor profiles have one authenticated read policy');
SELECT ok(EXISTS(SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='mentor_profiles' AND policyname='mentor_profiles_admin_insert' AND cmd='INSERT'),'Mentor profile insert remains admin-only');
SELECT ok(EXISTS(SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='mentor_profiles' AND policyname='mentor_profiles_admin_update' AND cmd='UPDATE'),'Mentor profile update remains admin-only');
SELECT ok(EXISTS(SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='mentor_profiles' AND policyname='mentor_profiles_admin_delete' AND cmd='DELETE'),'Mentor profile delete remains admin-only');

SELECT ok((SELECT qual ILIKE '%SELECT auth.uid%' FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='branches' AND policyname='branches_read_platform_or_scoped'),'Branch policy caches auth.uid() per statement');
SELECT ok((SELECT with_check ILIKE '%SELECT auth.uid%' FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='courses' AND policyname='courses_admin_insert'),'Course insert policy caches auth.uid() per statement');

SELECT * FROM finish();
ROLLBACK;
