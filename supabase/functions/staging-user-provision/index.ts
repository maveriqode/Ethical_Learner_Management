import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

const STAGING_PROJECT = "nqautevgnztparltgcup"
const json = (body: unknown, status = 200) => Response.json(body, {
  status,
  headers: { "Cache-Control": "no-store", "Pragma": "no-cache" },
})
const uuid = (value: unknown): value is string =>
  typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)
const email = (value: unknown): value is string =>
  typeof value === "string" && value.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value.trim())
const roles = ["admin", "admissions", "finance", "mentor", "student"]
function temporaryPassword() {
  const bytes = crypto.getRandomValues(new Uint8Array(24))
  return Array.from(bytes, value => value.toString(16).padStart(2, "0")).join("")
}

export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405)
    const projectUrl = Deno.env.get("SUPABASE_URL") ?? ""
    let projectHost = ""
    try { projectHost = new URL(projectUrl).hostname } catch { /* fail closed */ }
    if (projectHost !== `${STAGING_PROJECT}.supabase.co`) {
      return json({ error: "staging_workflow_disabled" }, 404)
    }

    let body: Record<string, unknown>
    try { body = await req.json() } catch { return json({ error: "invalid_json" }, 400) }
    const action = body.action

    if (action === "create") {
      if (body.role === "admin") return json({ error: "institution_admin_uses_platform_onboarding" }, 403)
      if (!uuid(body.institutionId) || (body.branchId != null && !uuid(body.branchId))
        || !roles.includes(String(body.role)) || !email(body.email)
        || typeof body.displayName !== "string" || body.displayName.trim().length < 2
        || body.displayName.trim().length > 120) {
        return json({ error: "invalid_request" }, 400)
      }
      const normalizedEmail = body.email.trim().toLowerCase()
      const { data: authorized, error: authorizationError } = await ctx.supabase.rpc("authorize_staging_user_creation", {
        p_institution_id: body.institutionId,
        p_branch_id: body.branchId ?? null,
        p_role: body.role,
        p_target_email: normalizedEmail,
      })
      if (authorizationError || authorized !== true) {
        return json({ error: "account_creation_not_authorized" }, 403)
      }
      const password = temporaryPassword()
      const { data: created, error: createError } = await ctx.supabaseAdmin.auth.admin.createUser({
        email: normalizedEmail,
        password,
        email_confirm: true,
        app_metadata: { must_change_password: true, provisioning_mode: "direct_temporary_password" },
        user_metadata: { display_name: body.displayName.trim() },
      })
      if (createError || !created.user) {
        const duplicate = createError?.code === "email_exists" || createError?.code === "user_already_exists"
        return json({ error: duplicate ? "account_already_exists" : "account_creation_failed" }, duplicate ? 409 : 502)
      }
      const { data: loginId, error: pendingError } = await ctx.supabaseAdmin.rpc("create_pending_staging_user", {
        p_user_id: created.user.id,
        p_institution_id: body.institutionId,
        p_branch_id: body.branchId ?? null,
        p_role: body.role,
        p_display_name: body.displayName.trim(),
        p_created_by: ctx.userClaims?.id,
      })
      if (pendingError || typeof loginId !== "string" || !loginId) {
        await ctx.supabaseAdmin.auth.admin.deleteUser(created.user.id)
        return json({ error: "account_creation_failed" }, 502)
      }
      return json({
        status: "created_pending_first_login",
        userId: created.user.id,
        loginId,
        temporaryPassword: password,
        displayName: body.displayName.trim(),
        role: body.role,
        institutionId: body.institutionId,
      })
    }

    if (action === "attach-existing") {
      if (!uuid(body.institutionId)
        || (body.branchId != null && !uuid(body.branchId))
        || !roles.includes(String(body.role))
        || !email(body.email)
        || typeof body.displayName !== "string" || body.displayName.trim().length < 2
        || body.displayName.trim().length > 120) return json({ error: "invalid_request" }, 400)

      const normalizedEmail = body.email.trim().toLowerCase()
      const { data: targetUserId, error: resolveError } = await ctx.supabase.rpc("find_staging_auth_user_by_email", {
        p_target_email: normalizedEmail,
      })
      if (resolveError || !uuid(targetUserId)) {
        return json({ error: "verified_existing_account_required" }, 409)
      }
      const { data: lookup, error: lookupError } = await ctx.supabaseAdmin.auth.admin.getUserById(targetUserId)
      if (lookupError || !lookup.user?.email_confirmed_at
        || lookup.user.email?.toLowerCase() !== normalizedEmail) {
        return json({ error: "verified_existing_account_required" }, 409)
      }

      const { data: authorized, error: authorizationError } = await ctx.supabase.rpc("authorize_staging_user_attachment", {
        p_user_id: targetUserId,
        p_institution_id: body.institutionId,
        p_branch_id: body.branchId ?? null,
        p_role: body.role,
        p_target_email: normalizedEmail,
      })
      if (authorizationError || authorized !== true) {
        return json({ error: "existing_account_attachment_not_authorized" }, 403)
      }

      const { data: provisioned, error: provisionError } = await ctx.supabase.rpc("provision_staging_user", {
        p_user_id: targetUserId,
        p_institution_id: body.institutionId,
        p_branch_id: body.branchId ?? null,
        p_role: body.role,
        p_display_name: body.displayName.trim(),
      })
      if (provisionError || !provisioned?.loginId) {
        return json({ error: "existing_account_attachment_failed" }, 409)
      }
      return json({ status: "attached", loginId: provisioned.loginId })
    }

    if (action === "activate") {
      if (!uuid(body.institutionId) || !uuid(body.userId)
        || (body.branchId != null && !uuid(body.branchId))
        || !roles.includes(String(body.role))
        || typeof body.displayName !== "string" || body.displayName.trim().length < 2
        || body.displayName.trim().length > 120) return json({ error: "invalid_request" }, 400)
      const { data: lookup, error: lookupError } = await ctx.supabaseAdmin.auth.admin.getUserById(body.userId)
      if (lookupError || !lookup.user?.email_confirmed_at) {
        return json({ error: "email_confirmation_required" }, 409)
      }
      const { data: provisioned, error: provisionError } = await ctx.supabase.rpc("provision_staging_user", {
        p_user_id: body.userId,
        p_institution_id: body.institutionId,
        p_branch_id: body.branchId ?? null,
        p_role: body.role,
        p_display_name: body.displayName.trim(),
      })
      if (provisionError || !provisioned?.loginId) {
        return json({ error: "account_not_authorized_or_provisioning_failed" }, 403)
      }
      return json({ status: "created", loginId: provisioned.loginId })
    }

    if (action === "reset-password") {
      if (!uuid(body.institutionId) || !uuid(body.userId)) return json({ error: "invalid_request" }, 400)
      const { data: allowed, error: permissionError } = await ctx.supabase.rpc("can_reset_staging_user_password", {
        p_institution_id: body.institutionId,
        p_target_user_id: body.userId,
      })
      if (permissionError || allowed !== true) return json({ error: "password_reset_not_authorized" }, 403)
      const password = temporaryPassword()
      const { data: target, error: targetError } = await ctx.supabaseAdmin.auth.admin.getUserById(body.userId)
      if (targetError || !target.user) return json({ error: "password_reset_failed" }, 502)
      const { error: resetError } = await ctx.supabaseAdmin.auth.admin.updateUserById(body.userId, {
        password,
        app_metadata: { ...target.user.app_metadata, must_change_password: true },
      })
      if (resetError) return json({ error: "password_reset_failed" }, 502)
      return json({ status: "reset", temporaryPassword: password, mustChangePassword: true })
    }

    return json({ error: "invalid_action" }, 400)
  }),
}
