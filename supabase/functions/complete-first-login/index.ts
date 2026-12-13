import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

const STAGING_PROJECT = "nqautevgnztparltgcup"
const json = (body: unknown, status = 200) => Response.json(body, {
  status,
  headers: { "Cache-Control": "no-store", "Pragma": "no-cache" },
})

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
    if (typeof body.password !== "string" || body.password.length < 12 || body.password.length > 128) {
      return json({ error: "password_policy_failed" }, 400)
    }

    const userId = ctx.userClaims?.id
    if (typeof userId !== "string" || !/^[0-9a-f-]{36}$/i.test(userId)) {
      return json({ error: "authenticated_user_required" }, 401)
    }
    const { data: lookup, error: lookupError } = await ctx.supabaseAdmin.auth.admin.getUserById(userId)
    if (lookupError || !lookup.user || lookup.user.app_metadata?.must_change_password !== true) {
      return json({ error: "first_login_setup_not_required" }, 403)
    }

    const { error: passwordError } = await ctx.supabaseAdmin.auth.admin.updateUserById(userId, {
      password: body.password,
    })
    if (passwordError) return json({ error: "password_update_failed" }, 400)

    const { data: activated, error: activationError } = await ctx.supabaseAdmin.rpc(
      "complete_staging_user_first_login", { p_user_id: userId },
    )
    if (activationError || !activated?.loginId) {
      return json({ error: "account_activation_failed" }, 409)
    }

    const { error: metadataError } = await ctx.supabaseAdmin.auth.admin.updateUserById(userId, {
      app_metadata: { ...lookup.user.app_metadata, must_change_password: false },
    })
    if (metadataError) {
      return json({ error: "password_saved_activation_pending" }, 502)
    }

    return json({ status: "activated", loginId: activated.loginId })
  }),
}
