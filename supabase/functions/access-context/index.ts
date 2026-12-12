import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    if (req.method !== "GET") return Response.json({ error: "method_not_allowed" }, { status: 405 })
    const { data, error } = await ctx.supabase.rpc("get_current_access_context")
    if (error) return Response.json({ error: "access_context_unavailable" }, { status: 403 })
    return Response.json(data, { headers: { "Cache-Control": "no-store" } })
  }),
}
