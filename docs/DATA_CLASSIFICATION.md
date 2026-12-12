# Data classification, retention, and storage

**Status:** Proposed classification; confirm jurisdiction, contracts, and operational retention before collecting real learner records. No data or buckets are created by this document.

## Classification levels

| Level | Description | Examples | Baseline handling |
| --- | --- | --- | --- |
| C0 Public | Approved for public release | Published course catalog, certificate validity result with minimal fields | No personal contact/details; review before publication; rate limit public verification. |
| C1 Internal | Routine institutional operations | Branch directory, course schedule, batch metadata, internal templates | Authenticated scoped access; no public bucket; audit administrative changes. |
| C2 Confidential | Identifiable education and operational records | Names, contact details, applications, attendance, grades, mentor notes, certificates, ordinary communications | RLS by tenant/branch and relationship; least-privilege role/field access; private storage; redact logs; encrypt in transit/at rest; access audit for sensitive operations. |
| C3 Restricted | High-impact data and financial/security records | Date of birth, identity/guardian documents, accommodations, invoices, payment references, refunds, role assignments, audit logs, live-class credentials | Narrowest access; dedicated tables/fields/buckets; trusted server workflows; no client writes for privileged changes; explicit access audit, short-lived signed links, no secrets or full payment data in database. |

Classification is about data impact, not the table alone. A single JSON field or uploaded file can raise the entire record’s classification. Never put card PAN/CVV, bank credentials, passwords, access tokens, identity-document images, or live-session secrets in logs or ordinary metadata.

## Data inventory and minimum necessary use

| Domain | Likely class | Data minimization and access |
| --- | --- | --- |
| Institutions / branches | C1 | Legal and operational details; use tenant scope. Do not store unrelated website credentials. |
| Profiles, staff, memberships, role assignments | C2–C3 | Auth user id is the identity link; profile has only needed name/contact/locale. Employment and role history are restricted. Do not copy Auth secrets. |
| Student profiles | C2–C3 | Store legal name, learner number and necessary enrollment facts. Date of birth, guardian/contact, accommodation or identity information only if justified and specially restricted. Avoid free-form sensitive notes. |
| Prospects / applications | C2–C3 | Collect only information needed for admission; record consent/source and retention date; separate uploaded evidence into a private bucket. Applicant may view their own application only. |
| Courses, batches, enrollments, mentor assignment | C1–C2 | Schedule/catalog metadata is internal; learner linkage and progress are confidential. |
| Attendance, assignments, assessment results | C2 | Keep academic records scoped to learner and authorized staff; protect feedback/free text; students see their own rows. |
| Live class | C2–C3 | Persist schedule and provider reference only. Generate join credentials/tokens on demand; do not store reusable meeting passwords in table rows or logs. |
| Fees, invoices, payment transactions, refunds | C3 | Amounts, currency, invoice and provider reference only. Never store payment-card data or provider secrets. Keep finance tables separate from general profile access. |
| Certificates | C2; public verification C0 | Private issued document; verification response contains only validity, course/credential title, issue date and optionally learner display name if explicitly approved. Use an unguessable opaque verification token/hash; protect against enumeration. |
| Notifications / communications | C2–C3 | Keep content minimal; avoid including sensitive grades/financial amounts in push/email subject. Restrict messages to participants and scoped staff. |
| Report exports | C2–C3 | Default to aggregates; row-level exports require approval and logged purpose. Private export storage, expiry, short-lived download. |
| Audit / admin activity | C3 | Actor, action, target, scope, outcome, correlation id and redacted delta; no secrets or unnecessary full record snapshots. |

## Retention and legal holds: decision required

No universal retention duration is approved by this design. The earlier Phase 1A illustrative 12-month and seven-year durations are withdrawn as defaults; they must not be treated as legal or institutional policy. Before collection, the institution's records owner and India counsel must map each record class to its purpose, legal basis, erasure trigger, applicable statutory/tax/accreditation retention, litigation hold, processor obligations and backup deletion window. Make approved schedules effective-dated and configurable by record category; retain a reason and policy version for each exception/hold.

The DPDP Rules 2025 include purpose/class-specific erasure and security-log provisions; any minimum log/data periods apply only to their defined scope and commencement. Do not turn them into a blanket one-year or seven-year rule. Re-check commencement notifications and later amendments before production. Where consent is the processing basis, support withdrawal with comparable ease, preserve the withdrawal event, stop downstream processing where required, and retain only records supported by another lawful requirement. A legal hold needs owner, reason, review date and access audit; purges/anonymisation need approval and a durable redacted audit event. Backups must follow a documented bounded rotation and restore/erasure procedure.

## India-first defaults and DPDP design guardrails

- Initial deployment jurisdiction: India; keep country/jurisdiction as data so later country-specific rules can be added. This default does not settle the legal role of each institution or platform operator.
- Currency: INR, integer paise. Time: UTC in PostgreSQL, Asia/Kolkata default institution/branch timezone, branch override supported. Phone: E.164, +91 UI default, international numbers accepted.
- The Act defines a child as an individual who has not completed eighteen years. Do not assume every learner is a child: record an age state of unknown/child/adult only when needed, with policy version and reassessment date; collect exact date of birth only where a documented purpose requires it, in a separate restricted record.
- The Act section 9 and Rules 10/11 describe verifiable consent/guardian due diligence for children and people with a lawful guardian, subject to commencement, prescribed rules and exemptions. Record purpose, notice version, consenting principal/guardian, method, status, timestamps and withdrawal; do not store copies of identity documents or government identifiers by default. Use a non-reversible verification reference only when approved. A guardian relationship is not itself consent or access authorization.
- The DPDP Rules' Fourth Schedule education-institution entry is purpose-limited to tracking/behavioural monitoring for educational activities or child safety; it is not a blanket exemption for all processing of learners' data. Any applicable exemption must be determined by counsel and captured as purpose-specific policy, never inferred from institution type.
- Identity and accommodation information is C3. Keep it out of general profile/application JSON; store only necessary verification state or an approved minimum adjustment, with per-learner need-to-know access and access auditing. Avoid diagnosis and document copies unless independently justified.
- Payments remain disabled until an Indian gateway is chosen/configured with server-held credentials. Provider settings store no secret. GST-compatible invoices snapshot configurable registration, place-of-supply, tax components and tax-rule version; no rate or universal GST treatment is hard-coded.

## Official India privacy references

- [Digital Personal Data Protection Act, 2023 (MeitY/Gazette)](https://www.meity.gov.in/static/uploads/2024/02/Digital-Personal-Data-Protection-Act-2023.pdf), including definitions of child/Data Fiduciary and sections on lawful purpose, notice, consent and child data.
- [DPDP Act commencement notification, G.S.R. 843(E)](https://www.meity.gov.in/static/uploads/2025/11/c56ceae6c383460ca69577428d36828b.pdf).
- [Digital Personal Data Protection Rules, 2025, G.S.R. 846(E)](https://www.meity.gov.in/static/uploads/2025/11/53450e6e5dc0bfa85ebd78686cadad39.pdf), including commencement, child/guardian verification and Fourth Schedule conditions.

These references inform system design; legal counsel must confirm current effect, exemptions, required evidence and institution-specific obligations before production.

## Supabase Storage design

All buckets are private. Proposed buckets:

| Bucket | Class | Allowed object type / access |
| --- | --- | --- |
| admission-documents | C3 | Applicant’s own application uploads; admissions staff only for assigned institution/branch. No mentor/finance access by default. |
| learner-records | C3 | Student identity/guardian/approved education documents; student self-access only to explicitly shareable files; authorized admin, admissions, or finance only by document purpose. |
| assignment-submissions | C2 | Enrolled learner upload and own read; assigned mentor read/feedback for the exact batch. |
| finance-documents | C3 | Invoices/receipts/refund evidence; finance/admin in scope and owner student for their own invoice/receipt only. |
| certificates | C2 | Private certificate PDF for the owner and scoped authorized staff; public verifier never receives storage path. |
| communication-attachments | C2–C3 | Thread participants and scoped staff; apply attachment classification and size/type limits. |

Use opaque UUID object keys; do not place names, student numbers, email addresses, or other PII in paths. A protected file_records row maps bucket and key to tenant/branch, uploader/owner, classification, retention date, and one authorized parent record. Storage RLS on storage.objects must require a matching metadata row and the exact parent-record authorization; a path-prefix check alone is not authorization. Restrict list operations as well as download and upload.

Uploads go through a trusted flow or a tightly scoped user JWT policy that validates parent ownership, MIME type, size, and allowed status. Scan files before staff consumption; reject executable content and unsafe archives; store checksum and scan state if needed. Downloads use short-lived signed URLs created only after rechecking authorization. Never set buckets public, cache sensitive files publicly, or persist signed URLs. Deletion, replacement, retention expiry, and legal hold must synchronize object and metadata lifecycle.

## Open classification decisions

Confirm countries/jurisdictions and age ranges (including minors), consent/guardian model, whether accommodations or identity evidence are actually needed, staff HR data scope, payment provider and permitted references, certificate public fields, exact record retention with counsel/records owner, export approval thresholds, and incident-notification obligations. See [THREAT_MODEL.md](THREAT_MODEL.md).
# Phase 1B implemented-slice access and handling

The migration includes only minimal institution/branch metadata, user display name, membership/role lifecycle, student display name and status, batch/enrollment/mentor assignment, invitation email, access-change request, provisioning events and audit metadata. It does not collect date of birth, government identity, disability/accommodation, guardian, payment, grade, assignment file, communication content or certificate data. Invitation email and Auth identity are restricted personal data; display names and student/batch links are confidential education records; role/membership and audit records are restricted administrative/security data. Access is scoped by row policies, not only UI. Finance has no student-profile access in this foundation. Raw email is not copied into audit event payloads.

No broad universal retention duration is set. Retention, export, correction, anonymization and backup expiry require the data owner and applicable India counsel to approve per class before production. Audit events should be append-only and access-restricted; production retention/immutability/export controls still require operational approval and backup lifecycle design.
