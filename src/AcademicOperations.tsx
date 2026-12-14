import { useEffect, useMemo, useState, type FormEvent } from "react";
import { Activity, BookOpen, ClipboardCheck, FilePlus2, GraduationCap, LoaderCircle, Plus, RefreshCw, Users } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import type { AccessContext } from "./lib/tenant-security";
import { createAdmissionEnquiry, createCourse, listAdmissionEnquiries, listAdmissionApplications, listCourses, updateAdmissionEnquiryStatus, type AdmissionEnquiry, type AdmissionApplication, type Course } from "./lib/academic-operations";
import { getSupabaseClient } from "./lib/supabase";

type ModuleName = "Admissions" | "Learners" | "Courses & batches" | "Mentors & staff" | "Attendance";
type Props = { module: ModuleName; user: User; access: AccessContext | null; onBack: () => void };

export default function AcademicOperations({ module, user, access, onBack }: Props) {
  const scopes = useMemo(() => (access?.memberships ?? []).filter(m => m.membershipStatus === "active")
    .flatMap(m => m.branches.filter(b => b.status === "active" && m.roles.some(r => r.status === "active" && (r.scope === "institution" || (r.scope === "branch" && r.branchId === b.branchId)))).map(b => ({ institutionId: m.institutionId, branchId: b.branchId })))
    .filter((scope, index, all) => all.findIndex(x => x.institutionId === scope.institutionId && x.branchId === scope.branchId) === index), [access]);
  const [scopeKey, setScopeKey] = useState("");
  const scope = scopes.find(s => `${s.institutionId}:${s.branchId}` === scopeKey) ?? scopes[0];
  const [enquiries, setEnquiries] = useState<AdmissionEnquiry[]>([]);
  const [applications, setApplications] = useState<AdmissionApplication[]>([]);
  const [courses, setCourses] = useState<Course[]>([]);
  const [batches,setBatches]=useState<Array<{id:string;code:string;display_name:string;status:string}>>([]);
  const [schedules,setSchedules]=useState<Array<{id:string;batch_id:string;starts_at:string;ends_at:string;status:string;location:string|null}>>([]);
  const [showScheduleForm,setShowScheduleForm]=useState(false);
  const [scheduleBatchId,setScheduleBatchId]=useState("");
  const [scheduleStart,setScheduleStart]=useState("");
  const [scheduleEnd,setScheduleEnd]=useState("");
  const [scheduleLocation,setScheduleLocation]=useState("");
  const [learners, setLearners] = useState<Array<{id:string;display_name:string;status:string;branch_id:string}>>([]);
  const [learnerEnrollments,setLearnerEnrollments]=useState<Array<{id:string;student_profile_id:string;batch_id:string;status:string;starts_at:string;ends_at:string|null}>>([]);
  const [learnerContacts,setLearnerContacts]=useState<Array<{student_profile_id:string;full_name:string;phone:string|null;email:string|null;is_primary:boolean}>>([]);
  const [mentors, setMentors] = useState<Array<{id:string;display_name:string;status:string;branch_id:string;mentor_user_id:string}>>([]);
  const [mentorAssignments,setMentorAssignments] = useState<Array<{id:string;batch_id:string;mentor_user_id:string;status:string;starts_at:string}>>([]);
  const [assignmentBatchId,setAssignmentBatchId] = useState("");
  const [assignmentMentorId,setAssignmentMentorId] = useState("");
  const [showAssignmentForm,setShowAssignmentForm] = useState(false);
  const [attendanceMode,setAttendanceMode]=useState<"session"|"mark">("session");
  const [showAttendanceForm,setShowAttendanceForm]=useState(false);
  const [attendanceBatchId,setAttendanceBatchId]=useState("");
  const [attendanceDate,setAttendanceDate]=useState("");
  const [attendanceStart,setAttendanceStart]=useState("");
  const [attendanceEnd,setAttendanceEnd]=useState("");
  const [attendanceSessionId,setAttendanceSessionId]=useState("");
  const [attendanceRoster,setAttendanceRoster]=useState<Array<{student_profile_id:string;display_name:string;status:"unmarked"|"present"|"absent"|"late"|"excused";note:string}>>([]);
  const [attendanceRecords,setAttendanceRecords]=useState<Array<{id:string;session_id:string;student_profile_id:string;status:string;note:string|null;batch_id:string;session_date:string;display_name:string}>>([]);
  const [correctionRequests,setCorrectionRequests]=useState<Array<{id:string;attendance_record_id:string;student_profile_id:string;previous_status:string;requested_status:string;reason_code:string;status:string;requested_by:string;decision_reason_code:string|null}>>([]);
  const [showCorrectionForm,setShowCorrectionForm]=useState(false);
  const [correctionRecordId,setCorrectionRecordId]=useState("");
  const [correctionStatus,setCorrectionStatus]=useState<"present"|"absent"|"late"|"excused">("present");
  const [correctionNote,setCorrectionNote]=useState("");
  const [correctionReason,setCorrectionReason]=useState("data_entry_error");
  const [attendance, setAttendance] = useState<Array<{id:string;session_date:string;starts_at:string;ends_at:string;status:string;batch_id:string}>>([]);
  const [loading, setLoading] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [showForm, setShowForm] = useState(false);
  const [showBatchForm,setShowBatchForm]=useState(false);
  const [batchCode,setBatchCode]=useState("");
  const [batchName,setBatchName]=useState("");
  const [conversionBatchId,setConversionBatchId]=useState("");
  const [conversionStudentId,setConversionStudentId]=useState("");
  const [name, setName] = useState("");
  const [email, setEmail] = useState("");
  const [phone, setPhone] = useState("");
  const [courseName, setCourseName] = useState("");
  const [courseCode, setCourseCode] = useState("");

  async function reload() {
    if (!scope) return;
    setLoading(true); setError("");
    try {
      const db = getSupabaseClient();
      if (module === "Admissions") {
        const [e,a,b,studentRows]=await Promise.all([
          listAdmissionEnquiries(scope.institutionId,scope.branchId),
          listAdmissionApplications(scope.institutionId,scope.branchId),
          db.from("batches").select("id,code,display_name,status").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).eq("status","active").order("display_name"),
          db.from("student_profiles").select("id,display_name,status,branch_id").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).eq("status","active").order("display_name")
        ]);
        if(b.error)throw b.error;if(studentRows.error)throw studentRows.error;
        setEnquiries(e);setApplications(a);setBatches(b.data??[]);setLearners(studentRows.data??[]);
      } else if (module === "Courses & batches") {
        const [courseRows,batchRows,scheduleRows]=await Promise.all([
          listCourses(scope.institutionId,scope.branchId),
          db.from("batches").select("id,code,display_name,status").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("display_name"),
          db.from("batch_schedules").select("id,batch_id,starts_at,ends_at,status,location").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("starts_at",{ascending:false}).limit(100)
        ]);
        if(batchRows.error)throw batchRows.error;if(scheduleRows.error)throw scheduleRows.error;setCourses(courseRows);setBatches(batchRows.data??[]);setSchedules(scheduleRows.data??[]);
      } else if (module === "Learners") {
        const {data,error:queryError}=await db.from("student_profiles").select("id,display_name,status,branch_id").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("display_name");
        if(queryError) throw queryError;
        const profileRows=data??[];
        const learnerIds=profileRows.map(row=>row.id);
        const [enrollmentRows,batchRows,contactRows]=await Promise.all([
          learnerIds.length?db.from("enrollments").select("id,student_profile_id,batch_id,status,starts_at,ends_at").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).in("student_profile_id",learnerIds).order("starts_at",{ascending:false}):Promise.resolve({data:[],error:null}),
          db.from("batches").select("id,code,display_name,status").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("display_name"),
          learnerIds.length?db.from("learner_contacts").select("student_profile_id,full_name,phone,email,is_primary").eq("institution_id",scope.institutionId).in("student_profile_id",learnerIds).eq("is_primary",true):Promise.resolve({data:[],error:null})
        ]);
        if(enrollmentRows.error)throw enrollmentRows.error;if(batchRows.error)throw batchRows.error;if(contactRows.error)throw contactRows.error;
        setLearners(profileRows);setLearnerEnrollments(enrollmentRows.data??[]);setBatches(batchRows.data??[]);setLearnerContacts(contactRows.data??[]);
      } else if (module === "Mentors & staff") {
        // The canonical source of mentor eligibility is the active, branch-scoped
        // role assignment created by account provisioning. mentor_profiles is an
        // optional directory extension and may not exist for directly provisioned users.
        const [mentorRoleResult,assignmentResult]=await Promise.all([
          db.from("role_assignments").select("user_id,branch_id,status,starts_at,ends_at")
            .eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId)
            .eq("role","mentor").eq("scope_type","branch").eq("status","active"),
          db.from("mentor_assignments").select("id,batch_id,mentor_user_id,status,starts_at").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("starts_at",{ascending:false})
        ]);
        if(mentorRoleResult.error) throw mentorRoleResult.error;if(assignmentResult.error) throw assignmentResult.error;
        const now=Date.now();
        const eligibleMentorRoles=(mentorRoleResult.data??[]).filter(row =>
          Date.parse(row.starts_at)<=now && (!row.ends_at || Date.parse(row.ends_at)>now));
        const mentorUserIds=[...new Set(eligibleMentorRoles.map(row=>row.user_id))];
        const profileResult=mentorUserIds.length
          ? await db.from("user_profiles").select("user_id,display_name").in("user_id",mentorUserIds)
          : {data:[],error:null};
        if(profileResult.error) throw profileResult.error;
        const mentorNames=new Map((profileResult.data??[]).map(row=>[row.user_id,row.display_name]));
        setMentors(eligibleMentorRoles.map(row=>({
          id:row.user_id,
          mentor_user_id:row.user_id,
          display_name:mentorNames.get(row.user_id)??"Mentor account",
          status:row.status,
          branch_id:row.branch_id??scope.branchId
        })).sort((a,b)=>a.display_name.localeCompare(b.display_name)));
        setMentorAssignments(assignmentResult.data??[]);
      } else if (module === "Attendance") {
        const [sessionRows,recordRows,correctionRows,batchRows]=await Promise.all([
          db.from("attendance_sessions").select("id,session_date,starts_at,ends_at,status,batch_id").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("session_date",{ascending:false}).limit(100),
          db.from("attendance_records").select("id,session_id,student_profile_id,status,note,batch_id").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).limit(500),
          db.from("attendance_correction_requests").select("id,attendance_record_id,student_profile_id,previous_status,requested_status,reason_code,status,requested_by,decision_reason_code").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("requested_at",{ascending:false}).limit(100),
          db.from("batches").select("id,code,display_name,status").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).eq("status","active").order("display_name")
        ]);
        if(sessionRows.error)throw sessionRows.error;if(recordRows.error)throw recordRows.error;if(correctionRows.error)throw correctionRows.error;if(batchRows.error)throw batchRows.error;
        const ids=[...new Set((recordRows.data??[]).map(x=>x.student_profile_id))];
        const profileRows=ids.length?await db.from("student_profiles").select("id,display_name").in("id",ids):{data:[],error:null};
        if(profileRows.error)throw profileRows.error;
        const sessionMap=new Map((sessionRows.data??[]).map(x=>[x.id,x]));
        const profileMap=new Map((profileRows.data??[]).map(x=>[x.id,x.display_name]));
        setAttendance(sessionRows.data??[]);setBatches(batchRows.data??[]);
        setAttendanceRecords((recordRows.data??[]).map(x=>({id:x.id,session_id:x.session_id,student_profile_id:x.student_profile_id,status:x.status,note:x.note,batch_id:x.batch_id,session_date:sessionMap.get(x.session_id)?.session_date??"",display_name:profileMap.get(x.student_profile_id)??x.student_profile_id.slice(0,8)})));
        setCorrectionRequests(correctionRows.data??[]);
      }
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Academic records could not be loaded. Check your institution access and database migration.");
    } finally { setLoading(false); }
  }

  useEffect(() => { if(scope) void reload(); }, [scope?.institutionId, scope?.branchId, module]);

  async function submit(e: FormEvent) {
    e.preventDefault(); if(!scope) return; setSaving(true); setError(""); setNotice("");
    try {
      if(module === "Admissions") {
        await createAdmissionEnquiry({institutionId:scope.institutionId,branchId:scope.branchId,fullName:name,email,phone,actorUserId:user.id});
        setNotice("Enquiry saved."); setName(""); setEmail(""); setPhone("");
      } else if(module === "Courses & batches" && showBatchForm) {
        const {error:rpcError}=await getSupabaseClient().rpc("create_academic_batch",{p_institution_id:scope.institutionId,p_branch_id:scope.branchId,p_code:batchCode,p_display_name:batchName});
        if(rpcError)throw rpcError;setNotice("Batch created.");setBatchCode("");setBatchName("");
      } else if(module === "Courses & batches" && showScheduleForm) {
        const {error:insertError}=await getSupabaseClient().from("batch_schedules").insert({
          institution_id:scope.institutionId,branch_id:scope.branchId,batch_id:scheduleBatchId,
          starts_at:new Date(scheduleStart).toISOString(),ends_at:new Date(scheduleEnd).toISOString(),
          location:scheduleLocation||null,created_by:user.id
        });
        if(insertError)throw insertError;setNotice("Batch schedule created.");setScheduleBatchId("");setScheduleStart("");setScheduleEnd("");setScheduleLocation("");
      } else if(module === "Courses & batches") {
        await createCourse({institutionId:scope.institutionId,branchId:scope.branchId,code:courseCode,name:courseName,actorUserId:user.id});
        setNotice("Course created."); setCourseCode(""); setCourseName("");
      }
      setShowForm(false);setShowBatchForm(false);setShowScheduleForm(false); await reload();
    } catch(cause) { setError(cause instanceof Error ? cause.message : "The record could not be saved."); }
    finally { setSaving(false); }
  }

  async function updateCourseStatus(id:string,status:"draft"|"active"|"archived"){
    setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("set_course_status",{p_course_id:id,p_status:status});
      if(rpcError)throw rpcError;
      setNotice("Course status updated and audit logged.");await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Course status could not be updated.");}
    finally{setSaving(false);}
  }

  async function updateBatchStatus(id:string,status:"draft"|"active"|"completed"|"cancelled"){
    setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("set_academic_batch_status",{p_batch_id:id,p_status:status});
      if(rpcError)throw rpcError;
      setNotice("Batch status updated and audit logged.");await reload();
    }catch(cause){const message=cause instanceof Error?cause.message:"";setError(message.includes("batch_has_active_enrollments")?"This batch still has active learner enrollments. Complete it instead of cancelling.":message.includes("invalid_batch_status_transition")?"That batch status transition is not allowed. Draft batches can be activated; active batches can be completed or cancelled.":"Batch status could not be updated.");}
    finally{setSaving(false);}
  }

  const hasScopedRole = (roles: string[]) => Boolean(scope && access?.memberships.some(m =>
    m.institutionId === scope.institutionId &&
    m.membershipStatus === "active" &&
    m.roles.some(r => roles.includes(r.role) && r.status === "active" &&
      (r.scope === "institution" || (r.scope === "branch" && r.branchId === scope.branchId)))
  ));
  const canManageAdmissions = hasScopedRole(["admin", "admissions"]);
  const canManageCourses = hasScopedRole(["admin"]);
  const canCreate = module === "Admissions" && canManageAdmissions || module === "Courses & batches" && canManageCourses;
  const canCreateBatch = module==="Courses & batches"&&canManageAdmissions;
  const canManageMentors = canManageCourses;
  const canCreateAttendanceSession = canManageAdmissions;
  const canMarkAttendance = hasScopedRole(["admin", "admissions", "mentor"]);
  async function loadAttendanceRoster(sessionId:string){
    if(!scope||!sessionId){setAttendanceRoster([]);return;}
    setError("");
    try{
      const session=attendance.find(x=>x.id===sessionId);if(!session)throw new Error("Selected attendance session was not found.");
      const db=getSupabaseClient();
      const {data:enrollmentRows,error:enrollmentError}=await db.from("enrollments").select("student_profile_id,starts_at,ends_at").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).eq("batch_id",session.batch_id).in("status",["active","completed"]);
      if(enrollmentError)throw enrollmentError;
      const sessionAt=new Date(session.starts_at).getTime();
      const ids=[...new Set((enrollmentRows??[]).filter(x=>new Date(x.starts_at).getTime()<=sessionAt&&(!x.ends_at||new Date(x.ends_at).getTime()>sessionAt)).map(x=>x.student_profile_id))];
      if(!ids.length){setAttendanceRoster([]);return;}
      const [profiles,existing]=await Promise.all([
        db.from("student_profiles").select("id,display_name").in("id",ids).order("display_name"),
        db.from("attendance_records").select("student_profile_id,status,note").eq("session_id",sessionId)
      ]);
      if(profiles.error)throw profiles.error;if(existing.error)throw existing.error;
      const current=new Map((existing.data??[]).map(x=>[x.student_profile_id,x]));
      setAttendanceRoster((profiles.data??[]).map(x=>({student_profile_id:x.id,display_name:x.display_name,status:(current.get(x.id)?.status??"unmarked") as "unmarked"|"present"|"absent"|"late"|"excused",note:current.get(x.id)?.note??""})));
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not load the active batch roster.");}
  }

  function updateRoster(studentId:string,patch:Partial<{status:"unmarked"|"present"|"absent"|"late"|"excused";note:string}>){
    setAttendanceRoster(rows=>rows.map(row=>row.student_profile_id===studentId?{...row,...patch}:row));
  }

  async function requestAttendanceCorrection(e:FormEvent){
    e.preventDefault();setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("request_attendance_correction",{
        p_attendance_record_id:correctionRecordId,p_requested_status:correctionStatus,
        p_requested_note:correctionNote||null,p_reason_code:correctionReason
      });
      if(rpcError)throw rpcError;
      setNotice("Attendance correction request recorded for independent review.");setShowCorrectionForm(false);setCorrectionRecordId("");setCorrectionNote("");await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not request attendance correction.");}
    finally{setSaving(false);}
  }

  async function reviewAttendanceCorrection(id:string,approve:boolean){
    setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("review_attendance_correction",{
        p_correction_request_id:id,p_approve:approve,
        p_decision_reason_code:approve?"approved_after_review":"rejected_after_review"
      });
      if(rpcError)throw rpcError;
      setNotice(approve?"Attendance correction approved and audited.":"Attendance correction rejected and audited.");await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Attendance correction review failed.");}
    finally{setSaving(false);}
  }

  async function submitAttendance(e:FormEvent){
    e.preventDefault();if(!scope)return;setSaving(true);setError("");setNotice("");
    try{
      const db=getSupabaseClient();
      if(attendanceMode==="session"){
        const {error:insertError}=await db.from("attendance_sessions").insert({
          institution_id:scope.institutionId,branch_id:scope.branchId,batch_id:attendanceBatchId,
          session_date:attendanceDate,starts_at:new Date(attendanceStart).toISOString(),
          ends_at:new Date(attendanceEnd).toISOString(),created_by:user.id,status:"open"
        });
        if(insertError)throw insertError;
        setNotice("Attendance session created.");setAttendanceBatchId("");setAttendanceDate("");setAttendanceStart("");setAttendanceEnd("");
      }else{
        const selected=attendance.find(x=>x.id===attendanceSessionId);
        if(!selected)throw new Error("Select an attendance session.");
        const records=attendanceRoster.filter(row=>row.status!=="unmarked").map(row=>({student_profile_id:row.student_profile_id,status:row.status,note:row.note||null}));
        if(!records.length)throw new Error("Mark at least one learner before saving the roster.");
        const {error:rpcError}=await db.rpc("bulk_mark_attendance",{p_session_id:selected.id,p_records:records});
        if(rpcError)throw rpcError;
        setNotice(records.length+" attendance records saved through the batch-scoped workflow.");setAttendanceRoster([]);
      }
      setShowAttendanceForm(false);await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Attendance action failed.");}
    finally{setSaving(false);}
  }

  async function lockAttendanceSession(id:string){
    try{
      const {error:queryError}=await getSupabaseClient().from("attendance_sessions").update({status:"locked",updated_at:new Date().toISOString()}).eq("id",id);
      if(queryError)throw queryError;setNotice("Attendance session locked.");await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not lock attendance session.");}
  }

  async function convertApplication(id:string){
    if(!conversionStudentId||!conversionBatchId){setError("Select an activated learner and an active batch before enrollment.");return;}
    setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("convert_approved_admission_application",{p_application_id:id,p_batch_id:conversionBatchId,p_student_profile_id:conversionStudentId});
      if(rpcError)throw rpcError;
      setNotice("Activated learner linked to the approved application and enrolled in the selected batch.");await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Enrollment requires an approved application and an active student account in this branch.");}
    finally{setSaving(false);}
  }

  async function createApplicationFromEnquiry(enquiryId:string){
    setSaving(true);setError("");setNotice("");
    try{
      const {data,error:rpcError}=await getSupabaseClient().rpc("create_admission_application_from_enquiry",{p_enquiry_id:enquiryId});
      if(rpcError)throw rpcError;
      const created=Boolean((data as {created?:boolean}|null)?.created);
      setNotice(created?"Application submitted successfully.":"An application already exists for this enquiry.");
      await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not create the admission application.");}
    finally{setSaving(false);}
  }

  async function reviewApplication(id:string,status:"under_review"|"approved"|"rejected"){
    setSaving(true);setError("");setNotice("");
    try{
      const patch:Record<string,string>={status};
      const {error:queryError}=await getSupabaseClient().from("admission_applications").update(patch).eq("id",id);
      if(queryError)throw queryError;setNotice("Application status updated.");await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Application review failed. Final decisions require an independent reviewer.");}
    finally{setSaving(false);}
  }

  async function changeEnquiryStatus(id:string,status:"new"|"contacted"|"qualified"|"converted"|"closed"){
    try{await updateAdmissionEnquiryStatus(id,status);setNotice("Admission enquiry status updated.");await reload();}
    catch(cause){setError(cause instanceof Error?cause.message:"Could not update enquiry status.");}
  }

  async function assignMentor(e:FormEvent){
    e.preventDefault();if(!scope)return;setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("assign_mentor_to_batch",{p_batch_id:assignmentBatchId,p_mentor_user_id:assignmentMentorId});
      if(rpcError)throw rpcError;
      setNotice("Mentor assigned to batch.");setAssignmentBatchId("");setAssignmentMentorId("");setShowAssignmentForm(false);await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Mentor assignment failed.");}
    finally{setSaving(false);}
  }

  async function endMentorAssignment(id:string){
    setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("end_mentor_batch_assignment",{p_assignment_id:id});
      if(rpcError)throw rpcError;
      setNotice("Mentor assignment ended.");await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not end mentor assignment.");}
    finally{setSaving(false);}
  }

  const titleIcon = module === "Admissions" ? FilePlus2 : module === "Learners" ? GraduationCap : module === "Courses & batches" ? BookOpen : module === "Mentors & staff" ? Users : ClipboardCheck;
  const Icon = titleIcon;
  return <section className="academic-page">
    <button className="academic-back" onClick={onBack}>← Back to overview</button>
    <div className="academic-heading"><div className="academic-icon"><Icon size={22}/></div><div><p className="eyebrow">ACADEMIC OPERATIONS</p><h1>{module}</h1><p>Live records are filtered by your verified institution and branch permissions.</p></div></div>
    <div className="academic-toolbar">
      <label>Institution branch<select value={scopeKey || (scope ? `${scope.institutionId}:${scope.branchId}` : "")} onChange={e=>{setScopeKey(e.target.value);setConversionStudentId("");setConversionBatchId("");}} disabled={!scopes.length}>
        {!scopes.length && <option value="">No active branch access</option>}
        {scopes.map(s=><option key={s.branchId} value={`${s.institutionId}:${s.branchId}`}>{s.institutionId.slice(0,8)} · {s.branchId.slice(0,8)}</option>)}
      </select></label>
      <div className="academic-actions"><button className="academic-secondary" onClick={()=>void reload()} disabled={loading}><RefreshCw size={15}/> Refresh</button>{canCreate&&<button className="academic-primary" onClick={()=>{setShowForm(v=>!v);setShowBatchForm(false);}} disabled={!scope}><Plus size={16}/> Add {module==="Admissions"?"enquiry":"course"}</button>}{canCreateBatch&&<><button className="academic-secondary" onClick={()=>{setShowBatchForm(v=>!v);setShowForm(false);setShowScheduleForm(false);}} disabled={!scope}><Plus size={16}/> Add batch</button><button className="academic-secondary" onClick={()=>{setShowScheduleForm(v=>!v);setShowForm(false);setShowBatchForm(false);}} disabled={!scope||!batches.length}><Plus size={16}/> Schedule batch</button></>}</div>
    </div>
    {error&&<div className="academic-alert academic-error" role="alert">{error}</div>}{notice&&<div className="academic-alert" role="status">{notice}</div>}
    {showBatchForm&&canCreateBatch&&<form className="academic-form" onSubmit={submit}><h2>New batch</h2><label>Batch code<input value={batchCode} onChange={e=>setBatchCode(e.target.value)} required maxLength={80}/></label><label>Batch name<input value={batchName} onChange={e=>setBatchName(e.target.value)} required maxLength={160}/></label><div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowBatchForm(false)}>Cancel</button><button className="academic-primary" disabled={saving}>{saving?<LoaderCircle className="spin" size={15}/>:<Plus size={15}/>} Create batch</button></div></form>}
    {showScheduleForm&&canCreateBatch&&<form className="academic-form" onSubmit={submit}><h2>Schedule a batch session</h2><label>Batch<select required value={scheduleBatchId} onChange={e=>setScheduleBatchId(e.target.value)}><option value="">Select batch</option>{batches.filter(b=>b.status==="active").map(b=><option key={b.id} value={b.id}>{b.code} · {b.display_name}</option>)}</select></label><label>Starts at<input type="datetime-local" required value={scheduleStart} onChange={e=>setScheduleStart(e.target.value)}/></label><label>Ends at<input type="datetime-local" required value={scheduleEnd} onChange={e=>setScheduleEnd(e.target.value)}/></label><label>Location<input value={scheduleLocation} onChange={e=>setScheduleLocation(e.target.value)} maxLength={240}/></label><div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowScheduleForm(false)}>Cancel</button><button className="academic-primary" disabled={saving}>{saving?<LoaderCircle className="spin" size={15}/>:<Plus size={15}/>} Schedule</button></div></form>}
    {showForm&&canCreate&&<form className="academic-form" onSubmit={submit}>
      <h2>{module==="Admissions"?"New admission enquiry":"New course"}</h2>
      {module==="Admissions"?<><label>Applicant name<input value={name} onChange={e=>setName(e.target.value)} required maxLength={160}/></label><label>Email<input type="email" value={email} onChange={e=>setEmail(e.target.value)} maxLength={254}/></label><label>Phone<input value={phone} onChange={e=>setPhone(e.target.value)} maxLength={24}/></label></>:<><label>Course code<input value={courseCode} onChange={e=>setCourseCode(e.target.value)} required maxLength={40}/></label><label>Course name<input value={courseName} onChange={e=>setCourseName(e.target.value)} required maxLength={160}/></label></>}
      <div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowForm(false)}>Cancel</button><button className="academic-primary" disabled={saving}>{saving?<LoaderCircle className="spin" size={15}/>:<Plus size={15}/>} Save record</button></div>
    </form>}
    {!scope?<div className="academic-empty"><Activity size={26}/><h2>No active branch assigned</h2><p>An institution administrator must assign your account to an active branch before records can be shown.</p></div>:loading?<div className="academic-empty"><LoaderCircle className="spin" size={24}/> Loading institution records…</div>:<div className="academic-card">
      {module==="Admissions"&&<><div className="academic-card-head"><div><h2>Enquiry pipeline</h2><p>{enquiries.length} enquiries · {applications.length} applications</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Applicant</th><th>Contact</th><th>Interest</th><th>Status</th><th>Created</th><th>Application</th></tr></thead><tbody>{enquiries.map(row=><tr key={row.id}><td>{row.full_name}</td><td>{row.email??row.phone??"—"}</td><td>{row.course_interest??"—"}</td><td>{canManageAdmissions?<select aria-label={"Status for "+row.full_name} value={row.status} onChange={e=>void changeEnquiryStatus(row.id,e.target.value as "new"|"contacted"|"qualified"|"converted"|"closed")}><option value="new">New</option><option value="contacted">Contacted</option><option value="qualified">Qualified</option><option value="converted">Converted</option><option value="closed">Closed</option></select>:<span className="academic-status">{row.status}</span>}</td><td>{new Date(row.created_at).toLocaleDateString("en-IN")}</td><td>{applications.find(app=>app.enquiry_id===row.id)?<span className="academic-status">Created</span>:<button className="academic-secondary" disabled={saving||row.status==="closed"} onClick={()=>void createApplicationFromEnquiry(row.id)}>Create application</button>}</td></tr>)}</tbody></table>{!enquiries.length&&<p className="academic-no-data">No admission enquiries in this branch yet.</p>}</div><h3 className="academic-subhead">Applications</h3><p className="academic-help">Final approval or rejection must be completed by a different authorized admin/admissions reviewer than the person who created the application.</p><div className="academic-inline-select-group"><label className="academic-inline-select">Activated learner<select value={conversionStudentId} onChange={e=>setConversionStudentId(e.target.value)}><option value="">Select active learner</option>{learners.filter(learner=>learner.status==="active").map(learner=><option key={learner.id} value={learner.id}>{learner.display_name}</option>)}</select></label><label className="academic-inline-select">Provisioning batch<select value={conversionBatchId} onChange={e=>setConversionBatchId(e.target.value)}><option value="">Select active batch</option>{batches.map(b=><option key={b.id} value={b.id}>{b.code} · {b.display_name}</option>)}</select></label></div>{!learners.some(learner=>learner.status==="active")&&<p className="academic-help">Create and activate the learner in User Management first. Activated learners in this branch will appear here.</p>}<div className="academic-table-wrap"><table><thead><tr><th>Applicant</th><th>Email</th><th>Status</th><th>Submitted</th><th>Provisioning</th></tr></thead><tbody>{applications.map(row=><tr key={row.id}><td>{row.applicant_name}</td><td>{row.applicant_email??"—"}</td><td>{canManageAdmissions&&["submitted","under_review"].includes(row.status)?<select aria-label={"Review "+row.applicant_name} value={row.status} disabled={saving} onChange={e=>void reviewApplication(row.id,e.target.value as "under_review"|"approved"|"rejected")}><option value="submitted">Submitted</option><option value="under_review">Under review</option><option value="approved">Approve</option><option value="rejected">Reject</option></select>:<span className="academic-status">{row.status}</span>}</td><td>{row.submitted_at?new Date(row.submitted_at).toLocaleDateString("en-IN"):"—"}</td><td>{row.converted_student_profile_id?<span className="academic-status">Enrolled</span>:row.status==="approved"&&canManageAdmissions?<button className="academic-primary" disabled={!conversionBatchId||!conversionStudentId||saving} onClick={()=>void convertApplication(row.id)}>Provision learner</button>: "—"}</td></tr>)}</tbody></table>{!applications.length&&<p className="academic-no-data">No applications have been submitted.</p>}</div></>}
      {module==="Courses & batches"&&<><div className="academic-card-head"><div><h2>Courses</h2><p>{courses.length} courses in this branch</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Code</th><th>Course</th><th>Duration</th><th>Status</th></tr></thead><tbody>{courses.map(row=><tr key={row.id}><td>{row.code}</td><td>{row.name}</td><td>{row.duration_days? `${row.duration_days} days`:"—"}</td><td>{canManageCourses?<select aria-label={"Course status "+row.name} value={row.status} disabled={saving||row.status==="archived"} onChange={e=>void updateCourseStatus(row.id,e.target.value as "draft"|"active"|"archived")}><option value="draft">Draft</option><option value="active">Active</option><option value="archived">Archived</option></select>:<span className="academic-status">{row.status}</span>}</td></tr>)}</tbody></table>{!courses.length&&<p className="academic-no-data">No courses created for this branch yet.</p>}</div><h3 className="academic-subhead">Batches</h3><div className="academic-table-wrap"><table><thead><tr><th>Code</th><th>Batch</th><th>Status</th></tr></thead><tbody>{batches.map(row=><tr key={row.id}><td>{row.code}</td><td>{row.display_name}</td><td>{canCreateBatch?<select aria-label={"Batch status "+row.display_name} value={row.status} disabled={saving||["completed","cancelled"].includes(row.status)} onChange={e=>void updateBatchStatus(row.id,e.target.value as "draft"|"active"|"completed"|"cancelled")}>{row.status==="draft"?<><option value="draft">Draft</option><option value="active">Activate</option><option value="cancelled">Cancel</option></>:<><option value="active">Active</option><option value="completed">Complete</option><option value="cancelled">Cancel</option></>}</select>:<span className="academic-status">{row.status}</span>}</td></tr>)}</tbody></table>{!batches.length&&<p className="academic-no-data">No batches created for this branch yet.</p>}</div><h3 className="academic-subhead">Batch schedule</h3><div className="academic-table-wrap"><table><thead><tr><th>Batch</th><th>Starts</th><th>Ends</th><th>Location</th><th>Status</th></tr></thead><tbody>{schedules.map(row=><tr key={row.id}><td>{row.batch_id.slice(0,8)}…</td><td>{new Date(row.starts_at).toLocaleString("en-IN")}</td><td>{new Date(row.ends_at).toLocaleString("en-IN")}</td><td>{row.location??"—"}</td><td><span className="academic-status">{row.status}</span></td></tr>)}</tbody></table>{!schedules.length&&<p className="academic-no-data">No batch sessions scheduled.</p>}</div></>}
      {module==="Learners"&&<><div className="academic-card-head"><div><h2>Learner directory</h2><p>{learners.length} learner profiles · primary contact and enrollment summary</p></div></div><p className="academic-help">Create and activate learner accounts in User Management. This directory shows branch-scoped learner profiles, primary contacts and batch enrollment.</p><div className="academic-table-wrap"><table><thead><tr><th>Learner</th><th>Primary contact</th><th>Batch</th><th>Enrollment</th><th>Profile status</th></tr></thead><tbody>{learners.map(row=>{const enrollment=learnerEnrollments.find(item=>item.student_profile_id===row.id&&item.status==="active")??learnerEnrollments.find(item=>item.student_profile_id===row.id);const contact=learnerContacts.find(item=>item.student_profile_id===row.id);const batch=batches.find(item=>item.id===enrollment?.batch_id);return <tr key={row.id}><td><strong>{row.display_name}</strong><small>{row.id.slice(0,8)}…</small></td><td>{contact?<>{contact.full_name}<small>{contact.phone??contact.email??"Contact on file"}</small></>:"—"}</td><td>{batch?batch.code+" · "+batch.display_name:"Not enrolled"}</td><td>{enrollment?<><span className="academic-status">{enrollment.status}</span><small>Since {new Date(enrollment.starts_at).toLocaleDateString("en-IN")}</small></>:"—"}</td><td><span className="academic-status">{row.status}</span></td></tr>;})}</tbody></table>{!learners.length&&<p className="academic-no-data">No learner profiles available in this branch.</p>}</div></>}
      {module==="Mentors & staff"&&<><div className="academic-card-head"><div><h2>Mentor directory</h2><p>{mentors.length} visible mentor profiles</p></div>{canManageMentors&&<button className="academic-primary" onClick={()=>setShowAssignmentForm(v=>!v)}><Plus size={15}/> Assign to batch</button>}</div>
      {showAssignmentForm&&canManageMentors&&<form className="academic-form" onSubmit={assignMentor}><h3>Assign active mentor</h3><label>Mentor<select required value={assignmentMentorId} onChange={e=>setAssignmentMentorId(e.target.value)}><option value="">Select mentor</option>{mentors.filter(m=>m.status==="active").map(m=><option key={m.mentor_user_id} value={m.mentor_user_id}>{m.display_name}</option>)}</select></label><label>Batch<select required value={assignmentBatchId} onChange={e=>setAssignmentBatchId(e.target.value)}><option value="">Select batch</option>{batches.filter(b=>b.status==="active").map(b=><option key={b.id} value={b.id}>{b.code} · {b.display_name}</option>)}</select></label><div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowAssignmentForm(false)}>Cancel</button><button className="academic-primary" disabled={saving}>{saving?<LoaderCircle className="spin" size={15}/>:<Plus size={15}/>} Assign mentor</button></div></form>}
      <div className="academic-subhead">Batch assignments</div><div className="academic-table-wrap"><table><thead><tr><th>Batch</th><th>Mentor user</th><th>Start</th><th>Status</th></tr></thead><tbody>{mentorAssignments.map(a=><tr key={a.id}><td>{a.batch_id.slice(0,8)}…</td><td>{a.mentor_user_id.slice(0,8)}…</td><td>{new Date(a.starts_at).toLocaleDateString("en-IN")}</td><td><span className="academic-status">{a.status}</span>{a.status==="active"&&canManageMentors&&<button className="academic-secondary" disabled={saving} onClick={()=>void endMentorAssignment(a.id)}>End assignment</button>}</td></tr>)}</tbody></table>{!mentorAssignments.length&&<p className="academic-no-data">No batch assignments yet.</p>}</div><div className="academic-table-wrap"><table><thead><tr><th>Mentor</th><th>Profile ID</th><th>Status</th></tr></thead><tbody>{mentors.map(row=><tr key={row.id}><td>{row.display_name}</td><td>{row.id.slice(0,8)}…</td><td><span className="academic-status">{row.status}</span></td></tr>)}</tbody></table>{!mentors.length&&<p className="academic-no-data">No mentor profiles available in this branch.</p>}</div></>}
      {module==="Attendance"&&<><div className="academic-card-head"><div><h2>Attendance sessions</h2><p>{attendance.length} recent sessions</p></div><div className="academic-actions">{canMarkAttendance&&<button className="academic-secondary" onClick={()=>{setAttendanceMode("mark");setShowAttendanceForm(v=>!v);}}>Bulk mark attendance</button>}{canCreateAttendanceSession&&<button className="academic-primary" onClick={()=>{setAttendanceMode("session");setShowAttendanceForm(v=>!v);}}><Plus size={15}/> New session</button>}</div></div>
      {showAttendanceForm&&<form className="academic-form" onSubmit={submitAttendance}><h3>{attendanceMode==="session"?"Create attendance session":"Bulk mark batch attendance"}</h3>
        {attendanceMode==="session"?<><label>Batch<select required value={attendanceBatchId} onChange={e=>setAttendanceBatchId(e.target.value)}><option value="">Select active batch</option>{batches.map(batch=><option key={batch.id} value={batch.id}>{batch.code} · {batch.display_name}</option>)}</select></label><label>Session date<input type="date" required value={attendanceDate} onChange={e=>setAttendanceDate(e.target.value)}/></label><label>Starts at<input type="datetime-local" required value={attendanceStart} onChange={e=>setAttendanceStart(e.target.value)}/></label><label>Ends at<input type="datetime-local" required value={attendanceEnd} onChange={e=>setAttendanceEnd(e.target.value)}/></label></>:<><label>Open session<select required value={attendanceSessionId} onChange={e=>{setAttendanceSessionId(e.target.value);void loadAttendanceRoster(e.target.value);}}><option value="">Select open session</option>{attendance.filter(x=>x.status==="open").map(x=><option key={x.id} value={x.id}>{x.session_date} · {batches.find(b=>b.id===x.batch_id)?.display_name??x.batch_id.slice(0,8)}</option>)}</select></label><div className="academic-table-wrap"><table><thead><tr><th>Learner</th><th>Status</th><th>Note</th></tr></thead><tbody>{attendanceRoster.map(row=><tr key={row.student_profile_id}><td>{row.display_name}</td><td><select aria-label={"Attendance status for "+row.display_name} value={row.status} onChange={e=>updateRoster(row.student_profile_id,{status:e.target.value as "unmarked"|"present"|"absent"|"late"|"excused"})}><option value="unmarked">Not marked</option><option value="present">Present</option><option value="absent">Absent</option><option value="late">Late</option><option value="excused">Excused</option></select></td><td><input value={row.note} maxLength={1000} onChange={e=>updateRoster(row.student_profile_id,{note:e.target.value})} placeholder="Optional note"/></td></tr>)}</tbody></table>{!attendanceRoster.length&&<p className="academic-no-data">Select an open session to load its active learner roster.</p>}</div></>}
        <div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowAttendanceForm(false)}>Cancel</button><button className="academic-primary" disabled={saving||(attendanceMode==="mark"&&!attendanceRoster.some(row=>row.status!=="unmarked"))}>{saving?<LoaderCircle className="spin" size={15}/>:<Plus size={15}/>} Save</button></div></form>}<div className="academic-table-wrap"><table><thead><tr><th>Date</th><th>Batch ID</th><th>Time</th><th>Status</th></tr></thead><tbody>{attendance.map(row=><tr key={row.id}><td>{new Date(row.session_date+"T00:00:00").toLocaleDateString("en-IN")}</td><td>{row.batch_id.slice(0,8)}…</td><td>{new Date(row.starts_at).toLocaleTimeString("en-IN",{hour:"2-digit",minute:"2-digit"})} – {new Date(row.ends_at).toLocaleTimeString("en-IN",{hour:"2-digit",minute:"2-digit"})}</td><td><span className="academic-status">{row.status}</span>{row.status==="open"&&canCreateAttendanceSession&&<button className="academic-secondary" onClick={()=>void lockAttendanceSession(row.id)}>Lock</button>}</td></tr>)}</tbody></table>{!attendance.length&&<p className="academic-no-data">No attendance sessions scheduled for this branch.</p>}</div>
      <div className="academic-card"><div className="academic-card-head"><div><h2>Attendance correction requests</h2><p>Locked-session changes require an independent admin/admissions reviewer.</p></div>{canMarkAttendance&&<button className="academic-secondary" onClick={()=>setShowCorrectionForm(v=>!v)} disabled={!attendanceRecords.some(record=>attendance.find(session=>session.id===record.session_id)?.status==="locked")}>Request correction</button>}</div>
      {showCorrectionForm&&<form className="academic-form" onSubmit={requestAttendanceCorrection}><label>Locked attendance record<select required value={correctionRecordId} onChange={e=>setCorrectionRecordId(e.target.value)}><option value="">Select record</option>{attendanceRecords.filter(record=>attendance.find(session=>session.id===record.session_id)?.status==="locked").map(record=><option key={record.id} value={record.id}>{record.display_name} · {record.session_date} · {record.status}</option>)}</select></label><label>Correct status<select value={correctionStatus} onChange={e=>setCorrectionStatus(e.target.value as "present"|"absent"|"late"|"excused")}><option value="present">Present</option><option value="absent">Absent</option><option value="late">Late</option><option value="excused">Excused</option></select></label><label>Reason<select value={correctionReason} onChange={e=>setCorrectionReason(e.target.value)}><option value="data_entry_error">Data entry error</option><option value="approved_absence">Approved absence</option><option value="roster_mismatch">Roster mismatch</option><option value="other">Other</option></select></label><label>Correction note<input value={correctionNote} onChange={e=>setCorrectionNote(e.target.value)} maxLength={1000}/></label><div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowCorrectionForm(false)}>Cancel</button><button className="academic-primary" disabled={saving||!correctionRecordId}>Submit for review</button></div></form>}
      <div className="academic-table-wrap"><table><thead><tr><th>Learner</th><th>Previous</th><th>Requested</th><th>Reason</th><th>Status</th><th>Action</th></tr></thead><tbody>{correctionRequests.map(request=>{const record=attendanceRecords.find(row=>row.id===request.attendance_record_id);return <tr key={request.id}><td>{record?.display_name??request.student_profile_id.slice(0,8)}</td><td>{request.previous_status}</td><td>{request.requested_status}</td><td>{request.reason_code}</td><td><span className="academic-status">{request.status}</span></td><td>{request.status==="requested"&&canManageAdmissions?<div className="academic-actions"><button className="academic-primary" disabled={saving||request.requested_by===user.id} onClick={()=>void reviewAttendanceCorrection(request.id,true)}>Approve</button><button className="academic-secondary" disabled={saving||request.requested_by===user.id} onClick={()=>void reviewAttendanceCorrection(request.id,false)}>Reject</button></div>:request.decision_reason_code??"—"}</td></tr>})}</tbody></table>{!correctionRequests.length&&<p className="academic-no-data">No attendance correction requests.</p>}</div></div></>}
    </div>}
  </section>;
}
