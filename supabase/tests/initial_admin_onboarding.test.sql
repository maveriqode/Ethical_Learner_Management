BEGIN;
SELECT plan(9);

INSERT INTO auth.users (id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
 ('a2000000-0000-4000-8000-000000000001','authenticated','authenticated','platform-admin-test@example.test','',now(),'{}','{}',now(),now()),
 ('a2000000-0000-4000-8000-000000000002','authenticated','authenticated','first-admin-test@example.test','',NULL,'{}','{}',now(),now());

INSERT INTO public.institutions(id,slug,display_name,status)
VALUES('a2000000-0000-4000-8000-000000000010','first-admin-tenant','First Admin Tenant','active');
INSERT INTO public.role_assignments(user_id,role,scope_type,status,starts_at)
VALUES('a2000000-0000-4000-8000-000000000001','super_admin','platform','active',statement_timestamp());

SELECT set_config('request.jwt.claims','{"sub":"a2000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $q$SELECT public.request_initial_admin_invitation('a2000000-0000-4000-8000-000000000021','a2000000-0000-4000-8000-000000000010','platform-admin-test@example.test')$q$,
  '42501','platform_super_admin_cannot_be_initial_tenant_admin',
  'platform Super Admin cannot invite itself as the tenant administrator'
);
SELECT set_config('test.initial_admin_invitation_id',
  public.request_initial_admin_invitation(
    'a2000000-0000-4000-8000-000000000020',
    'a2000000-0000-4000-8000-000000000010',
    'first-admin-test@example.test'
  )::text,true);
SELECT ok(length(current_setting('test.initial_admin_invitation_id'))>0,
  'platform Super Admin can request the first Institution Admin invitation');

SELECT is(
  public.record_initial_admin_invitation_delivery(
    current_setting('test.initial_admin_invitation_id')::uuid,
    'a2000000-0000-4000-8000-000000000002',
    NULL
  ),
  'sent',
  'verified invitation delivery creates a pending admin membership'
);
RESET ROLE;

SELECT is((SELECT status FROM public.invitations WHERE id=current_setting('test.initial_admin_invitation_id')::uuid),
  'sent','initial admin invitation is recorded as sent');
SELECT is((SELECT status FROM public.institution_memberships WHERE user_id='a2000000-0000-4000-8000-000000000002'),
  'invited','membership remains pending until the recipient accepts');
SELECT is((SELECT count(*)::integer FROM public.role_assignments WHERE user_id='a2000000-0000-4000-8000-000000000002' AND role='admin'),
  0,'no administrator role is granted before identity verification');

UPDATE auth.users SET email_confirmed_at=statement_timestamp()
WHERE id='a2000000-0000-4000-8000-000000000002';
SELECT set_config('request.jwt.claims','{"sub":"a2000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.accept_invitation(current_setting('test.initial_admin_invitation_id')::uuid)->>'status',
  'accepted','recipient can accept after verifying the invited identity');
SELECT is((SELECT count(*)::integer FROM public.role_assignments WHERE user_id='a2000000-0000-4000-8000-000000000002' AND role='admin' AND status='active'),
  1,'Institution Admin role activates only after acceptance');
SELECT ok(public.get_my_login_id() ~ '^EL-[A-F0-9]{12}$',
  'newly activated Institution Admin receives a unique Admin ID');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
