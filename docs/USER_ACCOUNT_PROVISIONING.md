# Direct User Account Provisioning (Staging)

## Purpose

Institution administrators create user accounts directly and hand over a generated Login ID and temporary password. No invitation, OTP, email confirmation step, or manual Supabase Auth operation is part of this staging workflow. The migration also revokes outstanding staff invitations so previously sent links cannot be used to bypass direct credentials. It is pinned to Supabase project `nqautevgnztparltgcup` and is not a production onboarding method.

## Roles and scope

- Super Admin can create Admissions, Finance, Teacher/Mentor, and Student accounts across active institutions. Institution Admin accounts remain on the platform-controlled onboarding path.
- Institution Admin can create Admissions, Finance, Teacher/Mentor, and Student accounts only inside institutions where they hold an active admin role.
- Institution Admin cannot create another Institution Admin.
- Mentor and Student assignments require an active branch. Admissions and Finance may be institution-wide or branch-scoped.
- Super Admin is never provisioned through this workflow.

## Direct credential workflow

1. Open **User management** from the Super Admin dashboard, or from **Access management → Manage users** as an Institution Admin.
2. Select the institution, enter the user's name and account email, choose Admissions, Finance, Teacher/Mentor or Student, and select a branch where required. Institution Admin accounts are not created through this direct workflow.
3. The server creates a confirmed Auth identity with a cryptographically random temporary password and a trusted `app_metadata.must_change_password` flag. No email is sent.
4. The server stores a private pending provisioning record. The generated Login ID and temporary password are shown once to the administrator. The pending user has no active institution membership, branch membership, or role yet.
5. The administrator shares both credentials privately. The user signs in with the Login ID and temporary password.
6. Before any workspace access, the user must set and confirm a new password. A server-only completion function then activates the pending membership and role transactionally and clears the trusted first-login flag.
7. The user signs in again with the new password and receives the assigned workspace access.
8. Admin-initiated password resets generate a new temporary password and set the same mandatory password-change flag. No password is stored in the application database or emailed.

## Security controls

- The provisioning Edge Function checks the exact staging Supabase project host and requires an authenticated user JWT.
- A caller-context database preflight authorizes the institution, role, branch and target email before the privileged Auth Admin API creates an identity.
- New users have no tenant role or membership until the authenticated first-login password-change handler completes.
- Pending provisioning data and its activation functions are private to the database schema and executable only by the service role used inside trusted Edge Functions.
- The first-login handler verifies the authenticated user's trusted app metadata, updates the password server-side, activates only that user's pending record, and then clears the metadata flag.
- Existing Auth identities are never overwritten by the create flow. Duplicate email returns a conflict. Existing-account attachment remains a separate Super Admin-only action.
- Role and membership writes are server-side and audited; browser input cannot grant a role directly.
- Login ID aliases and pending provisioning records remain private from browser clients.
- Temporary passwords are random, returned only in no-store responses, displayed once, and not persisted in application tables.
- Tenant RLS remains the authorization boundary for the rest of the application.

## Production boundary

Do not deploy the staging-only `staging-user-provision` or `complete-first-login` functions or the staging migration to production. Production Institution Admin onboarding remains activation-code + verified email OTP. Any production direct-credential onboarding must be separately designed, security-reviewed, and explicitly approved.
