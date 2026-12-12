import { supabase } from "./supabase";

export type AppRole = "super_admin" | "admin" | "admissions" | "finance" | "mentor" | "student";
export type AccessContext = {
  userId: string | null;
  memberships: Array<{
    institutionId: string;
    membershipId: string;
    membershipStatus: "invited" | "active" | "suspended" | "revoked";
    roles: Array<{ role: AppRole; scope: "platform" | "institution" | "branch"; branchId: string | null; status: string; startsAt: string; endsAt: string | null }>;
    branches: Array<{ branchId: string; status: string }>;
  }>;
};

/** UI context only. PostgreSQL RLS and trusted RPCs remain the authorization boundary. */
export async function getAccessContext() {
  return supabase.functions.invoke<AccessContext>("access-context", { method: "GET" });
}

export async function getMyMemberships() {
  const result = await getAccessContext();
  return { ...result, data: result.data?.memberships ?? null };
}

export async function getStaffInvitationStatus(invitationId: string) {
  return supabase.functions.invoke<{ invitationId: string; status: string; expiresAt: string }>("access-change", {
    body: { action: "invitation-status", invitationId },
  });
}

export async function requestStaffInvitation(input: {
  requestId: string; institutionId: string; branchId?: string | null; email: string;
  role: Extract<AppRole, "admissions" | "finance" | "mentor">;
}) {
  return supabase.functions.invoke<{ invitationId: string; status: string }>("provision-invitation", {
    body: { ...input, branchId: input.branchId ?? null },
  });
}

export async function acceptStaffInvitation(invitationId: string) {
  return supabase.functions.invoke<{ status: "accepted" | "already_used" | "revoked" | "expired" | "rejected" }>(
    "accept-invitation", { body: { invitationId } },
  );
}

export async function revokeStaffInvitation(invitationId: string, reasonCode: string) {
  return supabase.functions.invoke<{ status: "revoked" }>("access-change", {
    body: { action: "revoke-invitation", invitationId, reasonCode },
  });
}

export type AccessChangeRequest = {
  action: "request"; requestId: string; membershipId: string;
  operation: "grant_role" | "revoke_role" | "suspend_membership" | "revoke_membership" | "reactivate_membership";
  role?: Extract<AppRole, "admin" | "admissions" | "finance" | "mentor"> | null;
  scopeType?: "institution" | "branch" | null; branchId?: string | null;
};

export async function requestAccessChange(input: AccessChangeRequest) {
  return supabase.functions.invoke<{ requestId: string }>("access-change", { body: input });
}

export async function decideAccessChange(input: { action: "decide"; requestId: string; approve: boolean; reasonCode: string }) {
  return supabase.functions.invoke<{ status: "applied" | "rejected" }>("access-change", { body: input });
}
