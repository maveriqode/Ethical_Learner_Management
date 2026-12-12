# Threat model

**Status:** Phase 1A threat model, updated with the read-only live Supabase catalog and Dashboard configuration audit recorded in [PHASE_1B_LIVE_SUPABASE_AUDIT.md](PHASE_1B_LIVE_SUPABASE_AUDIT.md). No application schema, SQL migration, policy, grant, Auth setting, Data API setting, storage bucket, or deployment was changed by that audit. Isolated trigger rehearsal and live security testing remain outstanding.

## System and trust boundaries

**Assets:** learner identity/contact and education records; admissions evidence; attendance/grades/mentor notes; staff identities and role grants; invoices/payment/refund evidence; certificates; private files; audit history; Supabase Auth sessions and server secrets.

**Components:** React/Vite browser; Supabase Auth; PostgreSQL/PostgREST; Supabase Storage; trusted Edge Functions/payment/class/notification providers; GitHub and CI; institution/branch operators; platform break-glass operators.

**Boundaries:** browser-to-Data-API (public anon key, user JWT); browser-to-Storage (user JWT); Edge Function-to-Supabase (user JWT and narrowly held server secrets); provider webhook-to-function; institution-to-institution tenant boundary; branch boundary; role boundary; public certificate verifier to private learner record. The public website/admin panel is outside this system and must remain isolated.

**Trust assumptions to validate:** TLS and Supabase platform controls are correctly configured; Auth JWT verification is enabled; app data is in the dedicated project; no copied credentials or database; function secrets are limited; database owners/service role are not exposed; migrations and CI cannot silently disable RLS.

## Adversaries and failure modes

- Anonymous internet user; malicious authenticated student; compromised staff account; malicious or compromised mentor; mistaken administrator; compromised Edge Function/provider secret; malicious upload; leaked GitHub/CI credential; insider with database owner/service-role access; accidental migration; configuration drift.
- Human error: wrong tenant/branch assignment, overbroad role, wrong learner link, bulk export, mistyped payment/refund, duplicate webhook, accidental public bucket, stale access after staff termination.
- Abuse is considered across confidentiality, integrity, availability, and accountability, including cross-tenant access, self-escalation, record enumeration, fraud, deletion, and audit tampering.

## Threat/control register

| Threat | Impact | Primary controls | Residual risk / evidence required |
| --- | --- | --- | --- |
| Student/mentor accesses another learner or institution | Privacy harm, legal exposure | RLS on each exposed table; tenant-aware composite FKs; self/active-assignment scope; negative policy tests; no broad list endpoints | Policy join mistakes remain possible; test cross-tenant and cross-branch IDs and every foreign-key path. |
| User changes role in profile/JWT metadata | Privilege escalation | Ignore raw_user_meta_data; role assignments in protected DB; trusted approval/provisioning; no client grant writes; revocation-safe live lookup | Server-role or auth-hook compromise; inspect grants, function owner, token claims, and revocation latency. |
| Mentor enumerates an entire branch | Exposure of minors/education records | Require exact active batch assignment and enrollment relationship; only minimum learner fields; no unrestricted student list | Assignment lifecycle mistakes; test after reassignment, end date, suspension, and withdrawn enrollment. |
| Admissions staff sees finance/mentor-only fields | Unnecessary sensitive exposure | Separate finance tables and field-limited views/endpoints; RLS is row-level only; scoped UI and API; no broad SELECT * views | Postgres grants/views may expose columns; review generated REST schema and RPC result shapes. |
| Finance misuse or fraudulent refund | Financial loss, false ledger | Immutable payment events; idempotent provider webhooks; dual control; amount thresholds; requester != approver; server-only provider secrets; reconciliation and audit | Provider compromise, collusion, or incorrect threshold; define provider and approval limits; reconcile bank/provider settlement. |
| Self-approval or role escalation | Unauthorized admissions, certificates, refunds, admin | Workflow states and assigned approval steps; requester cannot approve; second-person super-admin changes; trusted transaction checks current role/scope | Operational collusion; test concurrent approval, revoked approver, replay, and race conditions. |
| Private file URL or object path leaks | Identity/financial document disclosure | Private buckets; storage.objects RLS matched to authorized file_records; opaque paths; brief signed URL expiry; no public URLs; access audit | Signed URL remains bearer-access until expiry; keep duration minimal and do not log it. |
| Malicious file or oversized upload | Malware, service compromise, denial of service | Allowlisted types/sizes; upload state quarantine; scan before use; safe archive handling; content-disposition; rate limits | Scanner bypass and zero-days; isolate scanning and limit execution/rendering. |
| Payment or class-provider secret leaks | Account takeover, fraudulent charge or class entry | Secret store only; never VITE_*; no provider secret in DB/logs; rotate and scope; server-side token generation | Runtime compromise; document rotation, incident response and provider revocation. |
| Report/export exfiltration | Bulk privacy breach | Aggregate-first; export permission separate from read; purpose and approval; audited fields/row count; private short-lived file; expiry | Authorized insider can still misuse; define thresholds, alerting, watermarking and review. |
| Audit history altered or missing | No accountability; concealment | Append-only role separation; client writes denied; audit sensitive changes at transaction boundary; protected export/retention; monitor gaps | Service-role/owner can bypass ordinary restrictions; separate credentials and external immutable backup if risk warrants. |
| DDL/event trigger privilege abuse | Privileged DDL side effects, migrations fail closed/open | Inspect exact event, body, owner, ACL, search path, DDL reachability and dependencies; stage tests; do not blindly disable; explicit RLS migration checks | Current supplied function body/config are unverified here; must inspect before any change. |
| SECURITY DEFINER search-path/object-shadow attack | Privilege escalation | Avoid definer routines; any necessary routine: fixed path, qualified names, no dynamic SQL, minimal owner, revoked PUBLIC/anon, narrow EXECUTE, code review | Supabase-managed roles and ownership have special behavior; reproduce on isolated PG17 before approval. |
| RLS bypass via service role/table owner | Full tenant data exposure | Server-only service key; no browser exposure; authenticate/authorize before privileged action; restrict DB owner access; audit break-glass | Highly privileged compromise bypasses RLS; key rotation, separation and incident response required. |
| Cross-site request/session abuse or stolen account | Unauthorized actions | Supabase Auth MFA for privileged roles; short sessions/refresh policy; reauthentication for role/finance actions; secure headers; rate limits; revoke sessions on termination | Phishing and endpoints; define MFA/session policies and anomaly response. |
| Webhook spoof/replay | Fake payment/refund/class events | Verify provider signature, timestamp and event id; idempotency unique constraint; reconcile amount/currency/status server-side | Provider signing key compromise or event ordering; test replay and out-of-order delivery. |
| Audit/file/PII leak through logs | Secondary data breach | Structured redacted logs; omit tokens, signed URLs, payloads and full PII; least-privilege observability and retention | Debug traces may capture fields; review logging and crash-report configuration. |
| Migration accidentally exposes table | Bulk unauthorized read/write | RLS in same migration; no table grants before policies; catalog gate checks RLS/policies/grants; migration review; deny by default | Owner/service role bypass; CI must use realistic API-role tests. |
| Data loss / ransomware / accidental deletion | Service interruption, loss of records | Supabase backup/PITR plan; tested restore; immutable financial facts; soft delete only where valid; legal hold | Recovery-point/retention unknown; set RPO/RTO and run restore drills. |
| Minor consent/retention mishandled | Privacy/legal harm | Data minimization, guardian/consent workflow if required, jurisdiction-specific retention, legal-hold process | Jurisdictions, age ranges, statutory duties not confirmed. |

## Existing RLS auto-enable function/event trigger

Supplied observations: live PostgreSQL 17; public.rls_auto_enable() is SECURITY DEFINER and executable by anon and authenticated; enabled event trigger ensure_rls is attached. They have not been independently queried here.

Do not infer that the EXECUTE grant alone enables direct function invocation: event-trigger functions are invoked by PostgreSQL for configured DDL events and cannot generally be called as an ordinary scalar/RPC function. The actual exposure depends on the trigger's event/tag filter, who can issue matching DDL, function body, owner, fixed or mutable search path, dynamic SQL and object ownership. If it only enables RLS on newly created public tables, its effect may be protective by default (new table has no client policies and therefore ordinary API roles cannot see rows); it still does not verify policies and may break migrations/apps expecting table access. A SECURITY DEFINER routine executing DDL under a powerful owner can turn a reachable event into a privilege boundary, especially with unsafe identifier resolution or dynamic SQL. Confirm rather than assume either exploitability or harmlessness.

**Remediation sequence:** (1) read-only catalog capture of pg_get_functiondef, owner, prosecdef, proconfig, expanded ACL, trigger evtevent/tags/evtenabled/function OID, schema CREATE grants, dependencies, and RLS status; (2) source review for dynamic SQL, path shadowing, exception behavior and target scope; (3) test same DDL as each relevant role in a disposable PostgreSQL 17/Supabase environment, including migration and API behavior; (4) adopt explicit per-migration RLS and a CI check; (5) decide whether to keep, harden, replace, or retire the automation; (6) only then prepare a separately reviewed change, rollback and monitored staging rollout. Revoke anon/authenticated EXECUTE only after testing trigger execution implications and confirming no legitimate call path. Never drop/disable trigger first.

## Security validation plan before production

- Verify every public base table has RLS enabled; review FORCE RLS, owners, grants, policies, views, RPCs and exposed schemas.
- Run tests as anon, authenticated student A/student B, assigned/unassigned mentor, admissions, finance, branch admin and institution admin; include cross-tenant/branch, inactive membership, expired/revoked role, null scope, and malformed IDs.
- Test role-change, refund, admissions, certificate and export workflows for requester/approver separation, stale roles, race, replay and duplicate webhook.
- Verify Storage upload/list/read/update/delete independently for every bucket and each role; test guessed object keys, path traversal, wrong metadata parent, expired link and legal hold.
- Inspect logs, errors, exports, notifications and browser bundles for secrets/PII; test rate limits, MFA and session revocation for privileged roles.
- Validate restore, alerting, backup retention, purge/legal-hold and incident response.


## India-first privacy and finance risks

The initial deployment jurisdiction is India. The Digital Personal Data Protection Act defines a child as a person under 18, but students are not presumed to be children. Legal review must decide which institution is the Data Fiduciary for each purpose, whether the OS operator acts as Data Processor or has separate fiduciary purposes, the applicable DPDP commencement and rules, consent/notice/rights workflows, guardian verification standard, and any institution-specific exemption. The Rules' education-institution entry in the Fourth Schedule is limited to tracking/behavioral monitoring for educational activities or child safety; do not treat it as a general education-record consent exemption. These are release gates, not legal conclusions. Official sources and exact notifications are linked in DATA_CLASSIFICATION.md.

Threats from storing unnecessary date of birth, government identity documents, guardian contacts, disability/accommodation details or unverified guardian access are mitigated by purpose minimization, separate C3 tables, no document-copy default, explicit guardian access grants, age-state/version/recheck fields, per-purpose consent events, and need-to-know audit. Verify guardian adult/relationship (and any lawful guardianship basis where applicable) without retaining identity evidence unless approved. Withdrawal must not silently erase a legally required financial/academic record; route through a purpose/legal-basis review and retain only what is supported.

India-specific payment risks include gateway fraud, webhook replay, misapplied INR/paise, refunds exceeding successful net settlement and leaked provider secrets. Keep payment disabled until provider/merchant account, credential storage, webhook signing, idempotency and reconciliation are approved; provider credentials remain in server secret storage only. GST risks include incorrect registration, place of supply, invoice treatment, tax components or rate changes. Snapshot the institution's effective tax registration and approved tax calculation/version per issued invoice; do not hard-code tax rates or infer an institution is GST-registered. Finance/accounting sign-off is required.

Retention periods are unresolved. The prior draft's example periods are withdrawn as defaults. Map each purpose and record class to current DPDP commencement/rules, accounting/tax and education obligations, legal holds, processor contracts and backup lifecycle. Do not treat a rule-specific minimum log period as a universal retention schedule.
