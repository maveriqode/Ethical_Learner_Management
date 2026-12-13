import { getSupabaseClient } from "./supabase";

export type AppRole = "super_admin" | "admin" | "admissions" | "finance" | "mentor" | "student";
export type AccessContext = {
  userId: string | null;
  loginId?: string | null;
  platformRoles?: Array<{ role: AppRole; status: string; startsAt: string; endsAt: string | null }>;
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
  return getSupabaseClient().functions.invoke<AccessContext>("access-context", { method: "GET" });
}

export async function getMyMemberships() {
  const result = await getAccessContext();
  return { ...result, data: result.data?.memberships ?? null };
}

export async function getStaffInvitationStatus(invitationId: string) {
  return getSupabaseClient().functions.invoke<{ invitationId: string; status: string; expiresAt: string; institutionName: string; role: AppRole; scope: string; branchName: string | null }>("access-change", {
    body: { action: "invitation-status", invitationId },
  });
}

export async function requestStaffInvitation(input: {
  requestId: string; institutionId: string; branchId?: string | null; email: string;
  role: Extract<AppRole, "admissions" | "finance" | "mentor" | "student">;
}) {
  return getSupabaseClient().functions.invoke<{ invitationId: string; status: string; emailSent?: boolean }>("provision-invitation", {
    body: { ...input, branchId: input.branchId ?? null },
  });
}

export async function acceptStaffInvitation(invitationId: string) {
  return getSupabaseClient().functions.invoke<{ status: "accepted" | "already_used" | "revoked" | "expired" | "rejected" | "already_member" }>(
    "accept-invitation", { body: { invitationId } },
  );
}

export async function revokeStaffInvitation(invitationId: string, reasonCode: string) {
  return getSupabaseClient().functions.invoke<{ status: "revoked" }>("access-change", {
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
  return getSupabaseClient().functions.invoke<{ requestId: string }>("access-change", { body: input });
}

export async function decideAccessChange(input: { action: "decide"; requestId: string; approve: boolean; reasonCode: string }) {
  return getSupabaseClient().functions.invoke<{ status: "applied" | "rejected" }>("access-change", { body: input });
}
