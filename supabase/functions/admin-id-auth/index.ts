import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

const json = (body: unknown, status = 200) =>
  Response.json(body, { status, headers: { "Cache-Control": "no-store" } })

export default {
  fetch: withSupabase({ auth: "none" }, async (req, ctx) => {
    if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405)

    let body: { loginId?: unknown; password?: unknown }
    try { body = await req.json() } catch { return json({ error: "invalid_request" }, 400) }

    const loginId = typeof body.loginId === "string" ? body.loginId.trim().toUpperCase() : ""
    const password = typeof body.password === "string" ? body.password : ""
    if (!/^EL-[A-F0-9]{12}$/.test(loginId) || password.length < 1 || password.length > 256) {
      return json({ error: "invalid_credentials" }, 401)
    }

    // The private resolver is executable only by this server-side service client.
    // Neither the login alias mapping nor the underlying email is returned.
    const { data: email, error: lookupError } = await ctx.supabaseAdmin.rpc(
      "resolve_login_email", { p_login_id: loginId },
    )
    if (lookupError || typeof email !== "string" || !email) {
      return json({ error: "invalid_credentials" }, 401)
    }

    const { data, error } = await ctx.supabaseAdmin.auth.signInWithPassword({ email, password })
    if (error || !data.session || !data.user) {
      return json({ error: "invalid_credentials" }, 401)
    }

    return json({
      session: {
        access_token: data.session.access_token,
        refresh_token: data.session.refresh_token,
      },
    })
  }),
}
