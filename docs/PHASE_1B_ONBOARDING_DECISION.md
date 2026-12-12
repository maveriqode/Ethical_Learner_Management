# Phase 1B decision: invitation-only account onboarding

**Decision:** New application access is invitation-only. Creating/authenticating a Supabase Auth account does not create an institution membership or grant an application role. A trusted administrator initiates a scoped staff invitation. The intended recipient must authenticate with the matching confirmed email and accept the unexpired, unused invitation. All checks and membership/role writes run through trusted server code and transactional database RPCs. Client metadata is not an authority source.

## Approved scope

- Direct public signup is disabled in the local project configuration. This is not yet a hosted configuration change.
- The first foundation slice invites only `admissions`, `finance`, and `mentor`; an in-scope active institution admin initiates the invitation. Mentor invitations require branch scope. Admin role grants use a separate requester/approver flow.
- A role is activated only after invite acceptance. Invitation IDs are identifiers, not bearer secrets; the Auth-generated email link remains the one-time credential.
- Recipient identity is checked against the confirmed Auth email. Expired, revoked, reused, wrong-identity, and delivery-failed invitations cannot grant access.
- An authorized scoped admin can revoke an unused invitation; the revocation transaction deactivates its pending membership and records both provisioning and audit events. Acceptance and revocation serialize on the invitation row lock.
- `student` invitations are rejected. The current repository does not yet implement admissions approval and application-to-student conversion; student provisioning must be integrated with that approved admission workflow before students are enabled.
- Initial super-admin provisioning and recovery remain out-of-band, dual-controlled operations. No browser RPC can grant `super_admin`.

## Operational constraints and failure handling

The Auth invitation email is an external side effect and cannot share the database transaction. The server first persists an idempotent pending request, calls the Supabase Auth Admin API from the trusted Edge Function, then records delivery. Delivery failure is recorded and audited; an operator must use a reviewed retry/cancel procedure before retry behavior is implemented. Do not email raw passwords or place privileged keys in a client. A successful Auth API response records only that the provider accepted the send request; it is not proof that the recipient received or opened the email.

### Existing confirmed Auth accounts

Implemented locally in migration `20261213120000_existing_account_invitation_acceptance.sql`: Supabase Auth's `inviteUserByEmail` reports an existing-email error for an already confirmed account. The Edge Function recognizes the machine-readable duplicate-email error, leaves the invitation in `delivery_pending`, and reports `emailSent: false`; it does not enumerate users, send an unsolicited password-reset link, or trust an Auth id supplied by the browser. The invited person independently signs in to the existing account. The database context RPC reveals minimal institution/role/scope/status information only when the caller's confirmed Auth email matches the invitation. The identity-acceptance RPC derives `auth.uid()`, rechecks the confirmed email against the stored target, locks the invitation, enforces expiry/revocation/use and membership uniqueness, and creates/activates the persisted requested role transactionally. An email mismatch cannot claim the invitation; successful and known-identity rejection events are audited. Acceptance/revocation concurrency is covered by local pgTAP and the two-connection test.

No notification is sent for this existing-account case. Until a provider-backed notification path is configured and end-to-end tested, the administrator must notify the recipient out of band. This is implemented locally and tested at the SQL/RPC level, but not end-to-end tested against hosted Supabase Auth or email delivery. Do not use client metadata, direct membership writes, email-only claims, or admin-supplied Auth identifiers to bridge this gap.

The initial invitation expiry is one hour as a configurable conservative default, aligned with the Auth email-link expiry configuration. Confirm actual Auth provider/link settings, redirect allowlists, email delivery, rate limits, abuse controls, and expiry before hosted use. Email confirmation alone is not identity proof for high-risk roles; institutions must choose stronger checks where their risk assessment requires them.

## Reversal and alternatives

Alternatives considered: public signup with later role assignment; administrator-created credentials; student self-registration pending admission. Public signup adds account-abuse and orphan-account risk, while administrator-created passwords are unsafe. Student self-registration may be added later, but only as a no-access pending application/account state with approved admissions conversion. Reversal requires a new threat-model review, documented anti-abuse controls, and tested no-membership behavior.

## Readiness

This decision authorizes local foundation implementation only. It does not approve a hosted Auth setting change, migration, production onboarding, or institutional identity policy. The local SQL/RPC/Edge and React authentication/access-management surfaces are under `supabase/` and `src/`. Production use remains gated by the hosted catalog/Auth review, callback/redirect and password/session configuration, provider email testing and rate limits, institution policy, legal review, backup/restore evidence and a separate migration/deployment approval.
