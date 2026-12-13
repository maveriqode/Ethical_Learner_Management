import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

const json = (body: unknown, status = 200) => Response.json(body, { status })
const uuid = (value: unknown): value is string =>
  typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)
const codePattern = /^ELACT-[A-F0-9]{32}$/

async function hashCode(code: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(code))
  return Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, "0")).join("")
}

export default {
  fetch: withSupabase({ auth: "none" }, async (req, ctx) => {
    if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405)
    let body: Record<string, unknown>
    try { body = await req.json() } catch { return json({ error: "invalid_json" }, 400) }

    const { activationId, email, activationCode } = body
    if (!uuid(activationId) || typeof email !== "string" || email.length > 254
      || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim())
      || typeof activationCode !== "string" || !codePattern.test(activationCode.trim().toUpperCase())) {
      return json({ error: "activation_unavailable" }, 400)
    }

    const normalizedEmail = email.trim().toLowerCase()
    const normalizedCode = activationCode.trim().toUpperCase()
    const activationCodeHash = await hashCode(normalizedCode)

    // This service-role-only RPC validates the code, enforces expiry, limits
    // attempts, and rate-limits OTP sends before Auth is allowed to send mail.
    const { data: gate, error: gateError } = await ctx.supabaseAdmin.rpc("prepare_initial_admin_activation", {
      p_activation_id: activationId,
      p_target_email: normalizedEmail,
      p_activation_code_hash: activationCodeHash,
    })
    if (gateError || !gate || typeof gate.needsPasswordSetup !== "boolean") {
      return json({ error: "activation_unavailable" }, 400)
    }

    // Public signup remains disabled. A trusted admin creates the pending Auth
    // identity only after the activation code passes; it receives no access role.
    if (gate.needsPasswordSetup) {
      const { error: createError } = await ctx.supabaseAdmin.auth.admin.createUser({
        email: normalizedEmail,
        email_confirm: false,
      })
      if (createError && !["email_exists", "user_already_exists"].includes(createError.code ?? "")) {
        return json({ error: "otp_delivery_unavailable" }, 503)
      }
    }

    const { error: otpError } = await ctx.supabaseAdmin.auth.signInWithOtp({
      email: normalizedEmail,
      options: { shouldCreateUser: false },
    })
    if (otpError) return json({ error: "otp_delivery_unavailable" }, 503)

    return json({ status: "otp_sent" }, 202)
  }),
}
