import { useEffect, useMemo, useState, type ReactNode } from "react";
import { ArrowRight, BookOpen, CalendarClock, CheckCircle2, ClipboardCheck, GraduationCap, LayoutDashboard, LoaderCircle, LogOut, Menu, RefreshCw, Users, Video, X } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import { getSupabaseClient } from "./lib/supabase";

type Props = { user: User; logout: () => Promise<void> };
type Row = Record<string, string | number | null>;
type AttendanceRosterRow = { student_profile_id: string; display_name: string; status: "unmarked" | "present" | "absent" | "late" | "excused"; note: string };
type Section = "Overview" | "My batches" | "Attendance" | "Live classes" | "Assessments" | "Submissions";

const dateLabel = (value: unknown, includeTime = false) => {
  if (typeof value !== "string" || !value) return "—";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;
  return new Intl.DateTimeFormat("en-IN", includeTime
    ? { day: "2-digit", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" }
    : { day: "2-digit", month: "short", year: "numeric" }).format(date);
};
const titleCase = (value: unknown) => String(value ?? "—").replaceAll("_", " ").replace(/\b\w/g, c => c.toUpperCase());
const value = (row: Row, key: string) => row[key] === null || row[key] === undefined || row[key] === "" ? "—" : String(row[key]);

export default function MentorPortal({ user, logout }: Props) {
  const [batches, setBatches] = useState<Row[]>([]);
  const [sessions, setSessions] = useState<Row[]>([]);
  const [classes, setClasses] = useState<Row[]>([]);
  const [assessments, setAssessments] = useState<Row[]>([]);
  const [submissions, setSubmissions] = useState<Row[]>([]);
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [section, setSection] = useState<Section>("Overview");
  const [mobileOpen, setMobileOpen] = useState(false);
  const [gradeSubmissionId, setGradeSubmissionId] = useState("");
  const [gradeMarks, setGradeMarks] = useState("");
  const [gradeFeedback, setGradeFeedback] = useState("");
  const [savingGrade, setSavingGrade] = useState(false);
  const [attendanceSessionId, setAttendanceSessionId] = useState("");
  const [attendanceRoster, setAttendanceRoster] = useState<AttendanceRosterRow[]>([]);
  const [loadingAttendance, setLoadingAttendance] = useState(false);
  const [savingAttendance, setSavingAttendance] = useState(false);

  async function loadWorkspace(showRefresh = false) {
    if (showRefresh) setRefreshing(true); else setLoading(true);
    setError("");
    try {
      const db = getSupabaseClient();
      const assignmentResult = await db.from("mentor_assignments")
        .select("id,batch_id,institution_id,branch_id,status,starts_at,ends_at")
        .eq("mentor_user_id", user.id).eq("status", "active").order("starts_at", { ascending: false });
      if (assignmentResult.error) throw assignmentResult.error;
      const now = Date.now();
      const currentAssignments = (assignmentResult.data ?? []).filter(x =>
        Date.parse(x.starts_at) <= now && (!x.ends_at || Date.parse(x.ends_at) > now));
      const batchIds = [...new Set(currentAssignments.map(x => x.batch_id))];
      if (!batchIds.length) {
        setBatches([]); setSessions([]); setClasses([]); setAssessments([]); setSubmissions([]); setAttendanceSessionId(""); setAttendanceRoster([]);
        return;
      }
      const [batchResult, sessionResult, classResult, assessmentResult] = await Promise.all([
        db.from("batches").select("id,code,display_name,status,branch_id").in("id", batchIds),
        db.from("attendance_sessions").select("id,institution_id,branch_id,batch_id,session_date,starts_at,ends_at,status").in("batch_id", batchIds).order("session_date", { ascending: false }).limit(50),
        db.from("live_class_sessions").select("id,batch_id,title,starts_at,ends_at,status,provider,join_url").in("batch_id", batchIds).order("starts_at", { ascending: false }).limit(50),
        db.from("assessments").select("id,batch_id,title,assessment_type,total_marks,status,opens_at,closes_at").in("batch_id", batchIds).order("created_at", { ascending: false }).limit(50)
      ]);
      const failed = [batchResult, sessionResult, classResult, assessmentResult].find(result => result.error);
      if (failed?.error) throw failed.error;
      // Restrict submissions to assessments belonging to active mentor batches.
      const assessmentIds = (assessmentResult.data ?? []).map(row => row.id);
      let submissionRows: Row[] = [];
      if (assessmentIds.length) {
        const submissionResult = await db.from("assessment_submissions")
          .select("id,assessment_id,student_profile_id,status,submitted_at,marks_awarded")
          .in("assessment_id", assessmentIds).order("submitted_at", { ascending: false }).limit(50);
        if (submissionResult.error) throw submissionResult.error;
        submissionRows = (submissionResult.data ?? []) as Row[];
      }
      setBatches((batchResult.data ?? []) as Row[]);
      setSessions((sessionResult.data ?? []) as Row[]);
      setClasses((classResult.data ?? []) as Row[]);
      setAssessments((assessmentResult.data ?? []) as Row[]);
      setSubmissions(submissionRows);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Could not load mentor workspace.");
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  }

  useEffect(() => {
    void loadWorkspace();
  }, [user.id]);

  async function loadAttendanceRoster(sessionId: string) {
    setAttendanceSessionId(sessionId);
    setAttendanceRoster([]);
    if (!sessionId) return;
    const session = sessions.find(row => String(row.id) === sessionId);
    if (!session || session.status !== "open") {
      setError("Choose an open attendance session from one of your active batches.");
      return;
    }
    setLoadingAttendance(true);
    setError("");
    try {
      const db = getSupabaseClient();
      const { data: enrollments, error: enrollmentError } = await db.from("enrollments")
        .select("student_profile_id,starts_at,ends_at")
        .eq("institution_id", String(session.institution_id))
        .eq("branch_id", String(session.branch_id))
        .eq("batch_id", String(session.batch_id))
        .in("status", ["active", "completed"]);
      if (enrollmentError) throw enrollmentError;
      const sessionAt = new Date(String(session.starts_at)).getTime();
      const learnerIds = [...new Set((enrollments ?? [])
        .filter(row => new Date(row.starts_at).getTime() <= sessionAt && (!row.ends_at || new Date(row.ends_at).getTime() > sessionAt))
        .map(row => row.student_profile_id))];
      if (!learnerIds.length) {
        setAttendanceRoster([]);
        return;
      }
      const [profiles, existing] = await Promise.all([
        db.from("student_profiles").select("id,display_name").in("id", learnerIds).order("display_name"),
        db.from("attendance_records").select("student_profile_id,status,note").eq("session_id", sessionId)
      ]);
      if (profiles.error) throw profiles.error;
      if (existing.error) throw existing.error;
      const current = new Map((existing.data ?? []).map(row => [row.student_profile_id, row]));
      setAttendanceRoster((profiles.data ?? []).map(row => ({
        student_profile_id: row.id,
        display_name: row.display_name,
        status: (current.get(row.id)?.status ?? "unmarked") as AttendanceRosterRow["status"],
        note: current.get(row.id)?.note ?? ""
      })));
    } catch {
      setError("The enrolled learner roster could not be loaded for this attendance session.");
    } finally {
      setLoadingAttendance(false);
    }
  }

  function updateAttendanceRoster(studentId: string, patch: Partial<Pick<AttendanceRosterRow, "status" | "note">>) {
    setAttendanceRoster(rows => rows.map(row => row.student_profile_id === studentId ? { ...row, ...patch } : row));
  }

  async function saveAttendance() {
    const records = attendanceRoster.filter(row => row.status !== "unmarked")
      .map(row => ({ student_profile_id: row.student_profile_id, status: row.status, note: row.note || null }));
    if (!attendanceSessionId || !records.length) {
      setError("Mark at least one learner before saving attendance.");
      return;
    }
    setSavingAttendance(true);
    setError("");
    setNotice("");
    try {
      const { error: rpcError } = await getSupabaseClient().rpc("bulk_mark_attendance", {
        p_session_id: attendanceSessionId,
        p_records: records
      });
      if (rpcError) throw rpcError;
      setNotice(records.length + " attendance records saved through the assigned-batch workflow.");
      setAttendanceRoster([]);
      setAttendanceSessionId("");
      await loadWorkspace(true);
    } catch {
      setError("Attendance could not be saved. The session may be locked or your batch assignment may have changed.");
    } finally {
      setSavingAttendance(false);
    }
  }

  async function saveGrade() {
    if (!gradeSubmissionId || gradeMarks === "") return;
    setSavingGrade(true); setError(""); setNotice("");
    try {
      const { error: rpcError } = await getSupabaseClient().rpc("grade_assessment_submission", {
        p_submission_id: gradeSubmissionId,
        p_marks_awarded: Number(gradeMarks),
        p_feedback: gradeFeedback || null
      });
      if (rpcError) throw rpcError;
      setNotice("Grade saved successfully.");
      setGradeSubmissionId(""); setGradeMarks(""); setGradeFeedback("");
      await loadWorkspace(true);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Could not grade this submission.");
    } finally {
      setSavingGrade(false);
    }
  }

  const batchNames = useMemo(() => new Map(batches.map(batch => [String(batch.id), String(batch.code ?? "Batch") + " · " + String(batch.display_name ?? "")])), [batches]);
  const assessmentNames = useMemo(() => new Map(assessments.map(item => [String(item.id), String(item.title ?? "Assessment")])), [assessments]);
  const mentorName = String(user.user_metadata?.display_name ?? user.user_metadata?.full_name ?? "Mentor").trim() || "Mentor";
  const pendingSubmissions = submissions.filter(row => ["submitted", "late", "returned"].includes(String(row.status)));
  const navigation: Array<{ name: Section; icon: typeof LayoutDashboard; count?: number }> = [
    { name: "Overview", icon: LayoutDashboard },
    { name: "My batches", icon: Users, count: batches.length },
    { name: "Attendance", icon: CalendarClock, count: sessions.length },
    { name: "Live classes", icon: Video, count: classes.length },
    { name: "Assessments", icon: BookOpen, count: assessments.length },
    { name: "Submissions", icon: ClipboardCheck, count: submissions.length }
  ];

  const status = (item: unknown) => <span className={"mentor-status mentor-status-" + String(item ?? "unknown").toLowerCase().replaceAll("_", "-")}>{titleCase(item)}</span>;
  const empty = (heading: string, detail: string) => <div className="mentor-empty"><div className="mentor-empty-icon"><BookOpen size={21}/></div><strong>{heading}</strong><p>{detail}</p></div>;
  const batchLabel = (id: unknown) => batchNames.get(String(id)) ?? "Assigned batch";
  const table = (rows: Row[], columns: Array<{ key: string; label: string; format?: (row: Row) => ReactNode }>) =>
    <div className="mentor-table-wrap"><table className="mentor-table"><thead><tr>{columns.map(col => <th key={col.key}>{col.label}</th>)}</tr></thead><tbody>
      {rows.map((row, index) => <tr key={String(row.id ?? index)}>{columns.map(col => <td key={col.key}>{col.format ? col.format(row) : value(row, col.key)}</td>)}</tr>)}
    </tbody></table>{!rows.length && empty("Nothing to show yet", "Records will appear here when they are added to your assigned batches.")}</div>;

  return <div className="mentor-shell">
    {mobileOpen && <button className="mentor-scrim" aria-label="Close navigation" onClick={() => setMobileOpen(false)} />}
    <aside className={"mentor-sidebar" + (mobileOpen ? " mentor-sidebar-open" : "")}>
      <div className="mentor-brand"><div className="mentor-brand-mark"><GraduationCap size={21}/></div><div><strong>ETHICAL LEARNER</strong><span>MENTOR WORKSPACE</span></div><button className="mentor-close" onClick={() => setMobileOpen(false)} aria-label="Close navigation"><X size={18}/></button></div>
      <div className="mentor-profile"><div className="mentor-avatar">{mentorName.slice(0, 1).toUpperCase()}</div><div><strong>{mentorName}</strong><span>Mentor / Teacher</span></div></div>
      <p className="mentor-nav-label">WORKSPACE</p>
      <nav className="mentor-nav" aria-label="Mentor navigation">{navigation.map(item => <button key={item.name} className={section === item.name ? "active" : ""} onClick={() => { setSection(item.name); setMobileOpen(false); }}><item.icon size={17}/><span>{item.name}</span>{item.count !== undefined && <small>{item.count}</small>}</button>)}</nav>
      <div className="mentor-sidebar-bottom"><span><CheckCircle2 size={15}/> Secure access verified</span><button onClick={() => void logout()}><LogOut size={16}/> Sign out</button></div>
    </aside>
    <main className="mentor-main">
      <header className="mentor-topbar"><button className="mentor-menu" onClick={() => setMobileOpen(true)} aria-label="Open navigation"><Menu size={20}/></button><div><span>Mentor workspace</span><ArrowRight size={14}/><strong>{section}</strong></div><button className="mentor-refresh" onClick={() => void loadWorkspace(true)} disabled={refreshing || loading}><RefreshCw size={15} className={refreshing ? "mentor-spin" : ""}/> Refresh</button></header>
      <div className="mentor-content">
        <div className="mentor-kicker">YOUR TEACHING WORKSPACE <span>·</span> PRIVATE TO YOUR ASSIGNMENTS</div>
        {error && <div className="mentor-alert mentor-alert-error" role="alert">{error}</div>}
        {notice && <div className="mentor-alert" role="status">{notice}</div>}
        {loading ? <div className="mentor-loading"><LoaderCircle size={24} className="mentor-spin"/> Loading your workspace…</div> : <>
          {section === "Overview" && <>
            <section className="mentor-welcome"><div><p>MENTOR PORTAL</p><h1>Welcome back, {mentorName.split(" ")[0]}.</h1><span>Here’s what’s happening across your active batches.</span></div><div className="mentor-welcome-mark"><GraduationCap size={38}/></div></section>
            <div className="mentor-stats">
              {[
                { label: "Active batches", value: batches.length, icon: Users, hint: "Currently assigned" },
                { label: "Attendance sessions", value: sessions.length, icon: CalendarClock, hint: "Across your batches" },
                { label: "Assessments", value: assessments.length, icon: BookOpen, hint: "Created for your batches" },
                { label: "To review", value: pendingSubmissions.length, icon: ClipboardCheck, hint: "Awaiting grading" }
              ].map(item => <article className="mentor-stat" key={item.label}><div className="mentor-stat-top"><span>{item.label}</span><i><item.icon size={18}/></i></div><strong>{item.value}</strong><small>{item.hint}</small></article>)}
            </div>
            <div className="mentor-overview-grid">
              <section className="mentor-panel"><div className="mentor-panel-heading"><div><span>YOUR CLASSES</span><h2>Assigned batches</h2></div><button onClick={() => setSection("My batches")}>View all <ArrowRight size={14}/></button></div>
                {batches.length ? <div className="mentor-batch-list">{batches.slice(0, 4).map(batch => <div key={String(batch.id)}><i><Users size={17}/></i><span><strong>{value(batch, "display_name")}</strong><small>{value(batch, "code")} · {titleCase(batch.status)}</small></span><ArrowRight size={15}/></div>)}</div> : empty("No active batches assigned", "Your institution administrator can assign batches to your mentor account.")}
              </section>
              <section className="mentor-panel"><div className="mentor-panel-heading"><div><span>ASSESSMENT REVIEW</span><h2>Submissions to grade</h2></div><button onClick={() => setSection("Submissions")}>Open queue <ArrowRight size={14}/></button></div>
                {pendingSubmissions.length ? <div className="mentor-review-list">{pendingSubmissions.slice(0, 4).map(row => <button key={String(row.id)} onClick={() => { setSection("Submissions"); setGradeSubmissionId(String(row.id)); }}><span><strong>{assessmentNames.get(String(row.assessment_id)) ?? "Assessment submission"}</strong><small>Received {dateLabel(row.submitted_at, true)}</small></span>{status(row.status)}</button>)}</div> : empty("You're all caught up", "New submissions from your assigned batches will appear here.")}
              </section>
            </div>
            <section className="mentor-panel mentor-recent-panel"><div className="mentor-panel-heading"><div><span>UP NEXT</span><h2>Upcoming live classes</h2></div><button onClick={() => setSection("Live classes")}>View schedule <ArrowRight size={14}/></button></div>
              {classes.filter(row => row.starts_at && Date.parse(String(row.starts_at)) >= Date.now()).length
                ? <div className="mentor-upcoming-list">{classes.filter(row => row.starts_at && Date.parse(String(row.starts_at)) >= Date.now()).slice(0, 3).map(row => <div key={String(row.id)}><i><Video size={17}/></i><span><strong>{value(row, "title")}</strong><small>{batchLabel(row.batch_id)}</small></span><time>{dateLabel(row.starts_at, true)}</time></div>)}</div>
                : empty("No upcoming classes scheduled", "Scheduled live classes for your active batches will appear here.")}</section>
          </>}
          {section === "My batches" && <section className="mentor-panel"><div className="mentor-panel-heading"><div><span>TEACHING ASSIGNMENTS</span><h2>My batches</h2><p>Your currently active batch assignments.</p></div></div>{table(batches,[{key:"code",label:"Batch code"},{key:"display_name",label:"Batch name"},{key:"branch_id",label:"Branch reference"},{key:"status",label:"Status",format:row=>status(row.status)}])}</section>}
          {section === "Attendance" && <section className="mentor-panel"><div className="mentor-panel-heading"><div><span>CLASS RECORDS</span><h2>Attendance sessions</h2><p>Review sessions and mark attendance for learners enrolled in your active batches.</p></div></div>{sessions.some(row => row.status === "open") && <div className="mentor-grade-form"><div><span>ATTENDANCE WORKFLOW</span><h3>Mark batch attendance</h3><p>Only learners enrolled in the selected assigned batch are shown. Locked sessions cannot be changed.</p></div><label>Open session<select value={attendanceSessionId} onChange={event => void loadAttendanceRoster(event.target.value)}><option value="">Choose an open session</option>{sessions.filter(row => row.status === "open").map(row => <option key={String(row.id)} value={String(row.id)}>{dateLabel(row.session_date)} · {batchLabel(row.batch_id)}</option>)}</select></label>{loadingAttendance ? <div className="mentor-empty"><LoaderCircle className="mentor-spin"/> Loading enrolled learners…</div> : attendanceSessionId ? <div className="mentor-table-wrap"><table className="mentor-table"><thead><tr><th>Learner</th><th>Attendance</th><th>Note</th></tr></thead><tbody>{attendanceRoster.map(row => <tr key={row.student_profile_id}><td><strong>{row.display_name}</strong></td><td><select aria-label={"Attendance for "+row.display_name} value={row.status} onChange={event => updateAttendanceRoster(row.student_profile_id,{status:event.target.value as AttendanceRosterRow["status"]})}><option value="unmarked">Not marked</option><option value="present">Present</option><option value="absent">Absent</option><option value="late">Late</option><option value="excused">Excused</option></select></td><td><input value={row.note} maxLength={1000} onChange={event => updateAttendanceRoster(row.student_profile_id,{note:event.target.value})} placeholder="Optional note"/></td></tr>)}</tbody></table>{!attendanceRoster.length && <p className="academic-no-data">No learners were enrolled in this batch at the session time.</p>}</div> : null}<button className="mentor-primary" disabled={savingAttendance || loadingAttendance || !attendanceRoster.some(row => row.status !== "unmarked")} onClick={() => void saveAttendance()}>{savingAttendance ? <LoaderCircle size={16} className="mentor-spin"/> : <CheckCircle2 size={16}/>} Save attendance</button></div>}{table(sessions,[{key:"session_date",label:"Session date",format:row=>dateLabel(row.session_date)},{key:"batch_id",label:"Batch",format:row=>batchLabel(row.batch_id)},{key:"starts_at",label:"Starts",format:row=>dateLabel(row.starts_at,true)},{key:"ends_at",label:"Ends",format:row=>dateLabel(row.ends_at,true)},{key:"status",label:"Status",format:row=>status(row.status)}])}</section>}
          {section === "Live classes" && <section className="mentor-panel"><div className="mentor-panel-heading"><div><span>CLASS SCHEDULE</span><h2>Live classes</h2><p>Provider links and schedule details configured by your institution.</p></div></div>{table(classes,[{key:"title",label:"Class"},{key:"batch_id",label:"Batch",format:row=>batchLabel(row.batch_id)},{key:"provider",label:"Provider",format:row=>titleCase(row.provider)},{key:"starts_at",label:"Starts",format:row=>dateLabel(row.starts_at,true)},{key:"status",label:"Status",format:row=>status(row.status)},{key:"join_url",label:"Join",format:row=>typeof row.join_url==="string"&&/^https:\/\//i.test(row.join_url)?<a className="mentor-join-link" href={row.join_url} target="_blank" rel="noopener noreferrer">Join class <ArrowRight size={13}/></a>:"Link unavailable"}])}</section>}
          {section === "Assessments" && <section className="mentor-panel"><div className="mentor-panel-heading"><div><span>LEARNING CHECKPOINTS</span><h2>Assessments</h2><p>Assessments published for your active batches.</p></div></div>{table(assessments,[{key:"title",label:"Assessment"},{key:"batch_id",label:"Batch",format:row=>batchLabel(row.batch_id)},{key:"assessment_type",label:"Type",format:row=>titleCase(row.assessment_type)},{key:"total_marks",label:"Total marks"},{key:"status",label:"Status",format:row=>status(row.status)},{key:"opens_at",label:"Opens",format:row=>dateLabel(row.opens_at,true)},{key:"closes_at",label:"Closes",format:row=>dateLabel(row.closes_at,true)}])}</section>}
          {section === "Submissions" && <section className="mentor-panel"><div className="mentor-panel-heading"><div><span>GRADING QUEUE</span><h2>Assessment submissions</h2><p>Only submissions for assessments in your active batches are listed.</p></div></div>{table(submissions,[{key:"assessment_id",label:"Assessment",format:row=>assessmentNames.get(String(row.assessment_id)) ?? "Assessment"},{key:"student_profile_id",label:"Learner reference",format:row=>String(row.student_profile_id ?? "—").slice(0,8)},{key:"status",label:"Status",format:row=>status(row.status)},{key:"submitted_at",label:"Submitted",format:row=>dateLabel(row.submitted_at,true)},{key:"marks_awarded",label:"Marks",format:row=>value(row,"marks_awarded")}])}
              {pendingSubmissions.length > 0 && <div className="mentor-grade-form"><div><span>ASSESSMENT REVIEW</span><h3>Grade a submission</h3><p>Enter marks and feedback. The server validates grading permissions and score limits.</p></div><label>Submission<select value={gradeSubmissionId} onChange={event=>setGradeSubmissionId(event.target.value)}><option value="">Choose a submission</option>{pendingSubmissions.map(row=><option key={String(row.id)} value={String(row.id)}>{assessmentNames.get(String(row.assessment_id)) ?? "Assessment"} · {String(row.student_profile_id ?? "").slice(0,8)}</option>)}</select></label><div className="mentor-grade-fields"><label>Marks awarded<input type="number" min="0" step="0.01" value={gradeMarks} onChange={event=>setGradeMarks(event.target.value)} placeholder="Enter marks"/></label><label>Feedback<textarea rows={3} value={gradeFeedback} onChange={event=>setGradeFeedback(event.target.value)} placeholder="Share feedback with the learner"/></label></div><button className="mentor-primary" disabled={savingGrade || !gradeSubmissionId || gradeMarks === "" || !Number.isFinite(Number(gradeMarks)) || Number(gradeMarks)<0} onClick={()=>void saveGrade()}>{savingGrade ? <LoaderCircle size={16} className="mentor-spin"/> : <CheckCircle2 size={16}/>} Save grade</button></div>}
            </section>}
        </>}
        <footer className="mentor-footer"><span>ETHICAL LEARNER MANAGEMENT OS</span><span>Private mentor workspace · Institution-scoped records</span></footer>
      </div>
    </main>
  </div>;
}
