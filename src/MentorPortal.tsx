import { useEffect,useState } from "react";
import { BookOpen,CalendarClock,ClipboardCheck,LoaderCircle,LogOut,Users } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import { getSupabaseClient } from "./lib/supabase";
type Props={user:User;logout:()=>Promise<void>};
type Row=Record<string,string|number|null>;
export default function MentorPortal({user,logout}:Props){
  const [assignments,setAssignments]=useState<Row[]>([]);
  const [batches,setBatches]=useState<Row[]>([]);
  const [sessions,setSessions]=useState<Row[]>([]);
  const [classes,setClasses]=useState<Row[]>([]);
  const [assessments,setAssessments]=useState<Row[]>([]);
  const [submissions,setSubmissions]=useState<Row[]>([]);
  const [loading,setLoading]=useState(true);
  const [error,setError]=useState("");
  const [gradeSubmissionId,setGradeSubmissionId]=useState("");
  const [gradeMarks,setGradeMarks]=useState("");
  const [gradeFeedback,setGradeFeedback]=useState("");
  const [savingGrade,setSavingGrade]=useState(false);
  const [notice,setNotice]=useState("");
  useEffect(()=>{
    let active=true;
    async function load(){
      setLoading(true);setError("");
      try{
        const db=getSupabaseClient();
        const a=await db.from("mentor_assignments").select("id,batch_id,institution_id,branch_id,status,starts_at,ends_at").eq("mentor_user_id",user.id).eq("status","active").order("starts_at",{ascending:false});
        if(a.error)throw a.error;
        const now=Date.now();
        const currentAssignments=(a.data??[]).filter(x=>Date.parse(x.starts_at)<=now&&(!x.ends_at||Date.parse(x.ends_at)>now));
        const ids=currentAssignments.map(x=>x.batch_id);
        if(!ids.length){if(active){setAssignments([]);setBatches([]);setSessions([]);setClasses([]);setAssessments([]);setSubmissions([]);}return;}
        const [b,s,l,as,sub]=await Promise.all([
          db.from("batches").select("id,code,display_name,status,branch_id").in("id",ids),
          db.from("attendance_sessions").select("id,batch_id,session_date,starts_at,ends_at,status").in("batch_id",ids).order("session_date",{ascending:false}).limit(50),
          db.from("live_class_sessions").select("id,batch_id,title,starts_at,ends_at,status,provider").in("batch_id",ids).order("starts_at",{ascending:false}).limit(50),
          db.from("assessments").select("id,batch_id,title,assessment_type,total_marks,status,opens_at,closes_at").in("batch_id",ids).order("created_at",{ascending:false}).limit(50),
          db.from("assessment_submissions").select("id,assessment_id,student_profile_id,status,submitted_at,marks_awarded").in("branch_id",Array.from(new Set((a.data??[]).map(x=>x.branch_id)))).order("submitted_at",{ascending:false}).limit(50)
        ]);
        const fail=[b,s,l,as,sub].find(x=>x.error);if(fail?.error)throw fail.error;
        if(active){setAssignments(currentAssignments);setBatches((b.data??[]) as Row[]);setSessions((s.data??[]) as Row[]);setClasses((l.data??[]) as Row[]);setAssessments((as.data??[]) as Row[]);setSubmissions((sub.data??[]) as Row[]);}
      }catch(cause){if(active)setError(cause instanceof Error?cause.message:"Could not load mentor workspace.");}
      finally{if(active)setLoading(false);}
    }
    void load();return()=>{active=false;};
  },[user.id]);
  async function saveGrade(){
    if(!gradeSubmissionId||gradeMarks==="")return;setSavingGrade(true);setError("");setNotice("");
    try{
      const {error:e}=await getSupabaseClient().rpc("grade_assessment_submission",{p_submission_id:gradeSubmissionId,p_marks_awarded:Number(gradeMarks),p_feedback:gradeFeedback||null});
      if(e)throw e;setNotice("Submission graded.");setGradeSubmissionId("");setGradeMarks("");setGradeFeedback("");
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not grade this submission.");}
    finally{setSavingGrade(false);}
  }
  const table=(title:string,rows:Row[],cols:string[])=><section className="academic-card"><div className="academic-card-head"><div><h2>{title}</h2><p>{rows.length} records</p></div></div><div className="academic-table-wrap"><table><thead><tr>{cols.map(c=><th key={c}>{c.replaceAll("_"," ")}</th>)}</tr></thead><tbody>{rows.map((r,i)=><tr key={String(r.id??i)}>{cols.map(c=><td key={c}>{r[c]===null||r[c]===undefined?"—":String(r[c])}</td>)}</tr>)}</tbody></table>{!rows.length&&<p className="academic-no-data">No records available yet.</p>}</div></section>;
  return <main className="academic-workspace">
    <header className="academic-heading"><div><p className="eyebrow">MENTOR PORTAL</p><h1>Welcome, {user.email??"Mentor"}</h1><p>Your assigned batches, sessions and learner assessment activity.</p></div><button className="academic-secondary" onClick={()=>void logout()}><LogOut size={15}/> Sign out</button></header>
    {error&&<div className="academic-alert academic-error" role="alert">{error}</div>}{notice&&<div className="academic-alert" role="status">{notice}</div>}
    {loading?<div className="academic-empty"><LoaderCircle className="spin" size={24}/> Loading assigned batches…</div>:<>
      <div className="stat-grid">{[{Icon:Users,label:"Active assignments",value:assignments.length},{Icon:CalendarClock,label:"Attendance sessions",value:sessions.length},{Icon:BookOpen,label:"Assessments",value:assessments.length},{Icon:ClipboardCheck,label:"Submissions",value:submissions.length}].map(({Icon,label,value})=><article className="stat-card" key={label}><div className="stat-top"><span>{label}</span><i className="blue"><Icon size={17}/></i></div><strong className="stat-value">{value}</strong></article>)}</div>
      {table("My batches",batches,["code","display_name","status","branch_id"])}
      {table("Attendance sessions",sessions,["session_date","batch_id","starts_at","ends_at","status"])}
      {table("Live classes",classes,["title","batch_id","provider","starts_at","ends_at","status"])}
      {table("Assessments",assessments,["title","assessment_type","total_marks","status","opens_at","closes_at"])}
      <section className="academic-card"><div className="academic-card-head"><div><h2>Recent submissions</h2><p>{submissions.length} submissions in assigned batches</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Assessment</th><th>Learner</th><th>Status</th><th>Submitted</th><th>Marks</th></tr></thead><tbody>{submissions.map(row=><tr key={String(row.id)}><td>{String(row.assessment_id).slice(0,8)}…</td><td>{String(row.student_profile_id).slice(0,8)}…</td><td>{String(row.status)}</td><td>{String(row.submitted_at)}</td><td>{row.marks_awarded===null?"—":String(row.marks_awarded)}</td></tr>)}</tbody></table>{!submissions.length&&<p className="academic-no-data">No submissions available.</p>}</div>
        {submissions.some(row=>["submitted","late","returned"].includes(String(row.status)))&&<div className="academic-form"><h3>Grade a submission</h3><label>Submission<select value={gradeSubmissionId} onChange={e=>setGradeSubmissionId(e.target.value)}><option value="">Select submission</option>{submissions.filter(row=>["submitted","late","returned"].includes(String(row.status))).map(row=><option key={String(row.id)} value={String(row.id)}>{String(row.assessment_id).slice(0,8)} · {String(row.student_profile_id).slice(0,8)}</option>)}</select></label><label>Marks awarded<input type="number" min="0" step="0.01" value={gradeMarks} onChange={e=>setGradeMarks(e.target.value)}/></label><label>Feedback<textarea rows={3} value={gradeFeedback} onChange={e=>setGradeFeedback(e.target.value)}/></label><button className="academic-primary" disabled={savingGrade||!gradeSubmissionId||gradeMarks===""} onClick={()=>void saveGrade()}>{savingGrade?<LoaderCircle className="spin" size={15}/>:null} Save grade</button></div>}
      </section>
    </>}
  </main>;
}
