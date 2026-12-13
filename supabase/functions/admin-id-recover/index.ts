import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

const response = (body: unknown, status = 200) =>
  Response.json(body, { status, headers: { "Cache-Control": "no-store" } })

export default {
  fetch: withSupabase({ auth: "none" }, async (req, ctx) => {
    if (req.method !== "POST") return response({ error: "method_not_allowed" }, 405)
    let body: { loginId?: unknown }
    try { body = await req.json() } catch { return response({ error: "invalid_request" }, 400) }

    const loginId = typeof body.loginId === "string" ? body.loginId.trim().toUpperCase() : ""
    if (!/^EL-[A-F0-9]{12}$/.test(loginId)) return response({ error: "invalid_request" }, 400)

    const { data: email, error: lookupError } = await ctx.supabaseAdmin.rpc(
      "resolve_login_email", { p_login_id: loginId },
    )
    // Do not disclose whether the ID exists or reveal its recovery address.
    if (!lookupError && typeof email === "string" && email) {
      const configuredOrigin = Deno.env.get("APP_ORIGIN")
      let origin: URL
      try { origin = new URL(configuredOrigin ?? "") } catch { return response({ error: "recovery_unavailable" }, 503) }
      if (origin.pathname !== "/" || origin.search || origin.hash
        || (origin.protocol !== "https:" && origin.hostname !== "localhost" && origin.hostname !== "127.0.0.1")) {
        return response({ error: "recovery_unavailable" }, 503)
      }
      const redirectTo = new URL("/reset-password", origin).toString()
      const { error } = await ctx.supabaseAdmin.auth.resetPasswordForEmail(email, { redirectTo })
      if (error) return response({ error: "recovery_unavailable" }, 503)
    }

    return response({ accepted: true })
  }),
}
