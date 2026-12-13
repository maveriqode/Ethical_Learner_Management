import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

const json = (body: unknown, status = 200) => Response.json(body, { status })
const uuid = (value: unknown): value is string => typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)

export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405)
    let body: Record<string, unknown>
    try { body = await req.json() } catch { return json({ error: "invalid_json" }, 400) }
    const { requestId, institutionId, branchId, email, role } = body
    if (!uuid(requestId) || !uuid(institutionId) || (branchId !== null && branchId !== undefined && !uuid(branchId))
      || typeof email !== "string" || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim())
      || !["admin", "admissions", "finance", "mentor", "student"].includes(String(role))) {
      return json({ error: "invalid_request" }, 400)
    }
    const { data: invitationId, error } = role === "admin"
      ? await ctx.supabase.rpc("request_initial_admin_invitation", {
          p_request_id: requestId, p_institution_id: institutionId, p_target_email: email,
        })
      : await ctx.supabase.rpc("request_invitation", {
          p_request_id: requestId, p_institution_id: institutionId,
          p_branch_id: branchId ?? null, p_target_email: email, p_role: role,
        })
    if (error || !uuid(invitationId)) return json({ error: "invitation_not_authorized" }, 403)
    const { data: currentInvitation, error: readError } = await ctx.supabaseAdmin
      .from("invitations").select("status").eq("id", invitationId).maybeSingle()
    if (readError || !currentInvitation) return json({ error: "invitation_unavailable" }, 409)
    if (currentInvitation.status !== "delivery_pending") {
      return json({ invitationId, status: currentInvitation.status }, currentInvitation.status === "sent" ? 200 : 409)
    }

    // This privileged Auth call is server-only; all authorization remains in the
    // caller-JWT RPC and transactional database checks, never request metadata.
    const configuredOrigin = Deno.env.get("APP_ORIGIN")
    let origin: URL
    try { origin = new URL(configuredOrigin ?? "") } catch { return json({ error: "server_not_configured" }, 503) }
    if (origin.pathname !== "/" || origin.search || origin.hash
      || (origin.protocol !== "https:" && origin.hostname !== "localhost" && origin.hostname !== "127.0.0.1")) {
      return json({ error: "server_not_configured" }, 503)
    }
    const redirectTo = new URL("/accept-invitation", origin)
    redirectTo.searchParams.set("invitation", invitationId)
    redirectTo.searchParams.set("setup", "1")
    const { data: invited, error: inviteError } = await ctx.supabaseAdmin.auth.admin.inviteUserByEmail(email.trim().toLowerCase(), { redirectTo: redirectTo.toString() })
    if (inviteError || !invited.user) {
      // Supabase returns a machine-readable email/user-exists error for an
      // already-confirmed identity. Do not enumerate Auth users. The database
      // does not trust this error classification: the recipient must later
      // authenticate and the acceptance RPC independently matches auth.uid()
      // to auth.users.email.
      if (["email_exists", "user_already_exists"].includes(inviteError?.code ?? "")) {
        return json({ invitationId, status: "existing_account_acceptance_required", emailSent: false }, 202)
      }
      await ctx.supabase.rpc(role === "admin" ? "record_initial_admin_invitation_delivery" : "record_invitation_delivery", {
        p_invitation_id: invitationId, p_target_user_id: null,
        p_delivery_error_code: "provider_unavailable",
      })
      return json({ error: "delivery_unavailable", invitationId }, 502)
    }
    const { data: deliveryState, error: deliveryError } = await ctx.supabase.rpc(role === "admin" ? "record_initial_admin_invitation_delivery" : "record_invitation_delivery", {
      p_invitation_id: invitationId, p_target_user_id: invited.user.id, p_delivery_error_code: null,
    })
    if (deliveryError) return json({ error: "delivery_recording_failed" }, 409)
    return json({ invitationId, status: deliveryState, emailSent: deliveryState === "sent" }, 202)
  }),
}
