import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

export default {
  fetch: withSupabase({ auth: "user" }, async (req) => {
    if (req.method !== "POST") {
      return Response.json({ error: "method_not_allowed" }, { status: 405 })
    }
    return Response.json({
      error: "invitation_onboarding_disabled",
      message: "Staff accounts are created directly by institution administrators. Sign in with the Login ID and temporary password provided by your institution.",
    }, {
      status: 410,
      headers: { "Cache-Control": "no-store", "Pragma": "no-cache" },
    })
  }),
}
