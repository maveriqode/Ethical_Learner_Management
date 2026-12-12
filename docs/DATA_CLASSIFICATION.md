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

## Proposed retention schedule

This is a starting proposal, not legal advice or a final statutory schedule.

- **Prospect/application not admitted:** retain only while needed for admissions and appeal obligations; proposed 12 months from closure, then delete or irreversibly de-identify, subject to consent and applicable law.
- **Student academic and attendance record:** retain for the institutionally approved education-record period; likely tied to completion and appeal/accreditation requirements. Exact period unresolved.
- **Finance invoices, payment/refund and approval evidence:** proposed seven years from financial close, subject to accountant and jurisdictional confirmation.
- **Audit and role-change records:** proposed seven years, subject to legal hold and compliance confirmation; preserve records needed to explain access to retained educational/financial records.
- **Notifications and routine communications:** proposed 12 months unless a case, complaint, or legal hold requires retention.
- **Temporary signed URLs and export artifacts:** URLs expire within minutes; exports expire within 24 hours by default. Delete object and record at expiry unless legal hold.
- **Backups:** define a bounded rotation and documented deletion propagation; backup retention must not silently exceed the governing data schedule.

Implement retention with explicit retention_until, legal-hold state where justified, monitored purge jobs, and an audit event for deletion/anonymization. Avoid silent indefinite retention. Legal holds suspend only relevant deletion and require owner, reason, and review date. Student deletion/anonymization must preserve only records the institution is permitted/required to retain and sever identity links where lawful.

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
