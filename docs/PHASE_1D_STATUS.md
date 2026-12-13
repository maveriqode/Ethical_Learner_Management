# Phase 1D — Core Academic Operations

## Branch status

This branch contains a reconstructed Phase 1D implementation slice based on the repository's Phase 1B tenant/auth foundation. The original Codex local commit could not be recovered through the GitHub connector, so this branch does not claim to contain that local commit or its reported 86-assertion result.

## Included in this draft

- Tenant- and branch-scoped tables for admission enquiries/applications, courses, mentor profiles, batch schedules, attendance sessions/records, learner contacts, and private document metadata.
- RLS enabled on every table, with policies delegating role and learner access checks to the existing app_private authorization helpers.
- Admission enquiry/application lifecycle audit triggers writing to the existing append-only audit event stream.
- Typed frontend services for admissions, courses and attendance reads.
- Branch-scoped screens for Admissions, Learners, Courses & Batches, Mentors & Staff, and Attendance.
- A pgTAP schema/RLS assertion file included in the security test command.

## Not yet verified

The GitHub connector can write repository files but does not provide a local Node/Supabase execution environment in this workflow. Therefore the following have **not** been run against this branch here:

- npm ci
- npm run typecheck
- npm test
- npm run build
- npm run test:security
- supabase db lint --schema public,app_private --fail-on warning
- Browser/mobile end-to-end checks

The new migration and test file require local execution and security review before merge. This is a draft review artifact, not a production-ready release.

## Explicit exclusions

- No hosted Supabase migration, Auth setting, policy, grant, bucket, trigger, or Edge Function was changed or deployed.
- No existing public Ethical Learner website/admin project was accessed or modified.
- No payment provider, email/SMS provider, video provider, or live-class integration was enabled.
- No PR was merged and no production deployment was made.

## Next verification gate

Run the full local validation suite against a disposable Supabase stack, fix every migration/type/test failure, then extend the academic workflows with approved admission conversion, student provisioning, mentor assignment management, attendance marking/locking, and a live dashboard. Do not apply the migration to hosted Supabase before independent review and explicit release approval.
