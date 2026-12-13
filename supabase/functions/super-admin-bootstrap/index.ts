import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

const json = (body: unknown, status = 200) =>
  Response.json(body, { status, headers: { "Cache-Control": "no-store" } })

export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405)

    const { data: { user }, error: userError } = await ctx.supabase.auth.getUser()
    if (userError || !user || !user.email_confirmed_at) {
      return json({ error: "authenticated_user_required" }, 401)
    }

    let body: { action?: unknown }
    try {
      body = await req.json()
    } catch {
      return json({ error: "invalid_json" }, 400)
    }

    const action = body?.action
    if (action !== "request" && action !== "approve" && action !== "status") {
      return json({ error: "invalid_action" }, 400)
    }

    const { error: contextError } = await ctx.supabase.rpc("get_current_access_context")
    if (contextError) return json({ error: "caller_context_unavailable" }, 403)

    const { data, error } = await ctx.supabaseAdmin.rpc(
      "super_admin_bootstrap_transition",
      { p_actor: user.id, p_action: action },
    )

    if (error) {
      const code = error.code === "42501" ? 403
        : error.code === "P0002" ? 409
        : error.code === "23505" ? 409
        : 400
      return json({ error: "bootstrap_transition_rejected", code: error.code }, code)
    }

    return json(data ?? { status: "unknown" })
  }),
}
