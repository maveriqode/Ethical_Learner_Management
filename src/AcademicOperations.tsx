import { useEffect, useMemo, useState, type FormEvent } from "react";
import { Activity, BookOpen, ClipboardCheck, FilePlus2, GraduationCap, LoaderCircle, Plus, RefreshCw, Users } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import type { AccessContext } from "./lib/tenant-security";
import { createAdmissionEnquiry, createCourse, listAdmissionEnquiries, listAdmissionApplications, listCourses, type AdmissionEnquiry, type AdmissionApplication, type Course } from "./lib/academic-operations";
import { getSupabaseClient } from "./lib/supabase";

type ModuleName = "Admissions" | "Learners" | "Courses & batches" | "Mentors & staff" | "Attendance";
type Props = { module: ModuleName; user: User; access: AccessContext | null; onBack: () => void };

export default function AcademicOperations({ module, user, access, onBack }: Props) {
  const scopes = useMemo(() => (access?.memberships ?? []).filter(m => m.membershipStatus === "active")
    .flatMap(m => m.branches.filter(b => b.status === "active").map(b => ({ institutionId: m.institutionId, branchId: b.branchId })))
    .filter((scope, index, all) => all.findIndex(x => x.institutionId === scope.institutionId && x.branchId === scope.branchId) === index), [access]);
  const [scopeKey, setScopeKey] = useState("");
  const scope = scopes.find(s => `${s.institutionId}:${s.branchId}` === scopeKey) ?? scopes[0];
  const [enquiries, setEnquiries] = useState<AdmissionEnquiry[]>([]);
  const [applications, setApplications] = useState<AdmissionApplication[]>([]);
  const [courses, setCourses] = useState<Course[]>([]);
  const [learners, setLearners] = useState<Array<{id:string;display_name:string;status:string;branch_id:string}>>([]);
  const [mentors, setMentors] = useState<Array<{id:string;display_name:string;status:string;branch_id:string;mentor_user_id:string}>>([]);
  const [mentorAssignments,setMentorAssignments] = useState<Array<{id:string;batch_id:string;mentor_user_id:string;status:string;starts_at:string}>>([]);
  const [assignmentBatchId,setAssignmentBatchId] = useState("");
  const [assignmentMentorId,setAssignmentMentorId] = useState("");
  const [showAssignmentForm,setShowAssignmentForm] = useState(false);
  const [attendance, setAttendance] = useState<Array<{id:string;session_date:string;starts_at:string;ends_at:string;status:string;batch_id:string}>>([]);
  const [loading, setLoading] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [showForm, setShowForm] = useState(false);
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
        const [e, a] = await Promise.all([listAdmissionEnquiries(scope.institutionId, scope.branchId), listAdmissionApplications(scope.institutionId, scope.branchId)]);
        setEnquiries(e); setApplications(a);
      } else if (module === "Courses & batches") {
        setCourses(await listCourses(scope.institutionId, scope.branchId));
      } else if (module === "Learners") {
        const {data,error:queryError}=await db.from("student_profiles").select("id,display_name,status,branch_id").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("display_name");
        if(queryError) throw queryError; setLearners(data??[]);
      } else if (module === "Mentors & staff") {
        const [mentorResult,assignmentResult]=await Promise.all([
          db.from("mentor_profiles").select("id,display_name,status,branch_id,mentor_user_id").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("display_name"),
          db.from("mentor_assignments").select("id,batch_id,mentor_user_id,status,starts_at").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("starts_at",{ascending:false})
        ]);
        if(mentorResult.error) throw mentorResult.error;if(assignmentResult.error) throw assignmentResult.error;
        setMentors(mentorResult.data??[]);setMentorAssignments(assignmentResult.data??[]);
      } else if (module === "Attendance") {
        const {data,error:queryError}=await db.from("attendance_sessions").select("id,session_date,starts_at,ends_at,status,batch_id").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("session_date",{ascending:false}).limit(100);
        if(queryError) throw queryError; setAttendance(data??[]);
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
      } else if(module === "Courses & batches") {
        await createCourse({institutionId:scope.institutionId,branchId:scope.branchId,code:courseCode,name:courseName,actorUserId:user.id});
        setNotice("Course created."); setCourseCode(""); setCourseName("");
      }
      setShowForm(false); await reload();
    } catch(cause) { setError(cause instanceof Error ? cause.message : "The record could not be saved."); }
    finally { setSaving(false); }
  }

  const canCreate = module === "Admissions" || module === "Courses & batches";
  const canManageMentors = Boolean(scope&&access?.memberships.some(m=>m.institutionId===scope.institutionId&&m.membershipStatus==="active"&&m.roles.some(r=>r.role==="admin"&&r.status==="active")));
  const canManageAdmissions = Boolean(scope&&access?.memberships.some(m=>m.institutionId===scope.institutionId&&m.membershipStatus==="active"&&m.roles.some(r=>["admin","admissions"].includes(r.role)&&r.status==="active")));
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

  const titleIcon = module === "Admissions" ? FilePlus2 : module === "Learners" ? GraduationCap : module === "Courses & batches" ? BookOpen : module === "Mentors & staff" ? Users : ClipboardCheck;
  const Icon = titleIcon;
  return <section className="academic-page">
    <button className="academic-back" onClick={onBack}>← Back to overview</button>
    <div className="academic-heading"><div className="academic-icon"><Icon size={22}/></div><div><p className="eyebrow">ACADEMIC OPERATIONS</p><h1>{module}</h1><p>Live records are filtered by your verified institution and branch permissions.</p></div></div>
    <div className="academic-toolbar">
      <label>Institution branch<select value={scopeKey || (scope ? `${scope.institutionId}:${scope.branchId}` : "")} onChange={e=>setScopeKey(e.target.value)} disabled={!scopes.length}>
        {!scopes.length && <option value="">No active branch access</option>}
        {scopes.map(s=><option key={s.branchId} value={`${s.institutionId}:${s.branchId}`}>{s.institutionId.slice(0,8)} · {s.branchId.slice(0,8)}</option>)}
      </select></label>
      <div className="academic-actions"><button className="academic-secondary" onClick={()=>void reload()} disabled={loading}><RefreshCw size={15}/> Refresh</button>{canCreate&&<button className="academic-primary" onClick={()=>setShowForm(v=>!v)} disabled={!scope}><Plus size={16}/> Add {module==="Admissions"?"enquiry":"course"}</button>}</div>
    </div>
    {error&&<div className="academic-alert academic-error" role="alert">{error}</div>}{notice&&<div className="academic-alert" role="status">{notice}</div>}
    {showForm&&canCreate&&<form className="academic-form" onSubmit={submit}>
      <h2>{module==="Admissions"?"New admission enquiry":"New course"}</h2>
      {module==="Admissions"?<><label>Applicant name<input value={name} onChange={e=>setName(e.target.value)} required maxLength={160}/></label><label>Email<input type="email" value={email} onChange={e=>setEmail(e.target.value)} maxLength={254}/></label><label>Phone<input value={phone} onChange={e=>setPhone(e.target.value)} maxLength={24}/></label></>:<><label>Course code<input value={courseCode} onChange={e=>setCourseCode(e.target.value)} required maxLength={40}/></label><label>Course name<input value={courseName} onChange={e=>setCourseName(e.target.value)} required maxLength={160}/></label></>}
      <div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowForm(false)}>Cancel</button><button className="academic-primary" disabled={saving}>{saving?<LoaderCircle className="spin" size={15}/>:<Plus size={15}/>} Save record</button></div>
    </form>}
    {!scope?<div className="academic-empty"><Activity size={26}/><h2>No active branch assigned</h2><p>An institution administrator must assign your account to an active branch before records can be shown.</p></div>:loading?<div className="academic-empty"><LoaderCircle className="spin" size={24}/> Loading institution records…</div>:<div className="academic-card">
      {module==="Admissions"&&<><div className="academic-card-head"><div><h2>Enquiry pipeline</h2><p>{enquiries.length} enquiries · {applications.length} applications</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Applicant</th><th>Contact</th><th>Interest</th><th>Status</th><th>Created</th></tr></thead><tbody>{enquiries.map(row=><tr key={row.id}><td>{row.full_name}</td><td>{row.email??row.phone??"—"}</td><td>{row.course_interest??"—"}</td><td>{canManageAdmissions?<select aria-label={"Status for "+row.full_name} value={row.status} onChange={e=>void changeEnquiryStatus(row.id,e.target.value as "new"|"contacted"|"qualified"|"converted"|"closed")}><option value="new">New</option><option value="contacted">Contacted</option><option value="qualified">Qualified</option><option value="converted">Converted</option><option value="closed">Closed</option></select>:<span className="academic-status">{row.status}</span>}</td><td>{new Date(row.created_at).toLocaleDateString("en-IN")}</td></tr>)}</tbody></table>{!enquiries.length&&<p className="academic-no-data">No admission enquiries in this branch yet.</p>}</div><h3 className="academic-subhead">Applications</h3><div className="academic-table-wrap"><table><thead><tr><th>Applicant</th><th>Email</th><th>Status</th><th>Submitted</th></tr></thead><tbody>{applications.map(row=><tr key={row.id}><td>{row.applicant_name}</td><td>{row.applicant_email??"—"}</td><td><span className="academic-status">{row.status}</span></td><td>{row.submitted_at?new Date(row.submitted_at).toLocaleDateString("en-IN"):"—"}</td></tr>)}</tbody></table>{!applications.length&&<p className="academic-no-data">No applications have been submitted.</p>}</div></>}
      {module==="Courses & batches"&&<><div className="academic-card-head"><div><h2>Courses</h2><p>{courses.length} courses in this branch</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Code</th><th>Course</th><th>Duration</th><th>Status</th></tr></thead><tbody>{courses.map(row=><tr key={row.id}><td>{row.code}</td><td>{row.name}</td><td>{row.duration_days? `${row.duration_days} days`:"—"}</td><td><span className="academic-status">{row.status}</span></td></tr>)}</tbody></table>{!courses.length&&<p className="academic-no-data">No courses created for this branch yet.</p>}</div></>}
      {module==="Learners"&&<><div className="academic-card-head"><div><h2>Learner directory</h2><p>{learners.length} visible learner profiles</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Learner</th><th>Profile ID</th><th>Status</th></tr></thead><tbody>{learners.map(row=><tr key={row.id}><td>{row.display_name}</td><td>{row.id.slice(0,8)}…</td><td><span className="academic-status">{row.status}</span></td></tr>)}</tbody></table>{!learners.length&&<p className="academic-no-data">No learner profiles available in this branch.</p>}</div></>}
      {module==="Mentors & staff"&&<><div className="academic-card-head"><div><h2>Mentor directory</h2><p>{mentors.length} visible mentor profiles</p></div>{canManageMentors&&<button className="academic-primary" onClick={()=>setShowAssignmentForm(v=>!v)}><Plus size={15}/> Assign to batch</button>}</div>
      {showAssignmentForm&&canManageMentors&&<form className="academic-form" onSubmit={assignMentor}><h3>Assign active mentor</h3><label>Mentor<select required value={assignmentMentorId} onChange={e=>setAssignmentMentorId(e.target.value)}><option value="">Select mentor</option>{mentors.filter(m=>m.status==="active").map(m=><option key={m.mentor_user_id} value={m.mentor_user_id}>{m.display_name}</option>)}</select></label><label>Batch ID<input required value={assignmentBatchId} onChange={e=>setAssignmentBatchId(e.target.value)} placeholder="Paste batch UUID"/></label><div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowAssignmentForm(false)}>Cancel</button><button className="academic-primary" disabled={saving}>{saving?<LoaderCircle className="spin" size={15}/>:<Plus size={15}/>} Assign mentor</button></div></form>}
      <div className="academic-subhead">Batch assignments</div><div className="academic-table-wrap"><table><thead><tr><th>Batch</th><th>Mentor user</th><th>Start</th><th>Status</th></tr></thead><tbody>{mentorAssignments.map(a=><tr key={a.id}><td>{a.batch_id.slice(0,8)}…</td><td>{a.mentor_user_id.slice(0,8)}…</td><td>{new Date(a.starts_at).toLocaleDateString("en-IN")}</td><td><span className="academic-status">{a.status}</span></td></tr>)}</tbody></table>{!mentorAssignments.length&&<p className="academic-no-data">No batch assignments yet.</p>}</div><div className="academic-table-wrap"><table><thead><tr><th>Mentor</th><th>Profile ID</th><th>Status</th></tr></thead><tbody>{mentors.map(row=><tr key={row.id}><td>{row.display_name}</td><td>{row.id.slice(0,8)}…</td><td><span className="academic-status">{row.status}</span></td></tr>)}</tbody></table>{!mentors.length&&<p className="academic-no-data">No mentor profiles available in this branch.</p>}</div></>}
      {module==="Attendance"&&<><div className="academic-card-head"><div><h2>Attendance sessions</h2><p>{attendance.length} recent sessions</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Date</th><th>Batch ID</th><th>Time</th><th>Status</th></tr></thead><tbody>{attendance.map(row=><tr key={row.id}><td>{new Date(row.session_date+"T00:00:00").toLocaleDateString("en-IN")}</td><td>{row.batch_id.slice(0,8)}…</td><td>{new Date(row.starts_at).toLocaleTimeString("en-IN",{hour:"2-digit",minute:"2-digit"})} – {new Date(row.ends_at).toLocaleTimeString("en-IN",{hour:"2-digit",minute:"2-digit"})}</td><td><span className="academic-status">{row.status}</span></td></tr>)}</tbody></table>{!attendance.length&&<p className="academic-no-data">No attendance sessions scheduled for this branch.</p>}</div></>}
    </div>}
  </section>;
}
