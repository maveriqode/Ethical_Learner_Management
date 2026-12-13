import { getSupabaseClient } from "./supabase";

export type InvitationRow = { id:string; institution_id:string; branch_id:string|null; target_email:string; requested_role:string; scope_type:string; status:string; expires_at:string; created_at:string };
export type MembershipRow = { id:string; institution_id:string; user_id:string; status:string; created_at:string };
export type BranchRow = { id:string; institution_id:string; display_name:string; status:string };
export type AccessRequestRow = { id:string; institution_id:string; branch_id:string|null; membership_id:string; target_user_id:string; operation:string; requested_role:string|null; requested_scope_type:string|null; requested_branch_id:string|null; requested_by:string; status:string; created_at:string; decided_at:string|null; decision_reason_code:string|null };
export type AuditRow = { id:string; institution_id:string|null; branch_id:string|null; actor_user_id:string|null; action:string; entity_type:string; entity_id:string|null; outcome:string; reason_code:string|null; occurred_at:string };

async function list<T extends object>(action:string,key:string):Promise<T[]> {
  const {data,error}=await getSupabaseClient().functions.invoke<Record<string,T[]>>("access-change",{body:{action}});
  if(error||!data)throw new Error("This data is unavailable for your current permissions.");
  return data[key]??[];
}
export const listInvitations=()=>list<InvitationRow>("list-invitations","invitations");
export const listMemberships=()=>list<MembershipRow>("list-memberships","memberships");
export const listBranches=()=>list<BranchRow>("list-branches","branches");
export const listAccessRequests=()=>list<AccessRequestRow>("list-access-requests","requests");
export const listAuditEvents=()=>list<AuditRow>("list-audit","events");
