import { getSupabaseClient } from "./supabase";

export type AdmissionStatus = "new" | "contacted" | "qualified" | "converted" | "closed";
export type ApplicationStatus = "draft" | "submitted" | "under_review" | "approved" | "rejected" | "withdrawn" | "converted";
export type AttendanceStatus = "present" | "absent" | "late" | "excused";

export type AdmissionEnquiry = {
  id: string; institution_id: string; branch_id: string; full_name: string;
  email: string | null; phone: string | null; course_interest: string | null;
  source: string; status: AdmissionStatus; notes: string | null; created_at: string;
};
export type AdmissionApplication = {
  id: string; institution_id: string; branch_id: string; enquiry_id: string | null;
  applicant_name: string; applicant_email: string | null; applicant_phone: string | null;
  course_id: string | null; status: ApplicationStatus; submitted_at: string | null; created_at: string; converted_student_profile_id: string | null; converted_at: string | null;
};
export type Course = {
  id: string; institution_id: string; branch_id: string; code: string; name: string;
  description: string | null; duration_days: number | null; status: "draft" | "active" | "archived";
};
export type AttendanceSession = {
  id: string; institution_id: string; branch_id: string; batch_id: string;
  session_date: string; starts_at: string; ends_at: string; status: "open" | "locked" | "cancelled";
};
export type AttendanceRecord = {
  id: string; student_profile_id: string; session_id: string;
  status: AttendanceStatus; marked_at: string; note: string | null;
};

async function checked<T>(query: PromiseLike<{ data: T | null; error: { message: string } | null }>): Promise<T> {
  const { data, error } = await query;
  if (error) throw new Error(error.message);
  if (data === null) throw new Error("The requested academic record was not returned.");
  return data;
}

export async function listAdmissionEnquiries(institutionId: string, branchId: string): Promise<AdmissionEnquiry[]> {
  return checked(getSupabaseClient().from("admission_enquiries").select("*")
    .eq("institution_id", institutionId).eq("branch_id", branchId).order("created_at", { ascending: false }));
}

export async function createAdmissionEnquiry(input: {
  institutionId: string; branchId: string; fullName: string; email?: string | null;
  phone?: string | null; courseInterest?: string | null; source?: string; notes?: string | null;
  actorUserId: string;
}): Promise<AdmissionEnquiry> {
  return checked(getSupabaseClient().from("admission_enquiries").insert({
    institution_id: input.institutionId, branch_id: input.branchId,
    full_name: input.fullName.trim(), email: input.email?.trim().toLowerCase() || null,
    phone: input.phone?.trim() || null, course_interest: input.courseInterest?.trim() || null,
    source: input.source ?? "manual", notes: input.notes?.trim() || null, created_by: input.actorUserId,
  }).select("*").single());
}

export async function updateAdmissionEnquiryStatus(id: string, status: AdmissionStatus): Promise<AdmissionEnquiry> {
  return checked(getSupabaseClient().from("admission_enquiries").update({ status, updated_at: new Date().toISOString() })
    .eq("id", id).select("*").single());
}

export async function listAdmissionApplications(institutionId: string, branchId: string): Promise<AdmissionApplication[]> {
  return checked(getSupabaseClient().from("admission_applications").select("*")
    .eq("institution_id", institutionId).eq("branch_id", branchId).order("created_at", { ascending: false }));
}

export async function listCourses(institutionId: string, branchId: string): Promise<Course[]> {
  return checked(getSupabaseClient().from("courses").select("*")
    .eq("institution_id", institutionId).eq("branch_id", branchId).order("name"));
}

export async function createCourse(input: {
  institutionId: string; branchId: string; code: string; name: string;
  description?: string | null; durationDays?: number | null; actorUserId: string;
}): Promise<Course> {
  return checked(getSupabaseClient().from("courses").insert({
    institution_id: input.institutionId, branch_id: input.branchId, code: input.code.trim(),
    name: input.name.trim(), description: input.description?.trim() || null,
    duration_days: input.durationDays ?? null, created_by: input.actorUserId,
  }).select("*").single());
}

export async function listAttendanceSessions(institutionId: string, branchId: string, batchId: string): Promise<AttendanceSession[]> {
  return checked(getSupabaseClient().from("attendance_sessions").select("*")
    .eq("institution_id", institutionId).eq("branch_id", branchId).eq("batch_id", batchId)
    .order("session_date", { ascending: false }));
}

export async function listAttendanceRecords(sessionId: string): Promise<AttendanceRecord[]> {
  return checked(getSupabaseClient().from("attendance_records").select("*").eq("session_id", sessionId).order("marked_at"));
}
