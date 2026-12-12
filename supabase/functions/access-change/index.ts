import "@supabase/functions-js/edge-runtime.d.ts"
import { withSupabase } from "@supabase/server"

const isUuid = (value: unknown): value is string => typeof value === "string" && /^[0-9a-f-]{36}$/i.test(value)
const isRole = (value: unknown): value is "admin" | "admissions" | "finance" | "mentor" =>
  typeof value === "string" && ["admin", "admissions", "finance", "mentor"].includes(value)

export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    if (req.method !== "POST") return Response.json({ error: "method_not_allowed" }, { status: 405 })
    let body: Record<string, unknown>
    try { body = await req.json() } catch { return Response.json({ error: "invalid_json" }, { status: 400 }) }

    if (body.action === "invitation-status") {
      if (!isUuid(body.invitationId)) return Response.json({ error: "invalid_request" }, { status: 400 })
      const { data, error } = await ctx.supabase.rpc("get_invitation_context", { p_invitation_id: body.invitationId })
      if (error || !data) return Response.json({ error: "invitation_not_found" }, { status: 404 })
      return Response.json(data, {
        headers: { "Cache-Control": "no-store" },
      })
    }

    // These reads deliberately use the caller-JWT client. PostgreSQL RLS, not
    // this presentation layer, decides which tenant rows may be returned.
    if (body.action === "list-invitations") {
      const { data, error } = await ctx.supabase.from("invitations")
        .select("id,institution_id,branch_id,target_email,requested_role,scope_type,status,expires_at,created_at")
        .order("created_at", { ascending: false }).limit(100)
      if (error) return Response.json({ error: "access_not_authorized" }, { status: 403 })
      return Response.json({ invitations: data ?? [] }, { headers: { "Cache-Control": "no-store" } })
    }
    if (body.action === "list-memberships") {
      const { data, error } = await ctx.supabase.from("institution_memberships")
        .select("id,institution_id,user_id,status,created_at")
        .order("created_at", { ascending: false }).limit(100)
      if (error) return Response.json({ error: "access_not_authorized" }, { status: 403 })
      return Response.json({ memberships: data ?? [] }, { headers: { "Cache-Control": "no-store" } })
    }
    if (body.action === "list-branches") {
      const { data, error } = await ctx.supabase.from("branches")
        .select("id,institution_id,display_name,status").order("display_name").limit(200)
      if (error) return Response.json({ error: "access_not_authorized" }, { status: 403 })
      return Response.json({ branches: data ?? [] }, { headers: { "Cache-Control": "no-store" } })
    }
    if (body.action === "list-access-requests") {
      const { data, error } = await ctx.supabase.from("access_change_requests")
        .select("id,institution_id,branch_id,membership_id,target_user_id,operation,requested_role,requested_scope_type,requested_branch_id,requested_by,status,created_at,decided_at,decision_reason_code")
        .order("created_at", { ascending: false }).limit(100)
      if (error) return Response.json({ error: "access_not_authorized" }, { status: 403 })
      return Response.json({ requests: data ?? [] }, { headers: { "Cache-Control": "no-store" } })
    }
    if (body.action === "list-audit") {
      const { data, error } = await ctx.supabase.from("audit_events")
        .select("id,institution_id,branch_id,actor_user_id,action,entity_type,entity_id,outcome,reason_code,occurred_at")
        .order("occurred_at", { ascending: false }).limit(100)
      if (error) return Response.json({ error: "access_not_authorized" }, { status: 403 })
      return Response.json({ events: data ?? [] }, { headers: { "Cache-Control": "no-store" } })
    }

    if (body.action === "revoke-invitation") {
      if (!isUuid(body.invitationId) || typeof body.reasonCode !== "string" || !/^[a-z0-9_]{1,64}$/.test(body.reasonCode)) {
        return Response.json({ error: "invalid_request" }, { status: 400 })
      }
      const { data, error } = await ctx.supabase.rpc("revoke_invitation", {
        p_invitation_id: body.invitationId, p_reason_code: body.reasonCode,
      })
      if (error) return Response.json({ error: "invitation_not_authorized" }, { status: 403 })
      return Response.json({ status: data }, { status: 200 })
    }

    if (body.action === "request") {
      if (!isUuid(body.requestId) || !isUuid(body.membershipId)
        || !["grant_role", "revoke_role", "suspend_membership", "revoke_membership", "reactivate_membership"].includes(String(body.operation))) {
        return Response.json({ error: "invalid_request" }, { status: 400 })
      }
      const role = body.role == null ? null : body.role
      const scopeType = body.scopeType == null ? null : body.scopeType
      const branchId = body.branchId == null ? null : body.branchId
      if ((role !== null && !isRole(role)) || (scopeType !== null && scopeType !== "institution" && scopeType !== "branch")
        || (branchId !== null && !isUuid(branchId))) return Response.json({ error: "invalid_request" }, { status: 400 })
      const { data, error } = await ctx.supabase.rpc("request_access_change", {
        p_request_id: body.requestId, p_membership_id: body.membershipId,
        p_operation: body.operation, p_role: role, p_scope_type: scopeType, p_branch_id: branchId,
      })
      if (error) return Response.json({ error: "access_change_not_authorized" }, { status: 403 })
      return Response.json({ requestId: data }, { status: 202 })
    }

    if (body.action === "decide") {
      if (!isUuid(body.requestId) || typeof body.approve !== "boolean"
        || typeof body.reasonCode !== "string" || !/^[a-z0-9_]{1,64}$/.test(body.reasonCode)) {
        return Response.json({ error: "invalid_request" }, { status: 400 })
      }
      const { data, error } = await ctx.supabase.rpc("decide_access_change", {
        p_request_id: body.requestId, p_approve: body.approve, p_reason_code: body.reasonCode,
      })
      if (error) return Response.json({ error: "access_change_not_authorized" }, { status: 403 })
      return Response.json({ status: data }, { status: 200 })
    }
    return Response.json({ error: "invalid_action" }, { status: 400 })
  }),
}
