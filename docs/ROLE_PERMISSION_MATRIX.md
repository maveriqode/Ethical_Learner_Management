# Role and permission matrix

**Status:** The full matrix is the approved Phase 1A capability design, not blanket grants. A limited Phase 1B subset is enforced in the local migration; see the implementation boundary addendum at the end. Every permission remains constrained by institution/branch scope, record relationship, workflow state, and data classification. No role grants itself. The authoritative role source is protected database assignments, never raw_user_meta_data.

## Scope model

| Scope | Meaning |
| --- | --- |
| Platform | Cross-institution access; reserved for a minimal number of super_admin users and audited break-glass tasks. |
| Institution | Rows with the matching institution_id; branch-wide only where the capability explicitly allows it. |
| Branch | Rows matching both assigned institution_id and branch_id. |
| Assigned batch | Branch scope plus an active mentor_assignments row for the batch; learners only through active/current enrollments in it. |
| Self | The authenticated user’s linked profile, student profile, own enrollment and permitted academic/finance/certificate records. Never peers. |

admin is not a global super-admin. Branch limitation can narrow an administrator’s access; it cannot widen the underlying institution. admissions and finance may have institution or branch assignments, explicitly stored and approved. mentor must have batch assignment and does not gain broad branch access to all learner data. A student’s institution membership alone gives no access to other learners. Read access does not imply export, mutation, approval, or download authority.

## Capability matrix

Legend: **Own** = self-only; **Assigned** = assigned batch or explicit scope; **Scoped** = assigned institution/branch; **Approve** = only the approval step assigned to the actor and never their own request; **—** = no capability. super_admin actions are break-glass and logged. Tables/files retain finer row and field scopes.

| Domain / operation | super_admin | admin | admissions | finance | mentor | student |
| --- | --- | --- | --- | --- | --- | --- |
| Institution / branch directory | Scoped read, break-glass write | Scoped manage | Scoped read | Scoped read | Assigned branch read | Own institution/branch labels only |
| User profile | Support read, audited | Scoped staff/user management | Applicant contact fields only | Payer identity only as required | Assigned learner display fields only | Own |
| Staff and memberships | Scoped manage; role change only via approval | Scoped manage; cannot grant super_admin | — | — | Own minimal staff profile | — |
| Role assignments | Emergency read; no self-grant | Request/approve eligible non-super_admin changes with separation of duties | — | — | — | Own assignment summary only |
| Prospects / CRM | Scoped break-glass | Scoped read/manage | Scoped read/manage | — | — | — |
| Applications | Scoped break-glass | Scoped read; approve by assigned step | Scoped intake/review; decision by assigned step | — | — | Own application and status |
| Courses / batches | Scoped manage | Scoped manage | Scoped read | Scoped read for invoicing | Assigned batch read | Enrolled batches only |
| Student profiles / enrollment | Scoped break-glass | Scoped manage | Scoped create/link and approved enrollment | Billing identity only | Assigned students, minimum needed | Own |
| Mentor assignments | Scoped audit/manage | Scoped manage | — | — | Own assignment list | Limited mentor identity for enrolled batch |
| Attendance | Scoped break-glass | Scoped manage/read | — | — | Assigned batch mark/read | Own records; correction requests only |
| Assignments / assessments | Scoped break-glass | Scoped manage/read | — | — | Assigned batches create/manage/grade | Enrolled batches read/submit/view own results |
| Fees / invoices | Scoped break-glass, logged | Scoped oversight | — | Scoped manage/issue | — | Own invoice summary/download own invoice |
| Payment transactions | Scoped break-glass, logged | Scoped oversight | — | Scoped reconcile/read | — | Own status/receipt only; never provider secrets |
| Refunds | Scoped read; approval only if independent | Scoped review/approve by threshold and not requester | — | Scoped request/reconcile; approval only if independent | — | Own request/status |
| Live classes | Scoped break-glass | Scoped manage | — | — | Assigned batch host | Join own enrolled class |
| Certificates | Scoped break-glass; issuance requires workflow | Scoped eligibility/approval by workflow | — | — | Confirm academic eligibility; cannot self-issue | Own certificate and public verification |
| Notifications / messages | Limited operational support | Scoped manage | Scoped applicant communication | Scoped billing communication | Assigned learners | Own/participating threads |
| Reports / exports | Break-glass, logged, minimized | Scoped aggregates; export approval where required | Admissions aggregates | Finance aggregates | Assigned-batch aggregates | Own progress only |
| Audit logs | Restricted audited reader | Scoped read only | — | Finance audit subset if assigned | — | — |
| Storage files | Same scope as parent; break-glass logged | Same scope as parent | Application file scope | Finance file scope | Assigned-batch submissions only | Own files and permitted shared course material |

## Student onboarding implementation note

Student role invitations are branch-only and created by an institution administrator. The invitee must accept through the identity-verified invitation flow. An approved admission application can then be converted by authorized admissions/admin staff into a linked student profile and batch enrollment. A staff-managed guardian relationship and purpose-specific consent register is now implemented through audited, role-checked RPCs. It requires evidence references and preserves withdrawals, but does not establish legal compliance, create guardian accounts, grant guardian access, or replace legal review and child privacy policy.

## Workflow and separation-of-duties rules

- **Admissions:** intake staff can create/update draft applications. A reviewer with assigned scope decides. The applicant cannot approve. Conversion to a student profile and enrollment is a trusted transaction; preserve the application record and link it.
- **Refunds:** finance may prepare a refund request and reconcile provider status, but must not approve their own request. An independent eligible admin/finance approver follows configured amount thresholds. Provider execution is idempotent and server-side. A refund request is not itself proof that funds were returned.
- **Certificates:** eligibility is checked against completed enrollment and approved results. A designated reviewer approves; trusted issuance assigns an immutable serial and verification value. The requester cannot approve their own issuance. Revocation is a distinct audited operation.
- **Role changes:** request records proposed role and scope. The target user cannot approve. An independent eligible administrator may approve ordinary scoped roles; super_admin grant/revocation requires two independent existing super-admin approvers; neither may be the requester or target. Final assignment write is a trusted operation. Prevent requester=approver and self-grant in database constraints/transaction logic.
- **Sensitive administrative access:** use time-bounded, explicit break-glass reason, notify an independent reviewer, and write before/after or access audit with sensitive values redacted.

Workflow details and state transitions are proposed in [ENTITY_RELATIONSHIP_DESIGN.md](ENTITY_RELATIONSHIP_DESIGN.md).

## RLS implementation requirements

1. Use auth.uid() as the caller identity; never accept user id/role as authority from request payload.
2. Resolve a live, active, unexpired role_assignments record and institution/branch membership. Never trust raw_user_meta_data. Any custom claims, if used later, must be written only by a controlled Auth hook and be treated as a cache, not a replacement for revocation-safe scope checks.
3. Enforce tenant equality in both RLS predicates and composite foreign keys. Test foreign-key substitution across tenants and branches.
4. For mentors, require an active mentor assignment for the exact batch and active enrollment connecting the learner to it.
5. For students, follow explicit foreign-key chains to the student profile owned by auth.uid(); do not expose peer rows via batch membership.
6. Exclude finance columns/tables from admissions and mentor paths. Prefer separate views/tables where column-level exposure differs; RLS filters rows, not columns.
7. Expose no unauthenticated access to student records, finance data, internal audit logs, or private storage. Public certificate verification is a separate rate-limited endpoint returning only minimum verification fields.
8. Make approval writes and role assignment writes unavailable directly to browser roles. Check approver scope, workflow state, separation of duties, and idempotency in the trusted transaction.
9. Add both positive and negative tests for every policy: cross-institution, cross-branch, unassigned mentor, another student's row, expired/revoked role, missing auth, attempted self-role escalation, and finance access by non-finance roles.
10. RLS does not neutralize privileged database owners, service role, or a SECURITY DEFINER routine. Keep those credentials/owners server-only, minimize function grants, and audit their use.

## Role provisioning

New accounts begin with no application role and no tenant access. Invitations link to an existing staff/student record only through a trusted workflow. A platform operator bootstraps the first super_admin outside the browser with documented dual control. Reassignment, suspension, termination, and institution changes revoke prior active assignments in the same transaction and create audit events. Do not auto-assign privileges based on email address, sign-up metadata, client-supplied institution, or profile text.

## Open decisions

Before turning this matrix into policies, approve the super-admin break-glass model; institution versus branch scope for admin/admissions/finance; who may approve each workflow and thresholds; support access expectations; role expiry and emergency revocation; and which fields each role may see. See [THREAT_MODEL.md](THREAT_MODEL.md) and [DATA_CLASSIFICATION.md](DATA_CLASSIFICATION.md).


## Phase 1A.1 additions: submissions and guardians

| Domain / operation | super_admin | admin | admissions | finance | mentor | student |
| --- | --- | --- | --- | --- | --- | --- |
| Assignment submissions and attempts | Break-glass only | Scoped oversight | — | — | Assigned batch read/grade/feedback | Own attempts, files, requests and published reviews only |
| Deadline/resubmission requests | Break-glass audit | Scoped exception review | — | — | Assigned batch decide within policy | Request own only |
| Academic appeal | Break-glass audit | Independent scoped reviewer | — | — | Assigned reviewer only when not original grader | Appeal own published result; read own outcome |
| Guardian relationship/consent | Audited support only | Scoped verify/manage | Admissions verify at intake if assigned | — | No guardian contact/consent by default | No current guardian delegation or guardian account access; learner data remains self-only |
| Guardian delegated view | No blanket access | Review/revoke within scope | Application-only when assigned | Invoice scope only if explicitly granted | Not implemented; no guardian access is currently granted | Student's own access remains intact |
| Identity/accommodation data | Break-glass audited | Minimum designated admin | Intake verification only | — | Only individually granted need-to-know access | Own permitted records |
| GST/tax configuration | Audited support | Scoped manage after approval | — | Scoped configure/reconcile | — | Own issued invoice tax summary only |
| Payment gateway configuration | — | Scoped request/approve | — | Scoped request/reconcile | — | — |

A guardian is **not** a seventh application role. A guardian profile/relationship alone grants no access. A current, verified relationship and an explicit, purpose/category-limited, expiring access grant are both required; adult learners require their own authorization unless counsel establishes another lawful basis. The role name set remains exactly the six roles in the baseline.

Students may read their own submission attempts and uploaded files and only published grade reviews. They cannot change server-received timestamps, late flags, attempt numbers, deadline snapshots, score, grader, review publication, workflow state, or another learner's row. Mentors require both the live mentor role/scope and the exact active batch assignment for every operation. No direct browser write to grades, appeals decisions, exception decisions, or assignment policy.

India defaults: INR/paise, UTC storage with Asia/Kolkata default and branch override, E.164 phone numbers with +91 as initial UI default, and payments disabled until an Indian gateway is configured server-side. GST and DPDP treatment are institution-/purpose-specific; see the decision register and classification document.
# Phase 1B implemented boundary

The local migration implements read-only RLS for tenant foundation tables and no authenticated table DML. Writes go through authenticated RPCs with caller-JWT checks. `admin` can request staff invitations and role/membership changes only in assigned institution/branch scope. A distinct in-scope admin decides a role-change request; requester and target are ineligible. Invitations create admissions, finance, mentor or student assignments after matched-email acceptance; student invitations are branch-only and used in the approved-admission conversion workflow. Existing confirmed Auth accounts can accept only after signing in as the exact confirmed invitation email; `accept_invitation_by_identity` uses the server's Auth subject/email and persisted requested role. No client can choose a role or target Auth user id. No RPC can grant `super_admin`; a student role is assigned only through a branch-scoped, identity-verified student invitation. `finance` has no learner/academic profile access in this slice. A mentor's access is only active assigned batches plus learners with active enrollment in those batches. A student identity is limited to own explicitly linked rows and active institution membership; student onboarding is supported through branch-scoped invitation acceptance and audited approved-application conversion.

The implementation does not provide guardian accounts, guardian delegated-view grants, file access or break-glass access. Institution/branch provisioning, refund approval, document access and external identity-proof verification remain separately gated; a role label alone never grants broader tenant access.

The local access-management interface shows invitation, membership, approval and audit data through JWT-authenticated Edge requests; PostgreSQL RLS limits visible rows. It offers invitation/revocation and scoped access-change workflows; the database remains authoritative for branch scope, role constraints, self/target separation and approval rights. Provider-dependent invitation delivery, hosted Auth settings, high-risk MFA/step-up, and domain modules are not production enabled. When an existing account is invited, the interface states that no invitation email was sent and requires out-of-band notice until a reviewed delivery provider is configured.


## Phase 1Q guardian consent register implementation boundary

The feature branch adds branch-scoped guardian relationship records and purpose-specific consent records for education updates, attendance, assessment results, child safety and billing. Admin/admissions staff create relationship records; a different authorized staff member must verify them with a reference to approved external evidence. Staff record the notice version/method/basis and may withdraw consent or revoke a relationship; expiry and revocation transitions are audited. Direct browser INSERT/UPDATE/DELETE is revoked; all changes use scoped security-definer RPCs and redacted audit events. No identity-document images or document contents are stored in this register. It does not create a guardian login, portal, data-sharing grant or notification entitlement. Age/lawful-guardian basis, notice text, verification process, retention and legal effect require institutional policy and counsel review before real learner data is collected.
