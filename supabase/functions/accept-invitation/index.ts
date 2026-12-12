import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    if (req.method !== "POST") return Response.json({ error: "method_not_allowed" }, { status: 405 })
    let invitationId: unknown
    try { invitationId = (await req.json()).invitationId } catch { return Response.json({ error: "invalid_json" }, { status: 400 }) }
    if (typeof invitationId !== "string" || !/^[0-9a-f-]{36}$/i.test(invitationId)) return Response.json({ error: "invalid_request" }, { status: 400 })
    const { data, error } = await ctx.supabase.rpc("accept_invitation_by_identity", { p_invitation_id: invitationId })
    if (error) return Response.json({ error: "invitation_rejected" }, { status: 403 })
    // Lifecycle outcomes are returned as explicit business states so clients
    // can distinguish expired/revoked/replayed invitations from transport
    // failures. A non-success state never grants membership or role access.
    return Response.json(data, { status: 200, headers: { "Cache-Control": "no-store" } })
  }),
}
