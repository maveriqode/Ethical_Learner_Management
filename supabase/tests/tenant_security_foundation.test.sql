begin;
select plan(132);

-- Synthetic identities only. These fixtures live in the disposable local DB and roll back.
insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
 ('10000000-0000-4000-8000-000000000001','authenticated','authenticated','admin-a@example.test','',now(),'{}','{}',now(),now()),
 ('10000000-0000-4000-8000-000000000002','authenticated','authenticated','mentor-a@example.test','',now(),'{}','{}',now(),now()),
 ('10000000-0000-4000-8000-000000000003','authenticated','authenticated','student-a@example.test','',now(),'{}','{}',now(),now()),
 ('10000000-0000-4000-8000-000000000004','authenticated','authenticated','student-b@example.test','',now(),'{}','{}',now(),now()),
 ('10000000-0000-4000-8000-000000000005','authenticated','authenticated','branch-admin-a@example.test','',now(),'{}','{}',now(),now()),
 ('20000000-0000-4000-8000-000000000001','authenticated','authenticated','admin-b@example.test','',now(),'{}','{}',now(),now()),
 ('30000000-0000-4000-8000-000000000001','authenticated','authenticated','finance-a@example.test','',now(),'{}','{}',now(),now()),
 ('40000000-0000-4000-8000-000000000001','authenticated','authenticated','outsider@example.test','',now(),'{"role":"super_admin"}','{"app_role":"super_admin"}',now(),now()),
 ('60000000-0000-4000-8000-000000000001','authenticated','authenticated','invitee@example.test','',null,'{}','{}',now(),now()),
 ('70000000-0000-4000-8000-000000000001','authenticated','authenticated','revokee@example.test','',null,'{}','{}',now(),now()),
 ('80000000-0000-4000-8000-000000000001','authenticated','authenticated','expired@example.test','',now(),'{}','{}',now(),now()),
 ('10000000-0000-4000-8000-000000000008','authenticated','authenticated','unassigned-mentor@example.test','',now(),'{}','{}',now(),now()),
 ('10000000-0000-4000-8000-000000000009','authenticated','authenticated','admin-a2@example.test','',now(),'{}','{}',now(),now()),
 ('10000000-0000-4000-8000-000000000010','authenticated','authenticated','existing-account@example.test','',now(),'{}','{}',now(),now()),
 ('50000000-0000-4000-8000-000000000001','authenticated','authenticated','platform-admin@example.test','',now(),'{}','{}',now(),now());

insert into public.institutions (id,slug,display_name) values
 ('aaaaaaaa-0000-4000-8000-000000000001','tenant-a','Tenant A'),
 ('bbbbbbbb-0000-4000-8000-000000000001','tenant-b','Tenant B');
insert into public.branches (id,institution_id,slug,display_name) values
 ('aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-0000-4000-8000-000000000001','a-branch','A Branch'),
 ('aaaaaaaa-0000-4000-8000-000000000012','aaaaaaaa-0000-4000-8000-000000000001','a-branch-2','A Branch 2'),
 ('bbbbbbbb-0000-4000-8000-000000000011','bbbbbbbb-0000-4000-8000-000000000001','b-branch','B Branch');
insert into public.institution_memberships (id,institution_id,user_id,status,invited_at,activated_at) values
 ('aaaaaaaa-1000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','active',NULL,now()),
 ('aaaaaaaa-1000-4000-8000-000000000002','aaaaaaaa-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002','active',NULL,now()),
 ('aaaaaaaa-1000-4000-8000-000000000003','aaaaaaaa-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000003','active',NULL,now()),
 ('aaaaaaaa-1000-4000-8000-000000000004','aaaaaaaa-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000004','active',NULL,now()),
 ('aaaaaaaa-1000-4000-8000-000000000005','aaaaaaaa-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000005','active',NULL,now()),
 ('bbbbbbbb-1000-4000-8000-000000000001','bbbbbbbb-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','active',NULL,now()),
 ('aaaaaaaa-1000-4000-8000-000000000006','aaaaaaaa-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000001','active',NULL,now()),
 ('aaaaaaaa-1000-4000-8000-000000000007','aaaaaaaa-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000008','active',NULL,now()),
 ('aaaaaaaa-1000-4000-8000-000000000008','aaaaaaaa-0000-4000-8000-000000000001','80000000-0000-4000-8000-000000000001','invited',now(),NULL),
 ('aaaaaaaa-1000-4000-8000-000000000009','aaaaaaaa-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000009','active',NULL,now());
insert into public.branch_memberships (institution_id,branch_id,institution_membership_id,user_id,status,activated_at) values
 ('aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-1000-4000-8000-000000000002','10000000-0000-4000-8000-000000000002','active',now());
insert into public.branch_memberships (institution_id,branch_id,institution_membership_id,user_id,status,activated_at) values
 ('aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-1000-4000-8000-000000000005','10000000-0000-4000-8000-000000000005','active',now());
insert into public.branch_memberships (institution_id,branch_id,institution_membership_id,user_id,status,activated_at) values
 ('aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-1000-4000-8000-000000000007','10000000-0000-4000-8000-000000000008','active',now());
insert into public.role_assignments (user_id,role,scope_type,institution_id,institution_membership_id) values
 ('10000000-0000-4000-8000-000000000001','admin','institution','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-1000-4000-8000-000000000001'),
 ('10000000-0000-4000-8000-000000000009','admin','institution','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-1000-4000-8000-000000000009'),
 ('20000000-0000-4000-8000-000000000001','admin','institution','bbbbbbbb-0000-4000-8000-000000000001','bbbbbbbb-1000-4000-8000-000000000001'),
 ('30000000-0000-4000-8000-000000000001','finance','institution','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-1000-4000-8000-000000000006');
insert into public.role_assignments (user_id,role,scope_type,institution_id,branch_id,institution_membership_id) values
 ('10000000-0000-4000-8000-000000000005','admin','branch','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-1000-4000-8000-000000000005'),
 ('10000000-0000-4000-8000-000000000008','mentor','branch','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-1000-4000-8000-000000000007');
insert into public.role_assignments (user_id,role,scope_type,institution_id,branch_id,institution_membership_id) values
 ('10000000-0000-4000-8000-000000000002','mentor','branch','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-1000-4000-8000-000000000002');
insert into public.role_assignments (user_id,role,scope_type) values
 ('50000000-0000-4000-8000-000000000001','super_admin','platform');
insert into public.student_profiles (id,institution_id,branch_id,user_id,display_name) values
 ('aaaaaaaa-2000-4000-8000-000000000003','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000003','Student A'),
 ('aaaaaaaa-2000-4000-8000-000000000004','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000004','Student B');
update public.student_profiles set branch_id='aaaaaaaa-0000-4000-8000-000000000012' where id='aaaaaaaa-2000-4000-8000-000000000004';
insert into public.student_profiles (id,institution_id,branch_id,display_name) values
 ('bbbbbbbb-2000-4000-8000-000000000001','bbbbbbbb-0000-4000-8000-000000000001','bbbbbbbb-0000-4000-8000-000000000011','Tenant B Student');
insert into public.batches (id,institution_id,branch_id,code,display_name) values
 ('aaaaaaaa-3000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','assigned','Assigned'),
 ('aaaaaaaa-3000-4000-8000-000000000002','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','unassigned','Unassigned');
insert into public.enrollments (institution_id,branch_id,batch_id,student_profile_id) values
 ('aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-3000-4000-8000-000000000001','aaaaaaaa-2000-4000-8000-000000000003');
select throws_ok(
  $q$insert into public.enrollments(institution_id,branch_id,batch_id,student_profile_id) values ('aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-3000-4000-8000-000000000002','aaaaaaaa-2000-4000-8000-000000000004')$q$,
  '23514','student_profile_must_belong_to_enrollment_branch','cross-branch student enrollment is rejected'
);
insert into public.mentor_assignments (institution_id,branch_id,batch_id,mentor_user_id) values
 ('aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-3000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002');
insert into public.invitations (id,request_id,institution_id,scope_type,target_email,requested_role,requested_by,target_user_id,membership_id,status,sent_at,expires_at) values
 ('88888888-0000-4000-8000-000000000001','88888888-0000-4000-8000-000000000011','aaaaaaaa-0000-4000-8000-000000000001','institution','expired@example.test','admissions','10000000-0000-4000-8000-000000000001','80000000-0000-4000-8000-000000000001','aaaaaaaa-1000-4000-8000-000000000008','sent',now(),now()-interval '1 minute');

select ok((select relrowsecurity from pg_class where oid='public.institutions'::regclass), 'tenant table has RLS');
select ok((select relrowsecurity from pg_class where oid='public.audit_events'::regclass), 'audit table has RLS');
select is((select count(*)::int from pg_class where relnamespace='public'::regnamespace and relkind in ('r','p') and relname = any(array['institutions','branches','user_profiles','institution_memberships','branch_memberships','role_assignments','student_profiles','batches','enrollments','mentor_assignments','invitations','access_change_requests','provisioning_events','audit_events']) and relrowsecurity),14,'every foundation table has RLS enabled');
select ok(not has_table_privilege('anon','public.institutions','select'), 'anon has no application table access');
select ok(not has_table_privilege('authenticated','public.institutions','insert') and not has_table_privilege('authenticated','public.institutions','update') and not has_table_privilege('authenticated','public.institutions','delete'),'authenticated clients have no direct table mutations');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in ('public','app_private') and p.prosecdef and p.proname = any(array['actor_has_active_membership','actor_has_role','actor_can_access_batch','actor_can_access_student','actor_can_access_membership','actor_can_access_invitation','actor_can_access_change_request','request_invitation','record_invitation_delivery','accept_invitation','accept_invitation_by_identity','get_invitation_context','revoke_invitation','request_access_change','decide_access_change']) and p.proconfig @> ARRAY['search_path=pg_catalog, pg_temp']),15,'every SECURITY DEFINER function has a fixed safe search_path');
select ok(not has_function_privilege('anon','public.request_invitation(uuid,uuid,uuid,text,public.app_role)'::regprocedure,'execute') and has_function_privilege('authenticated','public.request_invitation(uuid,uuid,uuid,text,public.app_role)'::regprocedure,'execute'),'RPC execution is restricted to authenticated callers');
select ok(not has_function_privilege('anon','public.get_invitation_context(uuid)'::regprocedure,'execute') and not has_function_privilege('anon','public.accept_invitation_by_identity(uuid)'::regprocedure,'execute') and has_function_privilege('authenticated','public.get_invitation_context(uuid)'::regprocedure,'execute') and has_function_privilege('authenticated','public.accept_invitation_by_identity(uuid)'::regprocedure,'execute'),'identity invitation RPC execution is authenticated-only');

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is((select count(*)::int from public.institutions),1,'institution admin sees only own tenant');
select is((select count(*)::int from public.student_profiles),2,'institution admin sees scoped learner records');
select is(jsonb_array_length(public.get_current_access_context()->'memberships'->0->'branches'),2,'institution-scoped admin receives all institution branches in access context');
select is((select count(*)::int from public.institution_memberships),9,'tenant admin cannot read another tenant memberships');

select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000005","role":"authenticated"}',true);
select is((select count(*)::int from public.branches),1,'branch administrator sees only its assigned branch');
select is((select count(*)::int from public.student_profiles),1,'branch administrator sees only assigned branch learners');
select is(jsonb_array_length(public.get_current_access_context()->'memberships'->0->'branches'),1,'branch-scoped admin receives only assigned branch in access context');

select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
select is((select count(*)::int from public.batches),1,'mentor sees assigned batch only');
select is((select count(*)::int from public.student_profiles),1,'mentor sees learners in assigned batch only');
select is((select count(*)::int from public.enrollments),1,'mentor sees assigned batch enrollments only');

select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000008","role":"authenticated"}',true);
select is((select count(*)::int from public.batches),0,'mentor without an active batch assignment sees no batches');

select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000003","role":"authenticated"}',true);
select is((select count(*)::int from public.student_profiles),1,'student sees own profile only');
select is((select count(*)::int from public.enrollments),1,'student sees own enrollment only');
select is((select count(*)::int from public.audit_events),0,'student cannot read audit log');

reset role;
update public.institution_memberships set status='suspended',suspended_at=now() where user_id='10000000-0000-4000-8000-000000000003';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000003","role":"authenticated"}',true);
select is((select count(*)::int from public.student_profiles),0,'suspended membership loses student profile access');
reset role;
update public.institution_memberships set status='active',suspended_at=NULL where user_id='10000000-0000-4000-8000-000000000003';
update public.institution_memberships set status='revoked',revoked_at=now() where user_id='10000000-0000-4000-8000-000000000004';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000004","role":"authenticated"}',true);
select is((select count(*)::int from public.student_profiles),0,'revoked membership loses student profile access');

select set_config('request.jwt.claims','{"sub":"30000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is((select count(*)::int from public.student_profiles),0,'finance role cannot read learner profiles by default');
select is((select count(*)::int from public.institutions),1,'finance actor is tenant scoped');

select set_config('request.jwt.claims','{"sub":"40000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is((select count(*)::int from public.institutions),0,'authenticated user without membership sees no tenant rows');
select is((select count(*)::int from public.role_assignments),0,'user-editable role metadata cannot grant application roles');

select set_config('request.jwt.claims','{"sub":"50000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is((select count(*)::int from public.institutions),2,'platform super administrator sees the institution directory');
select is((select count(*)::int from public.branches),3,'platform super administrator sees the branch directory');
select is(jsonb_array_length(public.get_current_access_context()->'platformRoles'),1,'access context returns platform-scoped roles');


select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select throws_ok(
  $$select public.request_access_change('90000000-0000-4000-8000-000000000003','aaaaaaaa-1000-4000-8000-000000000003','grant_role','super_admin'::public.app_role,'institution',null)$$,
  '42501','role or scope requires a separate approved workflow','institution admins cannot grant platform roles'
);
select throws_ok(
  $$select public.request_access_change('90000000-0000-4000-8000-000000000004','aaaaaaaa-1000-4000-8000-000000000001','grant_role','mentor'::public.app_role,'institution',null)$$,
  '42501','self or unknown membership changes are prohibited','users cannot change their own role or membership'
);
select throws_ok(
  $$select public.request_invitation('90000000-0000-4000-8000-000000000006','aaaaaaaa-0000-4000-8000-000000000001',null,'badmentor@example.test','mentor'::public.app_role)$$,
  '42501','mentor and student invitations require a branch scope','mentor invitations require explicit branch scope'
);
select set_config('test.change_request_id',public.request_access_change('90000000-0000-4000-8000-000000000005','aaaaaaaa-1000-4000-8000-000000000006','grant_role','admissions'::public.app_role,'institution',null)::text,true);
select ok(length(current_setting('test.change_request_id'))=36,'authorized administrator creates role-change request');
select throws_ok(
  $$select public.decide_access_change(current_setting('test.change_request_id')::uuid,true,'approved')$$,
  '42501','requester and target cannot approve','requester cannot approve their own role change'
);
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000009","role":"authenticated"}',true);
select is(public.decide_access_change(current_setting('test.change_request_id')::uuid,true,'approved'),'applied','independent in-scope admin approves role grant');
select is((select count(*)::int from public.role_assignments where user_id='30000000-0000-4000-8000-000000000001' and role='admissions' and status='active'),1,'approved role change becomes active');
select is((select count(*)::int from public.audit_events where entity_id=current_setting('test.change_request_id')::uuid and action='access_change.applied'),1,'role change approval is audited');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select set_config('test.invitation_id', public.request_invitation('90000000-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000001',null,'invitee@example.test','admissions')::text,true);
select ok(length(current_setting('test.invitation_id'))=36,'authorized admin creates an invitation');
select is(public.record_invitation_delivery(current_setting('test.invitation_id')::uuid,'60000000-0000-4000-8000-000000000001',null),'sent','delivery records unconfirmed Auth identity as pending');
reset role;
update auth.users set email='mismatch@example.test',email_confirmed_at=now() where id='60000000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select throws_ok(
  $$select public.accept_invitation(current_setting('test.invitation_id')::uuid)$$,
  '42501','authenticated identity does not match the invitation','mismatched confirmed email cannot accept invitation'
);
reset role;
update auth.users set email='invitee@example.test' where id='60000000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"60000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is(public.accept_invitation(current_setting('test.invitation_id')::uuid)->>'status','accepted','confirmed matching invitee accepts once');
select is((select count(*)::int from public.role_assignments where user_id='60000000-0000-4000-8000-000000000001' and role='admissions' and status='active'),1,'acceptance activates only the invited role');
select is(public.accept_invitation(current_setting('test.invitation_id')::uuid)->>'status','already_used','accepted invitation cannot be replayed');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is((select count(*)::int from public.audit_events where entity_id=current_setting('test.invitation_id')::uuid and action='invitation.accepted'),1,'invitation acceptance is audited');

select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select set_config('test.revoked_invitation_id',public.request_invitation('90000000-0000-4000-8000-000000000002','aaaaaaaa-0000-4000-8000-000000000001',null,'revokee@example.test','admissions')::text,true);
select is(public.record_invitation_delivery(current_setting('test.revoked_invitation_id')::uuid,'70000000-0000-4000-8000-000000000001',null),'sent','second invitation delivery is pending acceptance');
select is(public.accept_invitation(current_setting('test.revoked_invitation_id')::uuid)->>'status','rejected','unrelated authenticated user cannot accept another user invitation');
select is(public.revoke_invitation(current_setting('test.revoked_invitation_id')::uuid,'operator_cancelled'::text),'revoked','authorized admin revokes unused invitation');
select is((select status from public.invitations where id=current_setting('test.revoked_invitation_id')::uuid),'revoked','revoked invitation cannot be reused');
select is((select count(*)::int from public.audit_events where entity_id=current_setting('test.revoked_invitation_id')::uuid and action='invitation.revoked'),1,'invitation revocation is audited');
select set_config('request.jwt.claims','{"sub":"70000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is(public.accept_invitation(current_setting('test.revoked_invitation_id')::uuid)->>'status','revoked','revoked invitation acceptance is rejected');

select set_config('request.jwt.claims','{"sub":"80000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is(public.accept_invitation('88888888-0000-4000-8000-000000000001')->>'status','expired','expired invitation acceptance is rejected');
select is((select status from public.institution_memberships where id='aaaaaaaa-1000-4000-8000-000000000008'),'revoked','expired invitation revokes pending membership');

-- A pre-existing, confirmed Auth identity links only by its own confirmed email.
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
select throws_ok(
  $$select public.request_invitation('90000000-0000-4000-8000-000000000099','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','notadmin@example.test','admissions'::public.app_role)$$,
  '42501','invitation scope is not authorized','mentor cannot create an invitation'
);
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select set_config('test.existing_invitation_id',public.request_invitation('90000000-0000-4000-8000-000000000010','aaaaaaaa-0000-4000-8000-000000000001',null,'existing-account@example.test','admissions')::text,true);
select set_config('request.jwt.claims','{"sub":"80000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select ok(public.get_invitation_context(current_setting('test.existing_invitation_id')::uuid) is null,'nonmatching account cannot read invitation context');
select is(public.accept_invitation_by_identity(current_setting('test.existing_invitation_id')::uuid)->>'status','rejected','different confirmed identity cannot accept an existing-account invitation');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000010","role":"authenticated"}',true);
select is(public.get_invitation_context(current_setting('test.existing_invitation_id')::uuid)->>'role','admissions','matching confirmed identity receives only its invitation role context');
select is(public.get_invitation_context(current_setting('test.existing_invitation_id')::uuid)->>'institutionName','Tenant A','matching existing account sees its invited institution label');
select is(public.accept_invitation_by_identity(current_setting('test.existing_invitation_id')::uuid)->>'status','accepted','existing confirmed account links and accepts atomically');
select is(public.accept_invitation_by_identity(current_setting('test.existing_invitation_id')::uuid)->>'status','already_used','existing-account invitation cannot be replayed');
select is((select count(*)::int from public.role_assignments where user_id='10000000-0000-4000-8000-000000000010' and role='admissions' and status='active'),1,'existing-account acceptance grants only the requested role');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select set_config('test.guardian_relationship_id',public.create_guardian_relationship(
  'aaaaaaaa-2000-4000-8000-000000000003','parent','Guardian A','guardian-a@example.test',null,'signed_form','GUARDIAN-REF-001'
)::text,true);
select is((select verification_status from public.guardian_relationships where id=current_setting('test.guardian_relationship_id')::uuid),'pending','guardian relationship starts pending verification');
select throws_ok(
  $q$SELECT public.verify_guardian_relationship(current_setting('test.guardian_relationship_id')::uuid,NULL)$q$,
  '42501','guardian_verification_independent_reviewer_required','guardian relationship creator cannot verify their own record'
);
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000009","role":"authenticated"}',true);
select lives_ok(
  $q$SELECT public.verify_guardian_relationship(current_setting('test.guardian_relationship_id')::uuid,NULL)$q$,
  'different institution administrator can verify the guardian relationship'
);
select is((select verification_status from public.guardian_relationships where id=current_setting('test.guardian_relationship_id')::uuid),'verified','independent verification records verified state');
select set_config('test.guardian_consent_id',public.record_guardian_consent(
  current_setting('test.guardian_relationship_id')::uuid,'attendance','child','notice-2026-01','signed_form','CONSENT-REF-001',NULL
)::text,true);
select is((select status from public.guardian_consent_records where id=current_setting('test.guardian_consent_id')::uuid),'granted','verified guardian can grant purpose-specific consent');
select lives_ok(
  $q$SELECT public.withdraw_guardian_consent(current_setting('test.guardian_consent_id')::uuid)$q$,
  'authorized staff can withdraw an active consent'
);
select is((select status from public.guardian_consent_records where id=current_setting('test.guardian_consent_id')::uuid),'withdrawn','withdrawal is retained as a status transition');
select throws_ok(
  $q$SELECT public.record_guardian_consent(current_setting('test.guardian_relationship_id')::uuid,'billing','adult_with_lawful_guardian','notice-2026-01','signed_form','ADULT-CONSENT-REF',NULL)$q$,
  '42501','lawful_guardian_relationship_required','adult consent basis requires a lawful guardian relationship'
);
select set_config('test.guardian_second_consent_id',public.record_guardian_consent(
  current_setting('test.guardian_relationship_id')::uuid,'billing','child','notice-2026-01','signed_form','CONSENT-REF-002',NULL
)::text,true);
select lives_ok(
  $q$SELECT public.revoke_guardian_relationship(current_setting('test.guardian_relationship_id')::uuid)$q$,
  'authorized staff can revoke a guardian relationship and its active consents'
);
select is((select verification_status from public.guardian_relationships where id=current_setting('test.guardian_relationship_id')::uuid),'revoked','guardian relationship revocation is retained');
select is((select status from public.guardian_consent_records where id=current_setting('test.guardian_second_consent_id')::uuid),'withdrawn','relationship revocation withdraws active purpose-specific consent');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
select throws_ok(
  $q$SELECT public.create_guardian_relationship('aaaaaaaa-2000-4000-8000-000000000003','parent','Unauthorized Guardian',NULL,NULL,'signed_form','UNAUTHORIZED-REF')$q$,
  '42501','guardian_relationship_scope_denied','mentor cannot create guardian relationship records'
);
reset role;
select is((select count(*)::int from public.audit_events where entity_id=current_setting('test.existing_invitation_id')::uuid and action='invitation.acceptance_rejected' and outcome='rejected'),1,'known identity mismatch is audited once without changing the invitation');


reset role;
insert into public.fee_invoices(id,institution_id,branch_id,student_profile_id,invoice_number,currency,subtotal_minor,tax_minor,created_by)
values
 ('aaaaaaaa-4000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-2000-4000-8000-000000000003','INV-TEST-001','INR',10000,0,'30000000-0000-4000-8000-000000000001'),
 ('aaaaaaaa-4000-4000-8000-000000000002','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-2000-4000-8000-000000000003','INV-TEST-002','INR',10000,0,'30000000-0000-4000-8000-000000000001');
select set_config('request.jwt.claims','{"sub":"30000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
set local role authenticated;
select is(public.create_fee_invoice_installments(
 'aaaaaaaa-4000-4000-8000-000000000001',
 '[{"installment_no":1,"amount_minor":3000,"due_date":"2027-01-01"},{"installment_no":2,"amount_minor":3000,"due_date":"2027-02-01"},{"installment_no":3,"amount_minor":4000,"due_date":"2027-03-01"}]'::jsonb
),3,'finance can create an installment schedule whose total matches the invoice');
select is((select sum(amount_minor)::bigint from public.fee_invoice_installments where invoice_id='aaaaaaaa-4000-4000-8000-000000000001'),10000::bigint,'installment schedule equals the invoice total');
select is(public.issue_fee_invoice('aaaaaaaa-4000-4000-8000-000000000001'),true,'finance can issue an invoice with its schedule');
insert into public.fee_receipts(institution_id,branch_id,invoice_id,amount_minor,currency,method,reference_note,status,recorded_by)
values('aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-4000-4000-8000-000000000001',3500,'INR','upi_manual','TEST-RECEIPT-001','recorded','30000000-0000-4000-8000-000000000001');
select is((select paid_minor from public.fee_invoice_installments where invoice_id='aaaaaaaa-4000-4000-8000-000000000001' and installment_no=1),3000::bigint,'first receipt fully allocates installment one');
select is((select paid_minor from public.fee_invoice_installments where invoice_id='aaaaaaaa-4000-4000-8000-000000000001' and installment_no=2),500::bigint,'first receipt partially allocates installment two');
insert into public.fee_receipts(institution_id,branch_id,invoice_id,amount_minor,currency,method,reference_note,status,recorded_by)
values('aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-4000-4000-8000-000000000001',6500,'INR','bank_transfer','TEST-RECEIPT-002','recorded','30000000-0000-4000-8000-000000000001');
select is((select paid_minor from public.fee_invoice_installments where invoice_id='aaaaaaaa-4000-4000-8000-000000000001' and installment_no=2),3000::bigint,'second receipt completes installment two');
select is((select paid_minor from public.fee_invoice_installments where invoice_id='aaaaaaaa-4000-4000-8000-000000000001' and installment_no=3),4000::bigint,'second receipt completes installment three');
select is((select status from public.fee_invoices where id='aaaaaaaa-4000-4000-8000-000000000001'),'paid','receipt ledger marks invoice paid');
select set_config('test.fee_refund_id',public.request_fee_refund('aaaaaaaa-4000-4000-8000-000000000001',4000,'course_withdrawal','Synthetic refund test')::text,true);
select throws_ok(
  $q$SELECT public.decide_fee_refund(current_setting('test.fee_refund_id')::uuid,true,'approved_after_review')$q$,
  '42501','refund_requester_cannot_approve','refund requester cannot approve their own request'
);
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is(public.decide_fee_refund(current_setting('test.fee_refund_id')::uuid,true,'approved_after_review'),'approved','different administrator can approve the refund');
select set_config('request.jwt.claims','{"sub":"30000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select throws_ok(
  $q$SELECT public.record_fee_refund(current_setting('test.fee_refund_id')::uuid,'REFUND-TEST-001')$q$,
  '42501','refund_requester_cannot_process','refund requester cannot process their own refund'
);
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select lives_ok(
  $q$SELECT public.record_fee_refund(current_setting('test.fee_refund_id')::uuid,'REFUND-TEST-001')$q$,
  'independent administrator records manual refund evidence'
);
select is((select status from public.fee_refund_requests where id=current_setting('test.fee_refund_id')::uuid),'processed','manual refund evidence moves approved request to processed');
select throws_ok(
  $q$SELECT public.request_fee_refund('aaaaaaaa-4000-4000-8000-000000000001',6001,'overpayment','Over available balance')$q$,
  '23514','refund_exceeds_available_receipts','refund cannot exceed net recorded receipts'
);
select set_config('request.jwt.claims','{"sub":"30000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select throws_ok(
  $q$SELECT public.create_fee_invoice_installments('aaaaaaaa-4000-4000-8000-000000000002','[{"installment_no":1,"amount_minor":4000,"due_date":"2027-01-01"},{"installment_no":2,"amount_minor":5000,"due_date":"2027-02-01"}]'::jsonb)$q$,
  '23514','installment_amounts_must_equal_invoice_total','installment schedule cannot understate invoice total'
);
select is((select count(*)::int from public.fee_invoice_installments where invoice_id='aaaaaaaa-4000-4000-8000-000000000002'),0,'invalid installment schedule leaves no partial rows');


reset role;
insert into public.attendance_sessions(id,institution_id,branch_id,batch_id,session_date,starts_at,ends_at,created_by,status)
values
 ('aaaaaaaa-6000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-3000-4000-8000-000000000001','2026-12-13',now()+interval '1 hour',now()+interval '2 hours','10000000-0000-4000-8000-000000000001','open'),
 ('aaaaaaaa-6000-4000-8000-000000000002','aaaaaaaa-0000-4000-8000-000000000001','aaaaaaaa-0000-4000-8000-000000000011','aaaaaaaa-3000-4000-8000-000000000002','2026-12-13',now()-interval '1 hour',now()+interval '1 hour','10000000-0000-4000-8000-000000000001','open');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
set local role authenticated;
select is(public.bulk_mark_attendance('aaaaaaaa-6000-4000-8000-000000000001','[{"student_profile_id":"aaaaaaaa-2000-4000-8000-000000000003","status":"present","note":"on time"}]'::jsonb),1,'assigned mentor can bulk mark the active batch roster');
select is((select status from public.attendance_records where session_id='aaaaaaaa-6000-4000-8000-000000000001' and student_profile_id='aaaaaaaa-2000-4000-8000-000000000003'),'present','bulk marking creates the learner attendance record');
select set_config('test.attendance_record_id',(select id::text from public.attendance_records where session_id='aaaaaaaa-6000-4000-8000-000000000001' and student_profile_id='aaaaaaaa-2000-4000-8000-000000000003'),true);
select throws_ok(
  $q$SELECT public.bulk_mark_attendance('aaaaaaaa-6000-4000-8000-000000000001','[{"student_profile_id":"aaaaaaaa-2000-4000-8000-000000000003","status":"present"},{"student_profile_id":"aaaaaaaa-2000-4000-8000-000000000003","status":"late"}]'::jsonb)$q$,
  '22023','attendance_roster_duplicate_student','duplicate learners are rejected in a bulk roster'
);
select throws_ok(
  $q$SELECT public.bulk_mark_attendance('aaaaaaaa-6000-4000-8000-000000000001','[{"student_profile_id":"aaaaaaaa-2000-4000-8000-000000000004","status":"present"}]'::jsonb)$q$,
  '42501','attendance_student_must_be_active_in_batch','cross-branch/non-enrolled learner cannot be marked in this batch'
);
select throws_ok(
  $q$SELECT public.bulk_mark_attendance('aaaaaaaa-6000-4000-8000-000000000002','[{"student_profile_id":"aaaaaaaa-2000-4000-8000-000000000003","status":"present"}]'::jsonb)$q$,
  '42501','attendance_batch_scope_denied','mentor cannot mark an unassigned batch'
);
select throws_ok(
  $q$SELECT public.request_attendance_correction(current_setting('test.attendance_record_id')::uuid,'absent',NULL,'data_entry_error')$q$,
  '55000','attendance_correction_requires_locked_session','corrections cannot be requested while a session is open'
);
reset role;
update public.attendance_sessions set status='locked' where id='aaaaaaaa-6000-4000-8000-000000000001';
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
set local role authenticated;
select set_config('test.attendance_correction_id',public.request_attendance_correction(current_setting('test.attendance_record_id')::uuid,'absent','approved leave','data_entry_error')::text,true);
select ok(length(current_setting('test.attendance_correction_id'))>0,'admin can submit a correction request for a locked session');
select throws_ok(
  $q$SELECT public.review_attendance_correction(current_setting('test.attendance_correction_id')::uuid,true,'approved_after_review')$q$,
  '42501','correction_requester_cannot_review','correction requester cannot review their own request'
);
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000009","role":"authenticated"}',true);
select is(public.review_attendance_correction(current_setting('test.attendance_correction_id')::uuid,true,'approved_after_review'),'approved','independent institution administrator can approve the correction');
select is((select status from public.attendance_records where id=current_setting('test.attendance_record_id')::uuid),'absent','approved correction updates attendance status');
select is((select last_corrected_by from public.attendance_records where id=current_setting('test.attendance_record_id')::uuid),'10000000-0000-4000-8000-000000000009'::uuid,'attendance correction records the reviewer identity');
select ok((select last_corrected_at IS NOT NULL from public.attendance_records where id=current_setting('test.attendance_record_id')::uuid),'attendance correction records its timestamp');
select is((select status from public.attendance_correction_requests where id=current_setting('test.attendance_correction_id')::uuid),'approved','correction request retains its reviewed state');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
select throws_ok(
  $q$SELECT public.bulk_mark_attendance('aaaaaaaa-6000-4000-8000-000000000001','[{"student_profile_id":"aaaaaaaa-2000-4000-8000-000000000003","status":"late"}]'::jsonb)$q$,
  '55000','attendance_session_not_open','locked attendance session rejects further bulk marking'
);


reset role;
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
set local role authenticated;
select throws_ok(
  $q$SELECT public.provision_institution_with_admin('demo-school','Demo School','Asia/Kolkata','main','Main Branch','admin-a@example.test')$q$,
  '42501','platform_super_admin_required','tenant administrator cannot provision a new institution'
);
select set_config('request.jwt.claims','{"sub":"50000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select throws_ok(
  $q$SELECT public.provision_institution_with_admin('demo-self','Demo Self','Asia/Kolkata','main','Main Branch','platform-admin@example.test')$q$,
  '22023','initial_admin_assignment_requires_verified_onboarding','inline administrator assignment is deferred to verified onboarding'
);
select throws_ok(
  $q$SELECT public.provision_institution_with_admin('demo-unconfirmed','Demo Unconfirmed','Asia/Kolkata','main','Main Branch','not-registered@example.test')$q$,
  '22023','initial_admin_assignment_requires_verified_onboarding','unverified administrator assignment is deferred to verified onboarding'
);
select set_config('test.provisioned_payload',public.provision_institution_with_admin('demo-school','Demo School','Asia/Kolkata','main','Main Branch',NULL)::text,true);
select set_config('test.provisioned_institution',(current_setting('test.provisioned_payload')::jsonb->>'institutionId'),true);
select set_config('test.provisioned_branch',(current_setting('test.provisioned_payload')::jsonb->>'branchId'),true);
select ok(length(current_setting('test.provisioned_institution'))>0,'platform super-admin provisions an institution and initial branch before admin onboarding');
select is((select status from public.institutions where id=current_setting('test.provisioned_institution')::uuid),'active','provisioned institution starts active');
select is((select status from public.branches where id=current_setting('test.provisioned_branch')::uuid),'active','initial branch starts active');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is((current_setting('test.provisioned_payload')::jsonb->>'adminAssignmentRequired')::boolean,true,'provisioning explicitly requires separate administrator onboarding');
select is(current_setting('test.provisioned_payload')::jsonb->>'initialAdminUserId',NULL,'provisioning does not create or assign an administrator identity');
-- The provisioned tenant starts without an admin. Add a verified-admin fixture
-- after asserting that boundary so lifecycle tests can still exercise tenant access.
reset role;
insert into public.institution_memberships(institution_id,user_id,status,invited_at,activated_at)
values(current_setting('test.provisioned_institution')::uuid,'10000000-0000-4000-8000-000000000001','active',statement_timestamp(),statement_timestamp());
insert into public.role_assignments(user_id,role,scope_type,institution_id,institution_membership_id,status,starts_at,assigned_by)
select '10000000-0000-4000-8000-000000000001','admin','institution',
       current_setting('test.provisioned_institution')::uuid,im.id,'active',statement_timestamp(),'50000000-0000-4000-8000-000000000001'
from public.institution_memberships im
where im.institution_id=current_setting('test.provisioned_institution')::uuid
  and im.user_id='10000000-0000-4000-8000-000000000001';
select set_config('request.jwt.claims','{"sub":"50000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select set_config('test.provisioned_branch_two',public.create_institution_branch(current_setting('test.provisioned_institution')::uuid,'north-campus','North Campus',NULL)::text,true);
select is((select status from public.branches where id=current_setting('test.provisioned_branch_two')::uuid),'active','super-admin can add an active branch');
select is(public.set_branch_status(current_setting('test.provisioned_branch_two')::uuid,'suspended','platform_review'),'suspended','super-admin can suspend a branch');
select is((select status from public.branches where id=current_setting('test.provisioned_branch_two')::uuid),'suspended','branch suspension is persisted');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select ok(NOT app_private.actor_has_role(current_setting('test.provisioned_institution')::uuid,current_setting('test.provisioned_branch_two')::uuid,ARRAY['admin']::public.app_role[]),'suspended branch denies tenant admin role checks');
select ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_current_access_context()->'memberships') AS m(value) CROSS JOIN LATERAL jsonb_array_elements(m.value->'branches') AS b(value) WHERE b.value->>'branchId'=current_setting('test.provisioned_branch_two')),'suspended branch is removed from tenant access context');
select set_config('request.jwt.claims','{"sub":"50000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is(public.set_branch_status(current_setting('test.provisioned_branch_two')::uuid,'active','platform_reactivated'),'active','super-admin can reactivate a suspended branch');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select ok(app_private.actor_has_role(current_setting('test.provisioned_institution')::uuid,current_setting('test.provisioned_branch_two')::uuid,ARRAY['admin']::public.app_role[]),'reactivated branch restores tenant admin role checks');
select set_config('request.jwt.claims','{"sub":"50000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is(public.set_institution_status(current_setting('test.provisioned_institution')::uuid,'suspended','platform_review'),'suspended','super-admin can suspend an institution');
select is((select status from public.institutions where id=current_setting('test.provisioned_institution')::uuid),'suspended','institution suspension is persisted');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select ok(NOT app_private.actor_has_role(current_setting('test.provisioned_institution')::uuid,current_setting('test.provisioned_branch')::uuid,ARRAY['admin']::public.app_role[]),'suspended institution denies all tenant role checks');
select ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_current_access_context()->'memberships') AS m(value) WHERE m.value->>'institutionId'=current_setting('test.provisioned_institution')),'suspended institution is removed from tenant access context');
select set_config('request.jwt.claims','{"sub":"50000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is(public.set_institution_status(current_setting('test.provisioned_institution')::uuid,'active','platform_reactivated'),'active','super-admin can reactivate a suspended institution');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select ok(app_private.actor_has_role(current_setting('test.provisioned_institution')::uuid,current_setting('test.provisioned_branch')::uuid,ARRAY['admin']::public.app_role[]),'reactivated institution restores tenant admin role checks');
select set_config('request.jwt.claims','{"sub":"50000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
select is(public.set_branch_status(current_setting('test.provisioned_branch_two')::uuid,'closed','platform_retirement'),'closed','super-admin can permanently close a branch');
select throws_ok(
  $q$SELECT public.set_branch_status(current_setting('test.provisioned_branch_two')::uuid,'active','platform_reactivated')$q$,
  '55000','closed_branch_is_terminal','closed branch cannot be reactivated'
);
select is(public.set_institution_status(current_setting('test.provisioned_institution')::uuid,'closed','platform_retirement'),'closed','super-admin can permanently close an institution');
select throws_ok(
  $q$SELECT public.set_institution_status(current_setting('test.provisioned_institution')::uuid,'active','platform_reactivated')$q$,
  '55000','closed_institution_is_terminal','closed institution cannot be reactivated'
);
reset role;
select ok((select count(*)>=8 from public.audit_events where institution_id=current_setting('test.provisioned_institution')::uuid),'institution, branch, admin assignment and lifecycle changes are audit logged');

reset role;
select * from finish();
rollback;
