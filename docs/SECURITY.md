# Security baseline

## Credentials

- Only `VITE_SUPABASE_URL` and the public anon/publishable key may be present in browser configuration.
- Never use a service-role key, database password, JWT signing secret, or private API key in frontend code, a `VITE_*` variable, GitHub, or logs.
- Store local values in ignored `.env.local`. Keep `.env.example` limited to safe placeholders.
- Privileged server-side secrets belong only in the appropriate trusted runtime secret store.

## Authorization

- Enforce authorization in PostgreSQL with RLS on every table reachable by the application.
- Enable RLS before exposing a table or storage bucket. Design explicit policies from the approved role and record scope matrix.
- Do not use user-editable `user_metadata` as an authorization source. Users must not assign or elevate their own roles.
- Implement role provisioning and changes through trusted, auditable server-side paths with least privilege.
- Apply deny-by-default access until an explicit policy has been reviewed. The current Phase 1B local migration has explicit RLS and no direct browser DML for its 14 foundation tables; this is not the full application policy set and has not been applied to hosted Supabase.

## Sensitive education records

Before collecting real records, define data minimization, access scopes, retention/deletion, audit requirements, backup, incident response, and applicable jurisdictional obligations. Avoid putting sensitive learner data in logs or sample fixtures.

## Review checklist for future migrations

1. Identify the data classification and intended actors for each table and bucket.
2. Enable RLS and add explicit select/insert/update/delete policies for approved roles and row scopes.
3. Verify role claims cannot be user-edited and cannot be stale after revocation.
4. Review storage object policies and signed URL lifetimes.
5. Test both authorized and unauthorized access paths before release.

## Phase 1C authentication state

The browser Supabase client is created only when public URL/anon configuration is available; missing configuration renders a nonfunctional preview state instead of throwing during app load. Login, generic password recovery, reset-password, invitation acceptance, session validation and logout use Supabase Auth through the public client. Application roles and access context come from a verified-JWT Edge Function/database RPC; no `raw_user_meta_data` claim is used. Staff invitation/auth-admin calls run in the trusted Edge Function and retain RLS/RPC authorization; the service role is never in Vite/browser code. Existing confirmed accounts can link only after confirmed-email identity verification in the database. Provider-backed delivery has not been end-to-end tested; no-email existing-account status is shown explicitly. Do not treat UI route gating as an authorization boundary.
