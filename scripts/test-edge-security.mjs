import assert from "node:assert/strict";
import { readdir, readFile } from "node:fs/promises";
import { resolve } from "node:path";

const root = process.cwd();
const config = await readFile(resolve(root, "supabase/config.toml"), "utf8");
assert.match(config, /\[auth\][\s\S]*?enable_signup\s*=\s*false/, "public signup must remain disabled");
const functionDirectories = await readdir(resolve(root, "supabase/functions"), { withFileTypes: true });
const handlers = functionDirectories.filter((entry) => entry.isDirectory());
assert.ok(handlers.length > 0, "at least one authenticated Edge Function is expected");
for (const handler of handlers) {
  const source = await readFile(resolve(root, "supabase/functions", handler.name, "index.ts"), "utf8");
  if (handler.name === "admin-activation-otp") {
    // This is the only public activation endpoint. A 128-bit one-time code is
    // checked and rate-limited by a service-role-only RPC before Auth sends OTP.
    assert.match(config, /\[functions\.admin-activation-otp\][\s\S]*?verify_jwt\s*=\s*false/, "activation OTP endpoint must be public only because it validates the activation secret itself");
    assert.match(source, /withSupabase\(\{\s*auth:\s*["']none["']\s*\}/, "activation OTP endpoint must use the public auth mode");
    assert.match(source, /ctx\.supabaseAdmin\.rpc\(\s*["']prepare_initial_admin_activation["']/, "activation code must be checked by the server-only database RPC");
    assert.match(source, /ctx\.supabaseAdmin\.auth\.signInWithOtp/, "email OTP must be sent only after activation-code validation");
    assert.doesNotMatch(source, /return json\([^\n]*email/i, "activation OTP endpoint must not reveal the private email");
  } else if (handler.name === "admin-id-auth" || handler.name === "admin-id-recover") {
    // Admin ID password endpoints are scoped no-session exceptions: they accept
    // only an ID + password, resolve aliases server-side, and return only Auth
    // sessions. Gateway JWT verification remains enabled.
    assert.match(config, new RegExp(`\\[functions\\.${handler.name}\\][\\s\\S]*?verify_jwt\\s*=\\s*true`), `${handler.name} must remain behind gateway JWT verification`);
    assert.match(source, /withSupabase\(\{\s*auth:\s*["']none["']\s*\}/, "Admin ID auth must not require a pre-existing user session");
    assert.match(source, /ctx\.supabaseAdmin\.rpc\(\s*["']resolve_login_email["']/, "Admin ID auth must resolve aliases only with the server-side client");
    if (handler.name === "admin-id-auth") assert.match(source, /ctx\.supabaseAdmin\.auth\.signInWithPassword/, "Admin ID auth must delegate password verification to Supabase Auth");
    if (handler.name === "admin-id-recover") assert.ok(source.includes('!email.endsWith("@accounts.learner.invalid")'), "email-free accounts must use administrator-issued password resets");
    if (handler.name === "admin-id-recover") assert.match(source, /ctx\.supabaseAdmin\.auth\.resetPasswordForEmail/, "Admin ID recovery must delegate recovery delivery to Supabase Auth");
    assert.doesNotMatch(source, /return json\([^\n]*email/i, "Admin ID auth must never return the private email");
  } else if (handler.name === "staging-user-provision") {
    assert.ok(source.includes('STAGING_PROJECT = "nqautevgnztparltgcup"'), "staging account provisioning must be pinned to the staging project");
    assert.ok(source.includes('ctx.supabase.rpc("authorize_staging_user_creation"'), "Auth user creation must be authorized before the privileged Auth API call");
    assert.ok(source.includes('body.role === "admin"'), "direct credential provisioning must not bypass platform Institution Admin onboarding");
    assert.ok(source.includes('ctx.supabaseAdmin.rpc("create_pending_staging_user"'), "new accounts must be staged without active roles until first-login password change");
    assert.ok(source.includes("email_confirm: true"), "staging internal identity must be confirmed without sending email");
    assert.ok(source.includes("accounts.learner.invalid"), "new staging accounts must use a reserved non-deliverable internal identity");
    const createAction = source.split('if (action === "create")')[1]?.split('if (action === "attach-existing")')[0] ?? "";
    assert.ok(!createAction.includes("email(body.email)"), "new staging accounts must not require a user-supplied email; verified existing-account attachment remains separate");
    assert.ok(source.includes("must_change_password: true"), "new accounts must carry a trusted first-login password-change flag");
    assert.ok(!source.includes('action === "activate"'), "manual email-confirmation finalization must be removed");
    assert.ok(source.includes("updateUserById"), "temporary password reset must use the server-side Auth admin client");
    assert.ok(!source.includes("inviteUserByEmail") && !source.includes("signInWithOtp"), "staging provisioning must not depend on email delivery");
  } else if (handler.name === "complete-first-login") {
    assert.ok(source.includes('STAGING_PROJECT = "nqautevgnztparltgcup"'), "first-login completion must be pinned to staging");
    assert.match(source, /withSupabase\(\{\s*auth:\s*["']user["']\s*\}/, "first-login completion must require the user's JWT");
    assert.ok(source.includes('ctx.supabaseAdmin.rpc("complete_staging_user_first_login"'), "only the authenticated first-login handler may activate the pending role");
    assert.ok(source.includes("must_change_password !== true"), "first-login completion must check trusted app metadata");
    assert.ok(source.includes("password: body.password"), "first-login completion must set a user-chosen password server-side");
  } else if (handler.name === "provision-invitation") {
    assert.match(source, /withSupabase\(\{\s*auth:\s*["']user["']\s*\}/, "disabled invitation endpoint must still require a user JWT");
    assert.ok(source.includes("invitation_onboarding_disabled"), "legacy staff invitation creation must be disabled");
    assert.ok(!source.includes("inviteUserByEmail"), "disabled staff invitation endpoint must never send email");
  } else if (handler.name === "accept-invitation") {
    assert.match(source, /withSupabase\(\{\s*auth:\s*["']user["']\s*\}/, "disabled invitation acceptance endpoint must still require a user JWT");
    assert.ok(source.includes("invitation_onboarding_disabled"), "legacy staff invitation acceptance must be disabled");
    assert.ok(!source.includes("accept_invitation_by_identity"), "disabled invitation endpoint must not activate old invitation tokens");
  } else {
    assert.match(source, /withSupabase\(\{\s*auth:\s*["']user["']\s*\}/, `${handler.name} must require a verified user JWT`);
    assert.match(source, /ctx\.supabase\.rpc|ctx\.supabase\.from/, `${handler.name} must use the caller-context client for database authorization`);
  }
}
const provisioningUi = await readFile(resolve(root, "src/UserProvisioning.tsx"), "utf8");
assert.ok(!provisioningUi.includes("email:email.trim().toLowerCase()"), "new account form must not submit a personal email");
assert.ok(provisioningUi.includes("Existing account email"), "verified existing-account attachment remains a separate email-based workflow");
const frontendFiles = await readdir(resolve(root, "src"), { recursive: true });
for (const relative of frontendFiles.filter((name) => typeof name === "string" && /\.(ts|tsx|js|jsx)$/.test(name))) {
  const source = await readFile(resolve(root, "src", relative), "utf8");
  assert.doesNotMatch(source, /SUPABASE_SERVICE_ROLE|sb_secret_[A-Za-z0-9_-]+|service_role[_-]?key/i, `privileged credential reference found in ${relative}`);
}
console.log(`PASS: ${handlers.length - 3} protected Edge handlers require user JWT; Admin ID auth/recovery and code-gated OTP endpoints use scoped server-side checks. Frontend contains no privileged key reference.`);
