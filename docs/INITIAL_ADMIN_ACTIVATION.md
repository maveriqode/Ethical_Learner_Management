# Initial Institution Admin Activation

The first Institution Admin is provisioned through an activation code and verified email OTP. This is separate from staff invitations and does not use an Auth invitation redirect.

## Super Admin workflow

1. Open Platform Control Plane → Institutions.
2. Select **Generate activation code** for an active institution.
3. Enter the administrator's verified contact email.
4. Share the activation page URL and one-time activation code through separate trusted channels.
5. The raw activation code is displayed once only. If it is lost, revoke it by generating a replacement.

The activation code is generated with 128 bits of cryptographic randomness, expires after 24 hours, and is stored only as a SHA-256 hash. A replacement revokes the previous pending activation for that institution. Existing first-admin email invitations are revoked and the legacy first-admin invitation RPCs are disabled.

## Recipient workflow

1. Open the activation page and enter the verified email and activation code.
2. The server validates the code, expiry, attempt limit, and OTP rate limit before sending a six-digit email OTP.
3. Verify the email OTP in the app.
4. New Auth identities create a password. Existing confirmed accounts retain their existing password.
5. The server atomically creates the active institution membership and admin role only after checking the authenticated user's confirmed email, activation code, password, institution status, and single-admin invariant.
6. The existing role-assignment trigger creates the Admin ID. Future sign-ins continue to use Admin ID + password.

## Security controls

- The activation table is in the private app_private schema, has RLS enabled, and grants no direct table access to browser roles.
- Only the Super Admin RPC can create an activation.
- The public OTP Edge Function uses a service-role-only RPC to validate activation secrets and enforce a five-attempt limit, five OTP-send limit, and 60-second resend interval.
- The OTP endpoint returns generic errors and never reveals whether an email or activation exists.
- No institution role or tenant data access is granted by code validation or OTP send alone.
- Final activation uses auth.uid() and the confirmed auth.users.email; client-supplied role or user IDs are never trusted.
- Membership creation, role assignment, and audit records are committed in one database transaction.
- Admin ID + password login and tenant RLS policies are unchanged.

## Supabase email OTP template

Supabase sends a six-digit OTP only when the **Authentication → Email Templates → Magic Link** template includes {{ .Token }}. For example:

```html
<h2>Ethical Learner email verification</h2>
<p>Enter this one-time code in the activation page:</p>
<p style="font-size: 24px; font-weight: 700; letter-spacing: 4px">{{ .Token }}</p>
<p>This code expires according to the project's Email OTP Expiration setting.</p>
```

Do not use {{ .ConfirmationURL }} as the only content for this flow: that sends a clickable link rather than a code. Some new Free projects using Supabase's default SMTP cannot customize Auth templates; if the template editor is unavailable, configure a supported custom SMTP provider before testing activation.

## Environment and release boundary

- The activation page is a normal app route at /activate-admin; it does not rely on a Vercel deployment redirect.
- The page URL is based on the current app origin. A Vercel preview protected by team SSO is still inaccessible to recipients who are not allowed into that preview. Keep preview protection enabled; use an approved accessible staging origin for recipient testing.
- This workflow is for staging only. Do not merge the feature branch or deploy production as part of staging validation.
