# Entity relationship and table catalog

**Status:** Proposed logical schema only. No SQL, tables, or RLS policies have been created. Types below are PostgreSQL-style proposals.

## Conventions

- Proposed application tables are in public and require RLS before Data API grants. Auth and Storage internal tables are managed by Supabase and are not altered.
- UUID PKs use gen_random_uuid(); time values use UTC timestamptz. Mutable rows use created_at and updated_at. Immutable event/ledger rows use an event timestamp and no client update/delete path.
- Every tenant row has institution_id. Branch-bound rows also have branch_id. Use composite unique keys and composite foreign keys so references cannot cross institutions or branches. Where a branch may be null, the data model must explicitly permit institution-wide scope.
- Currency values use bigint integer minor units plus ISO 4217 code, never floating point. JSONB is for bounded validated configuration, not PII or authorization state.
- Each table section lists every proposed column and its purpose, primary/foreign keys, indexes, and relationships. Add FK indexes even when not repeated as named indexes below. Unique and PK constraints supply their own indexes.

## Institution, identity, and authorization

### institutions — tenant root
**Columns:** id uuid PK — institution id; name text NN — display name; legal_name text — legal entity name if required; slug text NN — stable URL-safe key; status institution_status NN — lifecycle state; country_code char(2) — jurisdiction; currency_code char(3) NN — default billing currency; timezone text NN — IANA time zone; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** none. **Indexes/constraints:** UQ(slug), IX(status). **Relationships:** one institution has many branches, memberships, courses, profiles, and operational records.

### branches — institution location or operating unit
**Columns:** id uuid PK — branch id; institution_id uuid NN — tenant; name text NN — branch name; code text NN — tenant-unique code; timezone text — IANA override; address jsonb — minimized C2 address; status branch_status NN — lifecycle; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** institution_id -> institutions.id. **Indexes/constraints:** UQ(institution_id,code); UQ(id,institution_id) for composite references; IX(institution_id,status). **Relationships:** institution 1:N branches; branch-bound rows reference both branch and institution.

### user_profiles — minimal app identity profile
**Columns:** user_id uuid PK — Auth identity; display_name text NN — app display name; preferred_name text — optional display preference; phone text — optional C2 contact; locale text NN — UI locale; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** user_id -> auth.users.id. **Indexes/constraints:** no public email directory; phone index only after an approved lookup use case. **Relationships:** one Auth user may have many tenant memberships, one staff/student profile per tenant, roles, and messages. No password/token fields; account deletion through supported Auth lifecycle.

### institution_memberships — tenant affiliation
**Columns:** id uuid PK — membership id; institution_id uuid NN — tenant; user_id uuid NN — Auth user; status membership_status NN — invited/active/suspended/ended; starts_at timestamptz NN — start; ends_at timestamptz — end/revocation; invited_by uuid — trusted inviter; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** institution_id -> institutions.id; user_id and invited_by -> auth.users.id. **Indexes/constraints:** UQ(id,institution_id,user_id); UQ(institution_id,user_id); reactivate this durable row instead of duplicating membership; status changes are preserved in audit_events; IX(user_id,status); IX(institution_id,status). **Relationships:** affiliation parent for institution-scoped role grants and branch membership.

### branch_memberships — explicit branch affiliation
**Columns:** id uuid PK — membership id; institution_id uuid NN — tenant; branch_id uuid NN — branch; user_id uuid NN — Auth user; status membership_status NN — state; starts_at/ends_at timestamptz — effective interval; created_by uuid — trusted actor; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** (branch_id,institution_id) -> branches(id,institution_id); (institution_id,user_id) -> institution_memberships(institution_id,user_id); created_by -> auth.users.id. **Indexes/constraints:** UQ(branch_id,user_id); reactivate this durable row instead of duplicating membership; status changes are preserved in audit_events; IX(user_id,branch_id,status); IX(institution_id,branch_id,status). **Relationships:** narrows a tenant membership to branch; ending it removes branch scope.

### role_assignments — authoritative server-managed roles
**Columns:** id uuid PK — grant id; institution_id uuid nullable — tenant, null only for platform super_admin; branch_id uuid nullable — optional narrower scope; user_id uuid NN — grantee; role app_role NN — one of six roles; status assignment_status NN — pending/active/revoked/expired; granted_by uuid NN — trusted actor; starts_at timestamptz NN — start; expires_at/revoked_at timestamptz — end/revocation; created_at timestamptz NN — immutable grant creation.
**FKs:** user_id/granted_by -> auth.users.id; scoped institution/user -> institution_memberships; (branch_id,institution_id) -> branches. **Indexes/constraints:** CHECK super_admin has null tenant/branch, others require tenant, mentor requires branch; CHECK status/time consistency; partial UQ(user_id,role,institution_id,branch_id) for active grants; IX(user_id,status,expires_at); IX(institution_id,branch_id,role,status). **Relationships:** user may hold multiple scoped roles. No browser insert/update/delete; never sourced from raw_user_meta_data.

### staff_profiles — employment data, separate from authorization
**Columns:** id uuid PK — staff record; institution_id uuid NN — tenant; branch_id uuid nullable — home branch; user_id uuid NN — linked Auth user; employee_number text NN — tenant identifier; job_title text — work title; employment_status text NN — active/leave/ended; starts_on/ends_on date — engagement interval; manager_user_id uuid nullable — manager; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** branch/institution -> branches; institution/user -> institution_memberships; manager_user_id -> auth.users.id. **Indexes/constraints:** UQ(institution_id,employee_number); UQ(institution_id,user_id); IX(institution_id,branch_id,employment_status). **Relationships:** one profile per tenant user; role assignments remain separate.

### student_profiles — learner identity
**Columns:** id uuid PK — learner id; institution_id uuid NN — tenant; branch_id uuid nullable — home branch; user_id uuid nullable — linked Auth user; student_number text NN — tenant identifier; legal_name text NN — official name; preferred_name text nullable — display name; date_of_birth date nullable — C3, omit unless needed; guardian_name/contact text nullable — C3/minors only if approved; status student_status NN — applicant/active/paused/completed/withdrawn; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** branch/institution -> branches; institution/user -> institution_memberships when linked. **Indexes/constraints:** UQ(institution_id,student_number); partial UQ(institution_id,user_id) when linked; UQ(id,institution_id); IX(institution_id,branch_id,status); partial IX(user_id). **Relationships:** admissions converts/links in a trusted transaction; at most one learner profile per user per institution.

## Admissions

### prospects — CRM contact
**Columns:** id uuid PK — prospect id; institution_id uuid NN — tenant; branch_id uuid nullable — target branch; full_name text NN — contact name; email/phone text nullable — protected contact; source text — validated referral/source; consent_status text NN — contact consent; assigned_to uuid nullable — admissions owner; status prospect_status NN — CRM state; retention_until date nullable — review/purge date; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** branch/institution -> branches; institution/assigned_to -> institution_memberships. **Indexes/constraints:** IX(institution_id,branch_id,status,created_at DESC); partial IX(institution_id,email) and phone only if needed; IX(assigned_to,status). **Relationships:** prospect 1:N applications; conversion preserves history.

### admission_applications — applicant submission
**Columns:** id uuid PK — application; institution_id/branch_id uuid — tenant/requested branch; prospect_id uuid nullable — CRM origin; applicant_user_id uuid nullable — portal identity; application_number text NN — tenant serial; desired_course_id uuid NN — requested course; applicant_name text NN — submission snapshot; contact_email/contact_phone text — C2; submitted_at timestamptz nullable — submit time; status application_status NN — draft/submitted/in_review/accepted/rejected/withdrawn; workflow_id uuid nullable — review workflow; converted_student_id uuid nullable — created learner; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** (branch_id,institution_id) -> branches; (institution_id,prospect_id) -> prospects; (institution_id,desired_course_id) -> courses; (institution_id,converted_student_id) -> student_profiles; applicant_user_id -> auth.users.id; workflow_id -> approval_workflows. **Indexes/constraints:** UQ(institution_id,application_number); partial UQ(workflow_id); IX(institution_id,branch_id,status,submitted_at DESC); IX(applicant_user_id,status). **Relationships:** application has events/files/one workflow; accepted application converts transactionally.

### admission_events — immutable state history
**Columns:** id uuid PK — event; institution_id/branch_id uuid — scope; application_id uuid NN — application; actor_user_id uuid nullable — user/system actor; event_type text NN — transition/action; from_status/to_status text nullable — prior/new state; note_code text nullable — controlled reason, no sensitive free text; occurred_at timestamptz NN — event time.
**FKs:** composite application/institution/branch; actor -> auth.users.id. **Indexes/constraints:** IX(application_id,occurred_at); IX(institution_id,occurred_at DESC). **Relationships:** application 1:N events; insert-only.

## Academic delivery

### courses — tenant course catalog
**Columns:** id uuid PK — course; institution_id uuid NN — tenant; code/title text NN — catalog identifiers; description text nullable — approved copy; duration_minutes integer nullable — duration; status course_status NN — draft/active/retired; created_by uuid nullable — creator; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** institution_id -> institutions.id; created_by -> auth.users.id. **Indexes/constraints:** UQ(institution_id,code); UQ(id,institution_id); IX(institution_id,status,title). **Relationships:** course 1:N batches and requested course applications.

### batches — scheduled course run
**Columns:** id uuid PK — batch; institution_id/branch_id uuid NN — scope; course_id uuid NN — course; code/name text NN — branch code/display label; starts_at/ends_at timestamptz nullable — schedule; capacity integer nullable — seat limit; status batch_status NN — planned/open/active/completed/cancelled; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** (branch_id,institution_id) -> branches; (course_id,institution_id) -> courses. **Indexes/constraints:** UQ(institution_id,branch_id,code); UQ(id,institution_id,branch_id); IX(institution_id,branch_id,status,starts_at). **Relationships:** batch 1:N enrollments, mentor assignments, attendance sessions, assignments, assessments, and live classes.

### enrollments — learner participation/attempt
**Columns:** id uuid PK — enrollment; institution_id/branch_id uuid NN — scope; batch_id/student_profile_id uuid NN — batch and learner; attempt_number smallint NN — re-enrollment count; status enrollment_status NN — pending/active/completed/withdrawn; enrolled_at timestamptz NN — start; completed_at timestamptz nullable — completion; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** (batch_id,institution_id,branch_id) -> batches; (student_profile_id,institution_id) -> student_profiles. **Indexes/constraints:** UQ(batch_id,student_profile_id,attempt_number); UQ(id,institution_id,branch_id); IX(student_profile_id,status); IX(batch_id,status); IX(institution_id,branch_id,status). **Relationships:** student joins a batch; enrollment is referenced by results, invoices, and certificate eligibility.

### mentor_assignments — time-bound mentor authorization
**Columns:** id uuid PK — assignment; institution_id/branch_id/batch_id uuid NN — assigned batch scope; mentor_user_id uuid NN — mentor; assigned_by uuid NN — trusted actor; starts_at timestamptz NN and ends_at nullable — effective interval; status assignment_status NN — active/revoked/ended; created_at timestamptz NN — history.
**FKs:** (batch_id,institution_id,branch_id) -> batches; (institution_id,mentor_user_id) -> institution_memberships; assigned_by -> auth.users.id. **Indexes/constraints:** partial UQ(batch_id,mentor_user_id) while active; UQ(id,institution_id,branch_id,batch_id); IX(mentor_user_id,status,starts_at,ends_at); IX(batch_id,status). **Relationships:** mentor can serve multiple batches; this row plus active enrollment scopes learner access.

### attendance_sessions — attendance occasion
**Columns:** id uuid PK — session; institution_id/branch_id/batch_id uuid NN — batch scope; starts_at/ends_at timestamptz NN — interval; status session_status NN — scheduled/held/cancelled; created_by uuid NN — staff actor; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** (batch_id,institution_id,branch_id) -> batches; created_by -> auth.users.id. **Indexes/constraints:** UQ(id,institution_id,branch_id,batch_id); IX(batch_id,starts_at DESC); IX(institution_id,branch_id,starts_at). **Relationships:** session 1:N attendance records.

### attendance_records — learner mark
**Columns:** id uuid PK — mark; institution_id/branch_id uuid NN — scope; session_id/student_profile_id/enrollment_id uuid NN — session, learner, same-batch enrollment; attendance_status text NN — present/late/absent/excused; marked_by uuid NN — authorized marker; marked_at timestamptz NN — mark time; correction_reason text nullable — audited correction reason; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** composite FKs require session, enrollment, and learner to share tenant/branch/batch. **Indexes/constraints:** UQ(session_id,student_profile_id); IX(student_profile_id,marked_at DESC); IX(session_id,attendance_status). **Relationships:** one record per learner/session; learner reads own row.

### assignments — batch work item
**Columns:** id uuid PK — assignment; institution_id/branch_id/batch_id uuid NN — batch scope; title text NN — title; instructions text nullable — content; due_at timestamptz nullable — deadline; max_points numeric(8,2) nullable — score ceiling; created_by uuid NN — author; status content_status NN — draft/published/closed; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** (batch_id,institution_id,branch_id) -> batches; created_by -> auth.users.id. **Indexes/constraints:** UQ(id,institution_id,branch_id,batch_id); CHECK(max_points >= 0); IX(batch_id,status,due_at). **Relationships:** batch 1:N assignments; file_records can attach submissions. Add a dedicated assignment_submissions table before supporting multiple attempts, text answers, and grading state.

### assessments — graded batch event
**Columns:** id uuid PK — assessment; institution_id/branch_id/batch_id uuid NN — scope; title text NN — title; assessment_type text NN — approved kind; opens_at/closes_at timestamptz nullable — availability; max_score numeric(8,2) NN — ceiling; status content_status NN — draft/published/closed; created_by uuid NN — author; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** (batch_id,institution_id,branch_id) -> batches; created_by -> auth.users.id. **Indexes/constraints:** UQ(id,institution_id,branch_id,batch_id); CHECK(max_score >= 0); IX(batch_id,status,opens_at). **Relationships:** assessment 1:N results for enrollments in same batch.

### assessment_results — restricted learner score
**Columns:** id uuid PK — result; institution_id/branch_id uuid NN — scope; assessment_id/enrollment_id uuid NN — assessed learner; score numeric(8,2) nullable — earned points; feedback text nullable — private feedback; graded_by uuid NN — authorized grader; graded_at timestamptz NN — grade time; published_at timestamptz nullable — learner visibility time; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** assessment and enrollment composite FKs require same tenant/branch/batch; grader -> auth.users.id. **Indexes/constraints:** UQ(assessment_id,enrollment_id); IX(enrollment_id,graded_at DESC); IX(assessment_id,published_at). **Relationships:** belongs to one assessment/enrollment; learner sees own published result.

### live_classes — schedule/provider reference only
**Columns:** id uuid PK — class event; institution_id/branch_id/batch_id uuid NN — scope; title text NN — display; provider text NN — approved provider; provider_meeting_ref text nullable — non-secret external reference; starts_at/ends_at timestamptz NN — schedule; status live_class_status NN — scheduled/started/ended/cancelled; created_by uuid NN — scheduler; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** (batch_id,institution_id,branch_id) -> batches; created_by -> auth.users.id. **Indexes/constraints:** partial UQ(provider,provider_meeting_ref); IX(batch_id,starts_at); IX(institution_id,branch_id,status,starts_at). **Relationships:** belongs to batch; trusted server generates short-lived join credentials only after role/enrollment check. Never persist reusable meeting passwords.

## Finance

### fee_plans — optional pricing template
**Columns:** id uuid PK — plan; institution_id uuid NN — tenant; branch_id uuid nullable — branch limit; code/name text NN — plan key/label; currency_code char(3) NN — currency; total_minor bigint NN — amount; status fee_plan_status NN — draft/active/retired; created_by uuid NN — finance/admin actor; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** (branch_id,institution_id) -> branches; created_by -> auth.users.id. **Indexes/constraints:** UQ(institution_id,branch_id,code); UQ(id,institution_id); CHECK(total_minor >= 0); IX(institution_id,status). **Relationships:** invoices snapshot price; later plan changes do not rewrite issued bills.

### invoices — issued billing document
**Columns:** id uuid PK — invoice; institution_id/branch_id uuid NN — scope; enrollment_id uuid NN — billed enrollment; fee_plan_id uuid nullable — source plan; invoice_number text NN — tenant serial; currency_code char(3) NN — snapshot currency; subtotal_minor/tax_minor/total_minor bigint NN — snapshots; status invoice_status NN — draft/issued/part-paid/paid/void/overdue; issued_at/due_at timestamptz nullable — billing dates; created_by uuid NN — issuer; created_at/updated_at timestamptz NN — lifecycle (issued totals immutable).
**FKs:** (enrollment_id,institution_id,branch_id) -> enrollments; (fee_plan_id,institution_id) -> fee_plans; created_by -> auth.users.id. **Indexes/constraints:** UQ(institution_id,invoice_number); UQ(id,institution_id,branch_id); non-negative/check total; IX(institution_id,branch_id,status,due_at); IX(enrollment_id,issued_at DESC). **Relationships:** invoice 1:N lines/payment events; corrections use void/credit workflow.

### invoice_lines — immutable invoice item snapshot
**Columns:** id uuid PK — line; institution_id/branch_id uuid NN — scope; invoice_id uuid NN — parent; description text NN — item; quantity numeric(8,2) NN — units; unit_amount_minor/line_total_minor bigint NN — amounts; created_at timestamptz NN — creation.
**FKs:** (invoice_id,institution_id,branch_id) -> invoices. **Indexes/constraints:** CHECK(quantity > 0 and amounts >= 0); IX(invoice_id). **Relationships:** invoice 1:N lines.

### payment_transactions — provider/reconciliation events
**Columns:** id uuid PK — event; institution_id/branch_id uuid NN — scope; invoice_id uuid NN — invoice; provider text NN — processor; provider_event_id text nullable — idempotency key; provider_payment_ref text nullable — non-secret reference; amount_minor bigint NN — attempted/received amount; currency_code char(3) NN — currency; status payment_status NN — pending/succeeded/failed/reversed; occurred_at timestamptz NN — provider event time; recorded_by uuid nullable — user/system actor; created_at timestamptz NN — ledger time.
**FKs:** (invoice_id,institution_id,branch_id) -> invoices; recorded_by -> auth.users.id where user actor. **Indexes/constraints:** UQ(provider,provider_event_id) and provider/payment ref where non-null and provider guarantees uniqueness; CHECK(amount_minor >= 0); IX(invoice_id,occurred_at DESC); IX(institution_id,branch_id,status,occurred_at DESC). **Relationships:** invoice 1:N payment events; no card/bank credentials.

### refund_requests — controlled partial refund
**Columns:** id uuid PK — request; institution_id/branch_id uuid NN — scope; payment_transaction_id uuid NN — source payment; amount_minor bigint NN — amount; currency_code char(3) NN — snapshot; reason_code text NN — controlled reason; requester_user_id uuid NN — finance requester; workflow_id uuid NN — approval workflow; status refund_status NN — requested/approved/rejected/processing/refunded/failed; provider_refund_ref text nullable — non-secret reference; executed_at timestamptz nullable — confirmed completion; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** (payment_transaction_id,institution_id,branch_id) -> payment_transactions; requester -> auth.users.id; workflow_id -> approval_workflows. **Indexes/constraints:** UQ(workflow_id); CHECK(amount_minor > 0); IX(payment_transaction_id,status); IX(institution_id,branch_id,status,created_at DESC). **Relationships:** one payment has many partial refunds; enforce aggregate approved/executed sum <= net successful payment in a locked trusted transaction.

## Workflows, role changes, certificates

### approval_workflows — one typed approval instance
**Columns:** id uuid PK — workflow; institution_id uuid nullable — scope; branch_id uuid nullable — narrower scope; workflow_type text NN — admission/refund/certificate/role_change; status workflow_status NN — pending/approved/rejected/cancelled; requested_by uuid NN — requester; submitted_at timestamptz NN — start; completed_at timestamptz nullable — terminal time; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** tenant/branch -> institutions/branches; requester -> auth.users.id. **Indexes/constraints:** CHECK supported type/scope; UQ(id,institution_id,branch_id) for child references; IX(institution_id,branch_id,status,submitted_at); IX(requested_by,status). **Relationships:** one workflow has ordered steps and exactly one typed child reference from an application, refund, certificate, or role-change request; child uses unique workflow_id. Create both atomically.

### approval_steps — ordered independent decisions
**Columns:** id uuid PK — step; institution_id/branch_id uuid nullable — scope; workflow_id uuid NN — parent; step_number smallint NN — order; approver_user_id uuid NN — reviewer; decision step_decision NN — pending/approved/rejected/skipped; decision_reason_code text nullable — controlled reason; decided_at timestamptz nullable — decision time; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** (workflow_id,institution_id,branch_id) -> approval_workflows; approver -> auth.users.id. **Indexes/constraints:** UQ(workflow_id,step_number); IX(approver_user_id,decision); IX(institution_id,branch_id,workflow_id). **Relationships:** workflow 1:N steps; only the assigned currently authorized approver acts; requester cannot approve.

### role_change_requests — proposed grant/change/revoke
**Columns:** id uuid PK — request; target_user_id uuid NN — affected identity; proposed_role app_role NN — requested role; institution_id/branch_id uuid nullable — proposed scope; operation text NN — grant/change/revoke; reason text NN — justification; workflow_id uuid NN — dual-control workflow; status workflow_status NN — state; applied_assignment_id uuid nullable — resulting grant; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** target -> auth.users.id; scope -> branches/institutions; workflow_id -> approval_workflows; applied_assignment_id -> role_assignments. **Indexes/constraints:** UQ(workflow_id); CHECK role/scope compatibility; IX(target_user_id,status); IX(institution_id,branch_id,status). **Relationships:** request 1:1 workflow; approval transaction writes role_assignment; target/requester cannot approve; super_admin requires independent super_admin approval.

### certificate_templates — versioned credential template
**Columns:** id uuid PK — template; institution_id uuid NN — tenant; code text NN — stable key; version integer NN — immutable version; title text NN — credential name; template_spec jsonb NN — validated non-secret layout; status template_status NN — draft/active/retired; created_by uuid NN — editor; created_at timestamptz NN — version time.
**FKs:** institution_id -> institutions.id; created_by -> auth.users.id. **Indexes/constraints:** UQ(institution_id,code,version); UQ(id,institution_id); IX(institution_id,status,code). **Relationships:** certificate request pins one exact version.

### certificate_requests — eligibility and issue approval
**Columns:** id uuid PK — request; institution_id/branch_id uuid NN — learner scope; enrollment_id uuid NN — completed enrollment; template_id uuid NN — chosen version; requested_by uuid NN — requestor; workflow_id uuid NN — independent approval; status certificate_request_status NN — pending/approved/rejected/issued/cancelled; reason_code text nullable — issue/reissue reason; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** (enrollment_id,institution_id,branch_id) -> enrollments; (template_id,institution_id) -> certificate_templates; requester -> auth.users.id; workflow_id -> approval_workflows. **Indexes/constraints:** UQ(workflow_id); UQ(id,institution_id,branch_id); IX(enrollment_id,status); IX(institution_id,branch_id,status,created_at). **Relationships:** approved request may issue one certificate after eligibility check.

### certificates — immutable credential, separately revocable
**Columns:** id uuid PK — certificate; institution_id/branch_id uuid NN — scope; certificate_request_id uuid NN — approved request; student_profile_id/enrollment_id uuid NN — recipient/eligibility source; serial_number text NN — non-reused tenant serial; verification_hash bytea NN — hash of random secret; issued_at timestamptz NN — issue time; revoked_at timestamptz nullable — revocation; revoke_reason_code text nullable — controlled reason; file_record_id uuid nullable — private PDF; created_at timestamptz NN — issuance time.
**FKs:** request, learner, enrollment must match tenant/branch; file_record_id -> file_records. **Indexes/constraints:** UQ(institution_id,serial_number); UQ(verification_hash); UQ(certificate_request_id); IX(student_profile_id,issued_at DESC); IX(institution_id,revoked_at). **Relationships:** one certificate per approved request; public verification endpoint is rate-limited and returns minimum C0 data only.

## Communication and operations

### notifications — one in-app item for one recipient
**Columns:** id uuid PK — notification; institution_id/branch_id uuid nullable — scope; recipient_user_id uuid NN — recipient; category text NN — allowlisted kind; title text NN/body text nullable — minimal content; related_type text nullable/related_id uuid nullable — UI link only, never authorization authority; read_at timestamptz nullable — read time; created_at timestamptz NN — delivery time.
**FKs:** (recipient_user_id,institution_id) -> institution_memberships when tenant-scoped; branch -> branches. **Indexes/constraints:** IX(recipient_user_id,read_at,created_at DESC); IX(institution_id,branch_id,created_at DESC). **Relationships:** user reads own items; provider delivery state can be separate if required.

### communication_threads — scoped conversation
**Columns:** id uuid PK — thread; institution_id/branch_id uuid nullable — scope; subject text nullable — minimal subject; created_by uuid NN — creator; status thread_status NN — open/closed/archived; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** scope -> institutions/branches; creator -> auth.users.id. **Indexes/constraints:** UQ(id,institution_id,branch_id); IX(institution_id,branch_id,status,updated_at DESC). **Relationships:** thread has many participants and messages; tenant membership alone does not grant visibility.

### communication_participants — thread ACL
**Columns:** thread_id uuid NN — conversation; institution_id/branch_id uuid nullable — scope; user_id uuid NN — participant; participant_role text NN — student/staff/applicant/system; joined_at timestamptz NN/left_at timestamptz nullable — participation interval.
**PK/FKs:** PK(thread_id,user_id); (thread_id,institution_id,branch_id) -> communication_threads; (user_id,institution_id) -> institution_memberships. **Indexes:** IX(user_id,left_at); IX(institution_id,branch_id,thread_id). **Relationships:** thread M:N users; only active participants can read/send.

### communication_messages — append-only message
**Columns:** id uuid PK — message; institution_id/branch_id uuid nullable — scope; thread_id uuid NN — parent; sender_user_id uuid NN — sender; body text NN — C2/C3; sent_at timestamptz NN — send time; redacted_at timestamptz nullable — moderation/retention marker.
**FKs:** (thread_id,institution_id,branch_id) -> communication_threads; (thread_id,sender_user_id) -> communication_participants; sender -> auth.users.id. **Indexes:** IX(thread_id,sent_at); IX(sender_user_id,sent_at DESC). **Relationships:** only active participants can read/send; edits use audited redaction.

### report_exports — approved export job
**Columns:** id uuid PK — job; institution_id/branch_id uuid nullable — export scope; requested_by uuid NN — requester; report_key text NN — allowlisted definition; parameters jsonb NN — validated filters, no PII; purpose text NN — reason; status export_status NN — pending/approved/running/ready/failed/expired; approval_workflow_id uuid nullable — threshold approval; file_record_id uuid nullable — output file; row_count bigint nullable — monitoring count; expires_at timestamptz nullable — artifact expiry; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** requester -> auth.users.id; workflow -> approval_workflows; file -> file_records; scope -> branches/institutions. **Indexes:** IX(institution_id,branch_id,status,created_at DESC); IX(requested_by,status). **Relationships:** aggregate views should be security-invoker; row-level exports need separate purpose/approval and scoped generation.

### file_records — metadata bridge to private Storage
**Columns:** id uuid PK — metadata id; institution_id/branch_id uuid nullable — tenant scope; bucket_name text NN — allowlisted private bucket; object_key text NN — opaque UUID path; uploaded_by uuid NN — uploader; owner_user_id uuid nullable — self-access user; student_profile_id/application_id/enrollment_id/invoice_id/assignment_id/certificate_id uuid nullable — authorized parent links; classification text NN — C1/C2/C3; mime_type text NN — validated type; byte_size bigint NN — validated size; scan_status text NN — pending/clean/rejected; retention_until date nullable — purge review; legal_hold boolean NN — hold marker; created_at/updated_at timestamptz NN — lifecycle.
**FKs:** uploader/owner -> auth.users.id; each selected parent has tenant-aware FK; bucket/key validated by trusted lifecycle against storage.objects. **Indexes/constraints:** UQ(bucket_name,object_key); CHECK exactly one parent or approved owner-only use; CHECK byte_size > 0 and classification allowlist; IX(institution_id,branch_id,classification); IX(owner_user_id); partial IX(retention_until) when not held. **Relationships:** one authorized parent per file; Storage RLS must match metadata and parent authorization, not just path prefix.

### audit_events — append-only sensitive/admin history
**Columns:** id uuid PK — event; institution_id/branch_id uuid nullable — scope; actor_user_id uuid nullable — user/system actor; action text NN — controlled action; resource_type text NN/resource_id uuid nullable — target reference, no cascade; request_id uuid nullable — correlation/idempotency trace; outcome text NN — success/failure/denied; change_summary jsonb nullable — bounded redacted delta; occurred_at timestamptz NN — server time; retention_until date NN — schedule.
**FKs:** branch/institution -> branches when scoped; actor -> auth.users.id with explicit deletion behavior. **Indexes/constraints:** CHECK summary size/allowed fields; IX(institution_id,branch_id,occurred_at DESC); IX(actor_user_id,occurred_at DESC); IX(resource_type,resource_id,occurred_at DESC); monthly partition only after volume proves need. **Relationships:** no client update/delete; records survive target deletion; reads, purge and export are themselves audited.

## Relationship map

Institution 1:N branches, memberships, courses and tenant records. Auth user 1:N memberships, role grants, staff/student profiles and messages. Course 1:N batches; batch 1:N enrollments, mentor assignments, attendance sessions, assignments, assessments and live classes. Student 1:N enrollments; session 1:N attendance records; assessment 1:N results. Enrollment 1:N results/invoices and is certificate eligibility source. Invoice 1:N lines/payment events; payment 1:N partial refunds. Admission, refund, certificate and role-change subjects each have exactly one typed approval workflow; workflow 1:N ordered steps. Thread M:N users through participants and 1:N messages. File has one authorized parent. Export may produce one protected file. Audit references targets without cascading deletes.

## Gaps and decisions before migrations

- Add assignment_submissions before implementing text, multiple attempts, grading state, or appeals; file_records alone only attaches uploaded objects.
- Decide identity deduplication, guardian/consent representation and age ranges; branch transfers; course/batch time conventions; attendance corrections; grading, appeals and score visibility; currency/tax/discount/refund and invoice numbering; certificate reissue and public fields; communication retention; data jurisdictions.
- Decide whether student profile is institution-bound or branch-bound; if learners can move, model home branch separately from dated enrollment branch and audit transfers.
- This is a logical catalog, not executable SQL. Future migrations must be reviewed against the live Supabase catalog, including the supplied RLS auto-enable trigger.
