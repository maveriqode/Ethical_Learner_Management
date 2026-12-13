# Phase 1B — Live Supabase Configuration Audit

**Project:** `nqautevgnztparltgcup` (management system)  
**Environment:** Supabase project shown as PRODUCTION in Studio  
**Audit date:** 2026-12-13  
**Method:** Read-only Supabase catalog/MCP inspection and owner-provided Dashboard screenshots.  
**Change status:** No database objects, grants, policies, Auth settings, Data API settings, buckets, or migrations were changed during this audit.

This record supersedes earlier Phase 1A design-document statements that the event trigger/function and live catalog had not yet been independently inspected. It records observations only; it does not constitute production readiness approval.

## 1. Data API configuration observed

From the Data API > Settings screenshot:

| Setting | Observed value |
|---|---|
| Exposed schemas | 2 of 2 |
| Exposed tables | No tables available |
| Exposed functions | 0 of 1 exposed |
| Automatically expose new tables | OFF |
| Extra search path | `public`, `extensions` |
| Maximum rows | 1000 |

The live catalog audit independently found no application tables, views, materialized views, custom public types, public indexes, constraints, RLS policies, storage buckets, or storage policies. The only custom public routine found was `public.rls_auto_enable()`; Supabase-managed schemas and objects are outside application ownership and must be preserved.

**Decision:** Keep automatic table exposure OFF. Each future Data API table must receive an explicit, reviewed least-privilege GRANT only after RLS is enabled and policy tests are in place. GRANT and RLS are separate controls. Supabase's October 30, 2026 rollout makes explicit exposure the applicable default for this project.

The extra search path currently includes `extensions`. Review whether every future exposed routine needs this setting; schema-qualify objects in privileged routines and do not add untrusted schemas.

## 2. Authentication configuration observed

### Signup and provider controls

From the Sign In / Providers screenshot:

| Setting | Observed value |
|---|---|
| Allow new user signups | ON |
| Allow manual linking | OFF |
| Allow anonymous sign-ins | OFF |
| Confirm email | ON |

The owner subsequently supplied the complete Auth Providers inventory:

| Provider | Observed state |
|---|---|
| Email | ENABLED |
| Phone | DISABLED |
| SAML 2.0 | DISABLED |
| Web3 Wallet | DISABLED |
| Apple, Azure, Bitbucket, Discord, Facebook, Figma, GitHub, GitLab, Google, Kakao, Keycloak, LinkedIn (OIDC), Notion, Twitch, X/Twitter OAuth 2.0, deprecated Twitter, Slack (OIDC), deprecated Slack, Spotify, WorkOS, Zoom | All DISABLED |
| Custom Providers | Section available; no configured provider was reported |

**Provider decision:** Email is the only enabled provider observed. Keep phone, SAML, Web3, social OAuth and custom providers disabled until a documented business requirement, provider credentials, callback/redirect configuration, account-linking rules and security review are approved. Do not enable Google or phone merely for convenience. Email being enabled does not establish that production SMTP/delivery, templates, sender domain, quotas or leaked-password protection are ready; those remain separate checks.

**Proposed application onboarding rule:** A successful Supabase signup must not grant an application role or institution membership. New identities begin with no application access until a trusted invitation/admission/staff-provisioning workflow links them to an approved record and assigns a server-controlled role. Decide before public launch whether open signup remains enabled or is disabled in favor of invitation-only onboarding.

### Sessions

From the User Sessions screenshot:

| Setting | Observed value |
|---|---|
| Enforce single session per user | OFF |
| Time-box user sessions | 0 (never) |
| Inactivity timeout | 0 (never) |
| Dashboard limitation | Session configuration requires Pro plan or above |

Do not represent application-side session monitoring as equivalent to server-enforced Auth session lifetime. Before production, document the residual risk and decide whether a plan upgrade or compensating controls are required. Sensitive actions should require recent authentication/step-up verification; role and membership revocation must be checked server-side.

### Rate limits

From the Rate Limits screenshot:

| Operation | Observed limit |
|---|---:|
| Email sending | 2 emails/hour |
| SMS sending | 30 SMS/hour |
| Token refresh | 150 requests/5 minutes/IP |
| Token verification | 30 requests/5 minutes/IP |
| Anonymous sign-ins | 30 requests/hour/IP |
| Sign-ups and sign-ins | 30 requests/5 minutes/IP |

The screenshot also showed a Web3 signup/sign-in rate-limit row below the visible section; its exact value was not recorded. Review the full page before production. The email quota is likely restrictive for real onboarding and needs a deliverability/provider plan and an approved quota decision before launch. The Web3 rate-limit row below the captured viewport remains unverified.

### Attack protection

From the Attack Protection screenshot:

| Setting | Observed value |
|---|---|
| CAPTCHA protection | OFF |
| Leaked-password protection | Disabled; Dashboard prompted to configure an email provider |

**Decision:** Keep production launch blocked until the email provider and abuse controls are deliberately configured. Evaluate CAPTCHA for public-facing signup/sign-in endpoints and enable leaked-password protection when supported by the selected Auth/email configuration. Do not claim either control is active today.

## 3. URL configuration observed

From Authentication > URL Configuration:

| Setting | Observed value |
|---|---|
| Site URL | `http://localhost:3000` |
| Redirect URL allow-list | Empty |

This is a development placeholder, not a production URL. Before deploying the frontend, set the exact production origin and add only required callback/redirect URLs (including local development URLs only where needed). Avoid broad wildcard redirect patterns unless a documented use case requires them.

## 4. Database catalog and existing event trigger

Read-only catalog inspection recorded:

- PostgreSQL 17.12.
- No application relations in `public`; no application tables, views, materialized views, custom types, indexes, constraints, policies, storage buckets, or storage policies.
- `public.rls_auto_enable()` is an event-trigger function, owned by `postgres`, marked SECURITY DEFINER, with `search_path=pg_catalog`.
- Event trigger `ensure_rls` is enabled for `ddl_command_end` and tags `CREATE TABLE`, `CREATE TABLE AS`, and `SELECT INTO`.
- The function loops over DDL commands, filters to `public` table/partitioned-table objects, and enables RLS. Its exception handler logs errors without re-raising; this is a fail-open concern because table DDL may complete even if automatic RLS enabling fails.
- Effective function privileges included PUBLIC EXECUTE; the Security Advisor reported anon/authenticated SECURITY DEFINER execute warnings.
- A direct SQL call to the trigger function returned PostgreSQL's expected error that trigger functions can only be called as triggers. This does **not** establish the result of an HTTP PostgREST RPC request.
- Dashboard shows 0 of 1 functions exposed through Data API. Do not equate database EXECUTE ACLs with Data API exposure.
- No function/trigger/ACL modification or HTTP RPC test was performed.

**Disposition:** Do not drop, disable, replace, or revoke permissions on `ensure_rls` / `rls_auto_enable()` in production based solely on the generic Advisor warning. Reproduce behavior in a disposable local Supabase stack or isolated branch, verify event-trigger execution under the intended migration role, test failure behavior, and prove the PostgREST route is not callable before choosing a least-privilege remediation. Regardless of the trigger, every migration must explicitly enable RLS and include catalog assertions; never rely on the trigger as the sole guard.

## 5. Data API grants and role observations

- `anon`, `authenticated`, and `service_role` have USAGE but not CREATE on `public`.
- Default ACL inspection for new public tables did not show SELECT/INSERT/UPDATE/DELETE data privileges for Data API roles.
- The project uses Supabase-managed `auth`, `storage`, `realtime`, `vault`, and extension schemas. Do not modify their internal tables or default privileges as part of application migrations.
- `service_role` and database owner/superuser roles have elevated bypass capabilities; credentials must remain server-side and any privileged operation must independently authenticate and authorize its caller.

## 6. Outstanding gates before first hosted migration

- [x] Inspect the full Auth Providers list: Email enabled; Phone, SAML 2.0, Web3 and all listed third-party providers disabled; no custom provider reported.
- [ ] Review the complete Rate Limits page, including the unrecorded Web3 row below the captured viewport.
- [ ] Owner decision: open signup versus invitation-only onboarding. Recommended: keep account creation separate from application access; grant no role/membership until trusted provisioning.
- [ ] Configure and test a production email provider; approve email quota and templates.
- [ ] Decide CAPTCHA and leaked-password protection configuration.
- [ ] Set production Site URL and exact redirect allow-list when the deployment origin is known.
- [ ] Document session lifetime controls/plan limitation and compensating controls.
- [ ] Rehearse `rls_auto_enable()` / `ensure_rls` in an isolated environment, including error/fail-open behavior and HTTP RPC reachability.
- [ ] Close the existing Phase 1B business/legal sign-offs: DPDP counsel review, child/guardian model, retention schedule, finance/GST approval, payment provider, branch/role scopes, workflow approvals, certificate verification, and first migration scope.
- [ ] Generate and test migrations locally or in an isolated branch; run Supabase Security and Performance Advisors and role-context positive/negative RLS tests before any production apply.

## 7. Zero-cost local security rehearsal prepared

A disposable PostgreSQL 17 Docker fixture has been committed for local-only testing:

- `docker-compose.security-rehearsal.yml` binds only to `127.0.0.1:55432` and stores its database in tmpfs.
- `supabase/tests/event_trigger_security_rehearsal.sql` checks a swallowed-error fail-open reproduction, a propagated-error fail-closed control, and the successful RLS-enable path.
- `docs/LOCAL_SECURITY_REHEARSAL.md` contains Windows PowerShell run instructions and safety boundaries.

This is a plain PostgreSQL fixture, not a complete Supabase local stack. It does not establish hosted PostgREST RPC reachability or the exact hosted migration-role behavior. The harness is **prepared but not executed** because this session cannot run Docker on the owner's machine. No paid branch or hosted database change was made.

## 8. Release decision

**NO-GO for production application migrations and public user onboarding at this time.**

The project remains an empty application database with a documented design and a read-only configuration audit. The Data API's automatic exposure is correctly OFF, but Auth provider inventory, onboarding policy, production URLs/email, abuse controls, session limitations, the event-trigger rehearsal, and required business/legal approvals remain open.

No user records or application schema were created by this audit.
