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

    const configuredOrigin = Deno.env.get("APP_ORIGIN")
    let origin: URL | null = null
    try { origin = new URL(configuredOrigin ?? "") } catch { /* keep the generic response */ }
    if (origin && (origin.pathname !== "/" || origin.search || origin.hash
      || (origin.protocol !== "https:" && origin.hostname !== "localhost" && origin.hostname !== "127.0.0.1"))) {
      origin = null
    }

    const { data: email, error: lookupError } = await ctx.supabaseAdmin.rpc(
      "resolve_login_email", { p_login_id: loginId },
    )
    // Accounts provisioned without an email address use a reserved non-deliverable identity;
    // those users must ask their institution administrator to issue a temporary password.
    // Always return the same success shape for syntactically valid IDs. This
    // prevents account enumeration even if Auth email delivery is unavailable.
    if (origin && !lookupError && typeof email === "string" && email && !email.endsWith("@accounts.learner.invalid")) {
      const redirectTo = new URL("/reset-password", origin).toString()
      await ctx.supabaseAdmin.auth.resetPasswordForEmail(email, { redirectTo })
    }

    return response({ accepted: true })
  }),
}
