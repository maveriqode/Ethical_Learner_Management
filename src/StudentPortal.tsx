import { useEffect, useState } from "react";
import { Activity, BadgeCheck, Bell, BookOpen, CalendarCheck, CreditCard, GraduationCap, LoaderCircle, LogOut } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import { getSupabaseClient } from "./lib/supabase";

type Props={user:User;logout:()=>Promise<void>};
type Row=Record<string,string|number|null>;
export default function StudentPortal({user,logout}:Props){
  const [profile,setProfile]=useState<Row|null>(null);
  const [enrollments,setEnrollments]=useState<Row[]>([]);
  const [attendance,setAttendance]=useState<Row[]>([]);
  const [assessments,setAssessments]=useState<Row[]>([]);
  const [invoices,setInvoices]=useState<Row[]>([]);
  const [certificates,setCertificates]=useState<Row[]>([]);
  const [notifications,setNotifications]=useState<Row[]>([]);
  const [loading,setLoading]=useState(true);
  const [error,setError]=useState("");
  useEffect(()=>{
    let active=true;
    async function load(){
      setLoading(true);setError("");
      try{
        const db=getSupabaseClient();
        const p=await db.from("student_profiles").select("id,institution_id,branch_id,display_name,status").eq("user_id",user.id).limit(1).maybeSingle();
        if(p.error)throw p.error;if(!p.data)throw new Error("Your student profile is not linked yet. Contact your institution administrator.");
        const id=p.data.id;
        const [e,a,s,f,c,n]=await Promise.all([
          db.from("enrollments").select("id,batch_id,status,starts_at,ends_at").eq("student_profile_id",id).order("starts_at",{ascending:false}),
          db.from("attendance_records").select("id,session_id,status,marked_at").eq("student_profile_id",id).order("marked_at",{ascending:false}).limit(30),
          db.from("assessment_submissions").select("id,assessment_id,status,submitted_at,marks_awarded,feedback").eq("student_profile_id",id).order("submitted_at",{ascending:false}).limit(30),
          db.from("fee_invoices").select("id,invoice_number,total_minor,currency,status,due_date").eq("student_profile_id",id).order("created_at",{ascending:false}).limit(30),
          db.from("learner_certificates").select("id,certificate_number,title,status,issued_at,expires_at").eq("student_profile_id",id).order("created_at",{ascending:false}).limit(30),
          db.from("user_notifications").select("id,title,body,category,read_at,created_at").eq("recipient_user_id",user.id).order("created_at",{ascending:false}).limit(20)
        ]);
        const failure=[e,a,s,f,c,n].find(x=>x.error);if(failure?.error)throw failure.error;
        if(active){setProfile(p.data as Row);setEnrollments((e.data??[]) as Row[]);setAttendance((a.data??[]) as Row[]);setAssessments((s.data??[]) as Row[]);setInvoices((f.data??[]) as Row[]);setCertificates((c.data??[]) as Row[]);setNotifications((n.data??[]) as Row[]);}
      }catch(cause){if(active)setError(cause instanceof Error?cause.message:"Could not load your student workspace.");}
      finally{if(active)setLoading(false);}
    }
    void load();return()=>{active=false;};
  },[user.id]);
  async function markRead(id:string){const {error:e}=await getSupabaseClient().from("user_notifications").update({read_at:new Date().toISOString()}).eq("id",id);if(e){setError(e.message);return;}setNotifications(old=>old.map(n=>n.id===id?{...n,read_at:new Date().toISOString()}:n));}
  const card=(title:string,rows:Row[],cols:string[])=><section className="academic-card"><div className="academic-card-head"><div><h2>{title}</h2><p>{rows.length} records</p></div></div><div className="academic-table-wrap"><table><thead><tr>{cols.map(c=><th key={c}>{c.replaceAll("_"," ")}</th>)}</tr></thead><tbody>{rows.map((r,i)=><tr key={String(r.id??i)}>{cols.map(c=><td key={c}>{r[c]===null||r[c]===undefined?"—":String(r[c])}</td>)}</tr>)}</tbody></table>{!rows.length&&<p className="academic-no-data">No records available yet.</p>}</div></section>;
  return <main className="academic-workspace">
    <header className="academic-heading"><div><p className="eyebrow">STUDENT PORTAL</p><h1>Welcome, {String(profile?.display_name??user.email??"Learner")}</h1><p>Your personal learning, attendance and fee workspace.</p></div><button className="academic-secondary" onClick={()=>void logout()}><LogOut size={15}/> Sign out</button></header>
    {error&&<div className="academic-alert academic-error" role="alert">{error}</div>}
    {loading?<div className="academic-empty"><LoaderCircle className="spin" size={24}/> Loading your student workspace…</div>:profile&&<>
      <div className="stat-grid">
        {[
          {Icon:GraduationCap,label:"Enrolments",value:enrollments.length},
          {Icon:CalendarCheck,label:"Attendance records",value:attendance.length},
          {Icon:BookOpen,label:"Submissions",value:assessments.length},
          {Icon:CreditCard,label:"Invoices",value:invoices.length},
          {Icon:BadgeCheck,label:"Certificates",value:certificates.length},
          {Icon:Bell,label:"Unread notifications",value:notifications.filter(n=>!n.read_at).length}
        ].map(({Icon,label,value})=><article className="stat-card" key={label}><div className="stat-top"><span>{label}</span><i className="blue"><Icon size={17}/></i></div><strong className="stat-value">{value}</strong></article>)}
      </div>
      {card("My enrolments",enrollments,["batch_id","status","starts_at","ends_at"])}
      {card("My attendance",attendance,["session_id","status","marked_at"])}
      {card("Assessment submissions",assessments,["assessment_id","status","submitted_at","marks_awarded","feedback"])}
      {card("Fee invoices",invoices,["invoice_number","total_minor","currency","status","due_date"])}
      {card("Certificates",certificates,["certificate_number","title","status","issued_at"])}
      <section className="academic-card"><div className="academic-card-head"><div><h2>Notifications</h2><p>Your private inbox</p></div></div>{notifications.map(n=><article className="academic-notice-row" key={String(n.id)}><div><strong>{String(n.title)}</strong><p>{String(n.body)}</p><small>{String(n.category)} · {String(n.created_at)}</small></div>{!n.read_at&&<button className="academic-secondary" onClick={()=>void markRead(String(n.id))}>Mark read</button>}</article>)}{!notifications.length&&<p className="academic-no-data">No notifications yet.</p>}</section>
    </>}
  </main>;
}
