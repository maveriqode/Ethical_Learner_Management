import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

const json = (body: unknown, status = 200) => Response.json(body, { status })
const uuid = (value: unknown): value is string =>
  typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)
const codePattern = /^ELACT-[A-F0-9]{32}$/

function normalizeCode(value: unknown): string | null {
  if (typeof value !== "string") return null
  const code = value.trim().toUpperCase()
  return codePattern.test(code) ? code : null
}

async function hashCode(code: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(code))
  return Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, "0")).join("")
}

function newActivationCode(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(16))
  return "ELACT-" + Array.from(bytes, byte => byte.toString(16).padStart(2, "0")).join("").toUpperCase()
}

export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405)
    let body: Record<string, unknown>
    try { body = await req.json() } catch { return json({ error: "invalid_json" }, 400) }

    const action = body.action
    if (action === "create") {
      const { requestId, institutionId, email } = body
      if (!uuid(requestId) || !uuid(institutionId) || typeof email !== "string"
        || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim())) {
        return json({ error: "invalid_request" }, 400)
      }
      const activationCode = newActivationCode()
      const activationCodeHash = await hashCode(activationCode)
      const { data, error } = await ctx.supabase.rpc("create_initial_admin_activation", {
        p_request_id: requestId,
        p_institution_id: institutionId,
        p_target_email: email.trim().toLowerCase(),
        p_activation_code_hash: activationCodeHash,
      })
      if (error || !data?.activationId || !data?.expiresAt) {
        return json({ error: "activation_not_authorized" }, 403)
      }
      // The raw code is returned only once. The database stores only its hash.
      return json({
        activationId: data.activationId,
        activationCode,
        expiresAt: data.expiresAt,
      }, 201)
    }

    if (action === "context") {
      if (!uuid(body.activationId)) return json({ error: "invalid_request" }, 400)
      const { data, error } = await ctx.supabase.rpc("get_initial_admin_activation_context", {
        p_activation_id: body.activationId,
      })
      if (error || !data) return json({ error: "activation_unavailable" }, 403)
      return json(data)
    }

    if (action === "activate") {
      const activationCode = normalizeCode(body.activationCode)
      if (!uuid(body.activationId) || !activationCode) return json({ error: "invalid_request" }, 400)
      const activationCodeHash = await hashCode(activationCode)
      const { data, error } = await ctx.supabase.rpc("activate_initial_admin", {
        p_activation_id: body.activationId,
        p_activation_code_hash: activationCodeHash,
      })
      if (error || !data) return json({ error: "activation_rejected" }, 403)
      return json(data)
    }

    return json({ error: "invalid_action" }, 400)
  }),
}
