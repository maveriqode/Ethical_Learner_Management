import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

const json = (body: unknown, status = 200) => Response.json(body, {
  status,
  headers: { "Cache-Control": "no-store", "Pragma": "no-cache" },
})

export default {
  fetch: withSupabase({ auth: "user" }, async (req) => {
    if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405)
    return json({
      error: "invitation_onboarding_disabled",
      message: "Use User Management to create a Login ID and temporary password.",
    }, 410)
  }),
}
