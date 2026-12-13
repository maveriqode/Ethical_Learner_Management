import { useEffect,useState } from "react";
import { Activity,BookOpen,CalendarClock,ClipboardCheck,LoaderCircle,LogOut,Users } from "lucide-react";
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
  useEffect(()=>{
    let active=true;
    async function load(){
      setLoading(true);setError("");
      try{
        const db=getSupabaseClient();
        const a=await db.from("mentor_assignments").select("id,batch_id,institution_id,branch_id,status,starts_at,ends_at").eq("mentor_user_id",user.id).eq("status","active").order("starts_at",{ascending:false});
        if(a.error)throw a.error;
        const ids=(a.data??[]).map(x=>x.batch_id);
        if(!ids.length){if(active){setAssignments([]);setBatches([]);setSessions([]);setClasses([]);setAssessments([]);setSubmissions([]);}return;}
        const [b,s,l,as,sub]=await Promise.all([
          db.from("batches").select("id,code,display_name,status,branch_id").in("id",ids),
          db.from("attendance_sessions").select("id,batch_id,session_date,starts_at,ends_at,status").in("batch_id",ids).order("session_date",{ascending:false}).limit(50),
          db.from("live_class_sessions").select("id,batch_id,title,starts_at,ends_at,status,provider").in("batch_id",ids).order("starts_at",{ascending:false}).limit(50),
          db.from("assessments").select("id,batch_id,title,assessment_type,total_marks,status,opens_at,closes_at").in("batch_id",ids).order("created_at",{ascending:false}).limit(50),
          db.from("assessment_submissions").select("id,assessment_id,student_profile_id,status,submitted_at,marks_awarded").in("branch_id",Array.from(new Set((a.data??[]).map(x=>x.branch_id)))).order("submitted_at",{ascending:false}).limit(50)
        ]);
        const fail=[b,s,l,as,sub].find(x=>x.error);if(fail?.error)throw fail.error;
        if(active){setAssignments(a.data??[]);setBatches((b.data??[]) as Row[]);setSessions((s.data??[]) as Row[]);setClasses((l.data??[]) as Row[]);setAssessments((as.data??[]) as Row[]);setSubmissions((sub.data??[]) as Row[]);}
      }catch(cause){if(active)setError(cause instanceof Error?cause.message:"Could not load mentor workspace.");}
      finally{if(active)setLoading(false);}
    }
    void load();return()=>{active=false;};
  },[user.id]);
  const table=(title:string,rows:Row[],cols:string[])=><section className="academic-card"><div className="academic-card-head"><div><h2>{title}</h2><p>{rows.length} records</p></div></div><div className="academic-table-wrap"><table><thead><tr>{cols.map(c=><th key={c}>{c.replaceAll("_"," ")}</th>)}</tr></thead><tbody>{rows.map((r,i)=><tr key={String(r.id??i)}>{cols.map(c=><td key={c}>{r[c]===null||r[c]===undefined?"—":String(r[c])}</td>)}</tr>)}</tbody></table>{!rows.length&&<p className="academic-no-data">No records available yet.</p>}</div></section>;
  return <main className="academic-workspace">
    <header className="academic-heading"><div><p className="eyebrow">MENTOR PORTAL</p><h1>Welcome, {user.email??"Mentor"}</h1><p>Your assigned batches, sessions and learner assessment activity.</p></div><button className="academic-secondary" onClick={()=>void logout()}><LogOut size={15}/> Sign out</button></header>
    {error&&<div className="academic-alert academic-error" role="alert">{error}</div>}
    {loading?<div className="academic-empty"><LoaderCircle className="spin" size={24}/> Loading assigned batches…</div>:<>
      <div className="stat-grid">{[{Icon:Users,label:"Assigned batches",value:batches.length},{Icon:CalendarClock,label:"Attendance sessions",value:sessions.length},{Icon:BookOpen,label:"Assessments",value:assessments.length},{Icon:ClipboardCheck,label:"Submissions",value:submissions.length}].map(({Icon,label,value})=><article className="stat-card" key={label}><div className="stat-top"><span>{label}</span><i className="blue"><Icon size={17}/></i></div><strong className="stat-value">{value}</strong></article>)}</div>
      {table("My batches",batches,["code","display_name","status","branch_id"])}
      {table("Attendance sessions",sessions,["session_date","batch_id","starts_at","ends_at","status"])}
      {table("Live classes",classes,["title","batch_id","provider","starts_at","ends_at","status"])}
      {table("Assessments",assessments,["title","assessment_type","total_marks","status","opens_at","closes_at"])}
      {table("Recent submissions",submissions,["assessment_id","student_profile_id","status","submitted_at","marks_awarded"])}
    </>}
  </main>;
}
