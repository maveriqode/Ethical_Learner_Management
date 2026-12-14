import { useEffect, useMemo, useState, type FormEvent } from "react";
import { ArrowRight, BookOpen, CheckCircle2, Copy, GraduationCap, KeyRound, LoaderCircle, Plus, RefreshCw, ShieldCheck, Users, UserPlus } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import type { AccessContext } from "./lib/tenant-security";
import { createCourse, listCourses, type Course } from "./lib/academic-operations";
import { getSupabaseClient } from "./lib/supabase";

type Props = { user: User; access: AccessContext | null; onBack: () => void; onOpenUsers: () => void };
type Scope = { institutionId: string; branchId: string };
type Batch = { id: string; code: string; display_name: string; status: string; course_id: string | null };
type Person = { id: string; display_name: string; user_id?: string; status: string };
type Credentials = { loginId: string; password: string; displayName: string; role: "mentor" | "student" };

export default function AcademicSetup({ user, access, onBack, onOpenUsers }: Props) {
  const scopes = useMemo(() => (access?.memberships ?? []).filter(m => m.membershipStatus === "active")
    .flatMap(m => m.branches.filter(b => b.status === "active" && m.roles.some(r => r.status === "active" &&
      (r.scope === "institution" || (r.scope === "branch" && r.branchId === b.branchId))))
      .map(b => ({ institutionId: m.institutionId, branchId: b.branchId })))
    .filter((s, i, all) => all.findIndex(x => x.institutionId === s.institutionId && x.branchId === s.branchId) === i), [access]);
  const [scopeKey, setScopeKey] = useState("");
  const scope = scopes.find(s => `${s.institutionId}:${s.branchId}` === scopeKey) ?? scopes[0];
  const roles = scope ? access?.memberships.filter(m => m.institutionId === scope.institutionId && m.membershipStatus === "active").flatMap(m =>
    m.roles.filter(r => r.status === "active" && (r.scope === "institution" || (r.scope === "branch" && r.branchId === scope.branchId))).map(r => r.role)) ?? [] : [];
  const isAdmin = roles.includes("admin");
  const canCreateBatch = isAdmin || roles.includes("admissions");
  const canEnroll = canCreateBatch;

  const [courses, setCourses] = useState<Course[]>([]);
  const [batches, setBatches] = useState<Batch[]>([]);
  const [mentors, setMentors] = useState<Person[]>([]);
  const [learners, setLearners] = useState<Person[]>([]);
  const [courseCode, setCourseCode] = useState("");
  const [courseName, setCourseName] = useState("");
  const [batchCode, setBatchCode] = useState("");
  const [batchName, setBatchName] = useState("");
  const [batchCourseId, setBatchCourseId] = useState("");
  const [accountRole, setAccountRole] = useState<"mentor" | "student">("mentor");
  const [accountName, setAccountName] = useState("");
  const [assignmentBatchId, setAssignmentBatchId] = useState("");
  const [assignmentMentorId, setAssignmentMentorId] = useState("");
  const [enrollBatchId, setEnrollBatchId] = useState("");
  const [selectedLearners, setSelectedLearners] = useState<string[]>([]);
  const [credentials, setCredentials] = useState<Credentials | null>(null);
  const [loading, setLoading] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  async function reload() {
    if (!scope) return;
    setLoading(true); setError("");
    try {
      const db = getSupabaseClient();
      const [courseRows, batchRows, mentorRoles, learnerRows] = await Promise.all([
        listCourses(scope.institutionId, scope.branchId),
        db.from("batches").select("id,code,display_name,status,course_id").eq("institution_id", scope.institutionId).eq("branch_id", scope.branchId).order("display_name"),
        db.from("role_assignments").select("user_id,branch_id,status,starts_at,ends_at").eq("institution_id", scope.institutionId).eq("branch_id", scope.branchId).eq("role", "mentor").eq("scope_type", "branch").eq("status", "active"),
        db.from("student_profiles").select("id,display_name,status").eq("institution_id", scope.institutionId).eq("branch_id", scope.branchId).eq("status", "active").order("display_name")
      ]);
      if (batchRows.error) throw batchRows.error;
      if (mentorRoles.error) throw mentorRoles.error;
      if (learnerRows.error) throw learnerRows.error;
      const now = Date.now();
      const mentorIds = [...new Set((mentorRoles.data ?? []).filter(r => Date.parse(r.starts_at) <= now && (!r.ends_at || Date.parse(r.ends_at) > now)).map(r => r.user_id))];
      const profileRows = mentorIds.length ? await db.from("user_profiles").select("user_id,display_name").in("user_id", mentorIds) : { data: [], error: null };
      if (profileRows.error) throw profileRows.error;
      const names = new Map((profileRows.data ?? []).map(p => [p.user_id, p.display_name]));
      setCourses(courseRows);
      setBatches((batchRows.data ?? []) as Batch[]);
      setMentors(mentorIds.map(id => ({ id, user_id: id, display_name: names.get(id) ?? "Mentor account", status: "active" })));
      setLearners((learnerRows.data ?? []) as Person[]);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Academic setup records could not be loaded.");
    } finally { setLoading(false); }
  }

  useEffect(() => { if (scope) void reload(); }, [scope?.institutionId, scope?.branchId]);

  async function createAccount(event: FormEvent) {
    event.preventDefault();
    if (!scope || !isAdmin) return;
    setSaving(true); setError(""); setNotice(""); setCredentials(null);
    try {
      const { data, error: invokeError } = await getSupabaseClient().functions.invoke("staging-user-provision", {
        body: { action: "create", institutionId: scope.institutionId, branchId: scope.branchId, role: accountRole, displayName: accountName.trim() }
      });
      if (invokeError || !data?.loginId || !data?.temporaryPassword) throw new Error(data?.error ?? invokeError?.message ?? "account_creation_failed");
      setCredentials({ loginId: data.loginId, password: data.temporaryPassword, displayName: accountName.trim(), role: accountRole });
      setNotice("Account created. Share credentials privately. First login must finish password setup before the account becomes active for assignment.");
      setAccountName("");
      await reload();
    } catch (cause) {
      const message = cause instanceof Error ? cause.message : "";
      setError(message.includes("staging_workflow_disabled") ? "Direct temporary-password provisioning is only enabled in the staging environment." :
        message.includes("not_authorized") ? "You do not have permission to create accounts in this branch." : "Account could not be created. Check branch access and try again.");
    } finally { setSaving(false); }
  }

  async function saveCourse(event: FormEvent) {
    event.preventDefault(); if (!scope || !isAdmin) return;
    setSaving(true); setError(""); setNotice("");
    try {
      const course = await createCourse({ institutionId: scope.institutionId, branchId: scope.branchId, code: courseCode, name: courseName, actorUserId: user.id });
      const { error: activateError } = await getSupabaseClient().rpc("set_course_status", { p_course_id: course.id, p_status: "active" });
      if (activateError) throw activateError;
      setCourseCode(""); setCourseName(""); setNotice("Course created and activated. It is ready to be linked to a batch.");
      await reload();
    } catch (cause) { setError(cause instanceof Error ? cause.message : "Course could not be created."); }
    finally { setSaving(false); }
  }

  async function saveBatch(event: FormEvent) {
    event.preventDefault(); if (!scope || !canCreateBatch) return;
    setSaving(true); setError(""); setNotice("");
    try {
      const { error: rpcError } = await getSupabaseClient().rpc("create_academic_batch_for_course", {
        p_institution_id: scope.institutionId, p_branch_id: scope.branchId, p_course_id: batchCourseId,
        p_code: batchCode, p_display_name: batchName
      });
      if (rpcError) throw rpcError;
      setBatchCode(""); setBatchName(""); setNotice("Batch created and linked to the selected course.");
      await reload();
    } catch (cause) { setError(cause instanceof Error ? cause.message : "Batch could not be created."); }
    finally { setSaving(false); }
  }

  async function assignMentor(event: FormEvent) {
    event.preventDefault(); if (!isAdmin) return;
    setSaving(true); setError(""); setNotice("");
    try {
      const { error: rpcError } = await getSupabaseClient().rpc("assign_mentor_to_batch", {
        p_batch_id: assignmentBatchId, p_mentor_user_id: assignmentMentorId
      });
      if (rpcError) throw rpcError;
      setAssignmentBatchId(""); setAssignmentMentorId(""); setNotice("Mentor assigned to the selected batch.");
      await reload();
    } catch (cause) { setError(cause instanceof Error ? cause.message : "Mentor assignment failed. The mentor must have an active role in this branch."); }
    finally { setSaving(false); }
  }

  async function enrollLearners(event: FormEvent) {
    event.preventDefault(); if (!canEnroll || !selectedLearners.length) return;
    setSaving(true); setError(""); setNotice("");
    try {
      const { data, error: rpcError } = await getSupabaseClient().rpc("enroll_students_to_batch", {
        p_batch_id: enrollBatchId, p_student_profile_ids: selectedLearners
      });
      if (rpcError) throw rpcError;
      setSelectedLearners([]);
      setNotice(`${Number(data ?? 0)} learner(s) newly enrolled. Already-enrolled learners were left unchanged.`);
      await reload();
    } catch (cause) { setError(cause instanceof Error ? cause.message : "Learner enrollment failed."); }
    finally { setSaving(false); }
  }

  async function copy(value: string, label: string) {
    try { await navigator.clipboard.writeText(value); setNotice(label + " copied. Share it through a private channel."); }
    catch { setError("Clipboard unavailable. Select and copy the credential manually."); }
  }

  const cardStyle = { background: "#fff", border: "1px solid #e7ebf2", borderRadius: 14, padding: 20, minWidth: 0 } as const;
  const formStyle = { display: "grid", gridTemplateColumns: "repeat(auto-fit,minmax(210px,1fr))", gap: 12, alignItems: "end", marginTop: 16 } as const;
  const fieldStyle = { display: "grid", gap: 7, color: "#536078", fontSize: 12 } as const;
  const inputStyle = { width: "100%", minWidth: 0, minHeight: 42, border: "1px solid #dfe5ee", borderRadius: 9, padding: "9px 11px", color: "#29364d", background: "#fff", font: "inherit" } as const;
  const buttonStyle = { display: "inline-flex", alignItems: "center", justifyContent: "center", gap: 8, minHeight: 40, border: 0, borderRadius: 9, padding: "9px 14px", background: "#5c52d4", color: "#fff", fontWeight: 700, fontSize: 12, cursor: "pointer" } as const;

  return <section className="academic-page">
    <button className="academic-back" onClick={onBack}>← Back to overview</button>
    <div className="academic-heading"><div className="academic-icon"><GraduationCap size={22}/></div><div><p className="eyebrow">ACADEMIC OPERATIONS · GUIDED WORKSPACE</p><h1>Academic Setup</h1><p>Create accounts, organise courses and batches, then assign mentors and learners without jumping between modules.</p></div></div>
    <div className="academic-toolbar">
      <label>Institution branch<select value={scopeKey || (scope ? `${scope.institutionId}:${scope.branchId}` : "")} onChange={e => setScopeKey(e.target.value)} disabled={!scopes.length}>
        {!scopes.length && <option value="">No active branch access</option>}
        {scopes.map(s => <option key={s.branchId} value={`${s.institutionId}:${s.branchId}`}>{s.institutionId.slice(0,8)} · {s.branchId.slice(0,8)}</option>)}
      </select></label>
      <div className="academic-actions"><button className="academic-secondary" onClick={() => void reload()} disabled={loading}><RefreshCw size={15}/> Refresh</button><button className="academic-secondary" onClick={onOpenUsers}>Full user management <ArrowRight size={14}/></button></div>
    </div>
    <div className="academic-alert"><ShieldCheck size={16}/> Secure setup · All actions use the selected institution branch. New accounts require first-login password change; role activation and independent approval are never bypassed.</div>
    {error && <div className="academic-alert academic-error" role="alert">{error}</div>}
    {notice && <div className="academic-alert" role="status">{notice}</div>}
    {!scope ? <div className="academic-empty"><Users size={24}/><h2>No active branch assigned</h2><p>An institution administrator must assign your account to an active branch.</p></div> : <>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit,minmax(300px,1fr))", gap: 16, marginTop: 18 }}>
        <section style={cardStyle}>
          <div className="academic-card-head"><div><h2>1. Create mentor or student</h2><p>Issue a Login ID and one-time password. No email required.</p></div><UserPlus size={19}/></div>
          {isAdmin ? <form onSubmit={createAccount} style={formStyle}>
            <label style={fieldStyle}>Full name<input style={inputStyle} value={accountName} onChange={e => setAccountName(e.target.value)} required minLength={2} maxLength={120} placeholder="Enter full name"/></label>
            <label style={fieldStyle}>Account type<select style={inputStyle} value={accountRole} onChange={e => setAccountRole(e.target.value as "mentor"|"student")}><option value="mentor">Mentor / Teacher</option><option value="student">Student</option></select></label>
            <button style={buttonStyle} disabled={saving}><Plus size={15}/> Create account</button>
          </form> : <p className="academic-help">Institution Admin permission is required to provision accounts. Admissions staff can continue with course-linked batches and enrolments.</p>}
          {credentials && <div style={{ marginTop: 16, padding: 14, border: "1px solid #d9d5ff", borderRadius: 11, background: "#faf9ff" }}>
            <strong style={{ display: "flex", alignItems: "center", gap: 7, color: "#433b9c", fontSize: 13 }}><KeyRound size={16}/> One-time credentials · {credentials.displayName}</strong>
            <label style={{ ...fieldStyle, marginTop: 12 }}>Login ID<div style={{ display: "flex", gap: 8 }}><input style={inputStyle} readOnly value={credentials.loginId}/><button type="button" className="academic-secondary" onClick={() => void copy(credentials.loginId,"Login ID")}><Copy size={14}/> Copy</button></div></label>
            <label style={{ ...fieldStyle, marginTop: 10 }}>Temporary password<div style={{ display: "flex", gap: 8 }}><input style={inputStyle} readOnly value={credentials.password}/><button type="button" className="academic-secondary" onClick={() => void copy(credentials.password,"Temporary password")}><Copy size={14}/> Copy</button></div></label>
            <p className="academic-help">Shown once. The account appears in active assignment lists only after first-login password setup and role activation. Share privately.</p>
          </div>}
        </section>

        <section style={cardStyle}>
          <div className="academic-card-head"><div><h2>2. Create a course</h2><p>Courses are activated automatically after creation.</p></div><BookOpen size={19}/></div>
          {isAdmin ? <form onSubmit={saveCourse} style={formStyle}>
            <label style={fieldStyle}>Course code<input style={inputStyle} value={courseCode} onChange={e => setCourseCode(e.target.value)} required maxLength={40} placeholder="e.g. CSE101"/></label>
            <label style={fieldStyle}>Course name<input style={inputStyle} value={courseName} onChange={e => setCourseName(e.target.value)} required maxLength={160} placeholder="e.g. Computer Science"/></label>
            <button style={buttonStyle} disabled={saving}><Plus size={15}/> Create course</button>
          </form> : <p className="academic-help">Institution Admin permission is required to create and activate courses.</p>}
          <p className="academic-help">{courses.length} course(s) currently available in this branch.</p>
        </section>

        <section style={cardStyle}>
          <div className="academic-card-head"><div><h2>3. Create a batch</h2><p>Every new batch is linked to one active course.</p></div><GraduationCap size={19}/></div>
          {canCreateBatch ? <form onSubmit={saveBatch} style={formStyle}>
            <label style={fieldStyle}>Course<select style={inputStyle} required value={batchCourseId} onChange={e => setBatchCourseId(e.target.value)}><option value="">Select active course</option>{courses.filter(c => c.status === "active").map(c => <option key={c.id} value={c.id}>{c.code} · {c.name}</option>)}</select></label>
            <label style={fieldStyle}>Batch code<input style={inputStyle} value={batchCode} onChange={e => setBatchCode(e.target.value)} required maxLength={80} placeholder="e.g. CSE101-2027"/></label>
            <label style={fieldStyle}>Batch name<input style={inputStyle} value={batchName} onChange={e => setBatchName(e.target.value)} required maxLength={160} placeholder="e.g. Morning Batch"/></label>
            <button style={buttonStyle} disabled={saving || !courses.some(c => c.id === batchCourseId && c.status === "active")}><Plus size={15}/> Create batch</button>
          </form> : <p className="academic-help">Admin or Admissions permission is required to create batches.</p>}
          <p className="academic-help">{batches.length} batch(es) currently in this branch.</p>
        </section>

        <section style={cardStyle}>
          <div className="academic-card-head"><div><h2>4. Assign mentor</h2><p>Only active mentors from this branch are selectable.</p></div><Users size={19}/></div>
          {isAdmin ? <form onSubmit={assignMentor} style={formStyle}>
            <label style={fieldStyle}>Active batch<select style={inputStyle} required value={assignmentBatchId} onChange={e => setAssignmentBatchId(e.target.value)}><option value="">Select batch</option>{batches.filter(b => b.status === "active").map(b => <option key={b.id} value={b.id}>{b.code} · {b.display_name}</option>)}</select></label>
            <label style={fieldStyle}>Mentor<select style={inputStyle} required value={assignmentMentorId} onChange={e => setAssignmentMentorId(e.target.value)}><option value="">Select active mentor</option>{mentors.map(m => <option key={m.id} value={m.id}>{m.display_name}</option>)}</select></label>
            <button style={buttonStyle} disabled={saving || !mentors.length || !batches.some(b => b.id === assignmentBatchId && b.status === "active")}><Users size={15}/> Assign mentor</button>
          </form> : <p className="academic-help">Institution Admin permission is required to assign mentors.</p>}
          <p className="academic-help">{mentors.length} active mentor(s) available. Newly created mentors appear after completing first login.</p>
        </section>

        <section style={cardStyle}>
          <div className="academic-card-head"><div><h2>5. Assign learners</h2><p>Choose active learner profiles and enrol them together.</p></div><CheckCircle2 size={19}/></div>
          {canEnroll ? <form onSubmit={enrollLearners} style={{ ...formStyle, gridTemplateColumns: "1fr" }}>
            <label style={fieldStyle}>Active batch<select style={inputStyle} required value={enrollBatchId} onChange={e => setEnrollBatchId(e.target.value)}><option value="">Select batch</option>{batches.filter(b => b.status === "active").map(b => <option key={b.id} value={b.id}>{b.code} · {b.display_name}</option>)}</select></label>
            <div style={{ maxHeight: 210, overflow: "auto", border: "1px solid #e5e9f0", borderRadius: 9, padding: 10 }}>
              {learners.length ? learners.map(l => <label key={l.id} style={{ display: "flex", alignItems: "center", gap: 9, padding: "7px 2px", fontSize: 12, color: "#3f4b60" }}><input type="checkbox" checked={selectedLearners.includes(l.id)} onChange={e => setSelectedLearners(old => e.target.checked ? [...old,l.id] : old.filter(id => id !== l.id))}/><span>{l.display_name}</span></label>) : <p className="academic-help">No active learners yet. Create student accounts above, then complete first login and refresh.</p>}
            </div>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 10 }}><span style={{ fontSize: 11, color: "#7e899b" }}>{selectedLearners.length} selected · max 100 per save</span><button style={buttonStyle} disabled={saving || !enrollBatchId || !selectedLearners.length || selectedLearners.length > 100}><Users size={15}/> Enrol selected</button></div>
          </form> : <p className="academic-help">Admin or Admissions permission is required to enrol learners.</p>}
        </section>
      </div>

      <section className="academic-card" style={{ marginTop: 18 }}>
        <div className="academic-card-head"><div><h2>Branch setup overview</h2><p>Current live records in the selected branch.</p></div><button className="academic-secondary" onClick={() => void reload()} disabled={loading}><RefreshCw size={14}/> Refresh</button></div>
        {loading ? <div className="academic-empty"><LoaderCircle className="spin" size={22}/> Loading setup records…</div> : <div className="academic-table-wrap"><table><thead><tr><th>Type</th><th>Record</th><th>Status</th><th>Relationship</th></tr></thead><tbody>
          {courses.map(c => <tr key={c.id}><td>Course</td><td>{c.code} · {c.name}</td><td><span className="academic-status">{c.status}</span></td><td>Course catalogue</td></tr>)}
          {batches.map(b => <tr key={b.id}><td>Batch</td><td>{b.code} · {b.display_name}</td><td><span className="academic-status">{b.status}</span></td><td>{courses.find(c => c.id === b.course_id)?.name ?? "Course not linked"}</td></tr>)}
          {!courses.length && !batches.length && <tr><td colSpan={4}>No courses or batches created in this branch yet.</td></tr>}
        </tbody></table></div>}
      </section>
    </>}
  </section>;
}
