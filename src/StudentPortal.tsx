import { useEffect, useState } from "react";
import type { ReactNode } from "react";
import { ArrowRight, Award, Bell, BookOpen, CalendarCheck, CheckCircle2, ChevronRight, CircleHelp, Clock3, FileText, GraduationCap, LayoutDashboard, LoaderCircle, LogOut, Menu, Receipt, ShieldCheck, Sparkles, Wallet, Video } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import { getSupabaseClient } from "./lib/supabase";

type Props={user:User;logout:()=>Promise<void>};
type Row=Record<string,string|number|null>;
export default function StudentPortal({user,logout}:Props){
  const [profile,setProfile]=useState<Row|null>(null);
  const [enrollments,setEnrollments]=useState<Row[]>([]);
  const [liveClasses,setLiveClasses]=useState<Row[]>([]);
  const [attendance,setAttendance]=useState<Row[]>([]);
  const [assessments,setAssessments]=useState<Row[]>([]);
  const [availableAssessments,setAvailableAssessments]=useState<Row[]>([]);
  const [selectedAssessmentId,setSelectedAssessmentId]=useState("");
  const [submissionText,setSubmissionText]=useState("");
  const [submitting,setSubmitting]=useState(false);
  const [submitError,setSubmitError]=useState("");
  const [submitNotice,setSubmitNotice]=useState("");
  const [invoices,setInvoices]=useState<Row[]>([]);
  const [installments,setInstallments]=useState<Row[]>([]);
  const [certificates,setCertificates]=useState<Row[]>([]);
  const [notifications,setNotifications]=useState<Row[]>([]);
  const [loading,setLoading]=useState(true);
  const [mobileOpen,setMobileOpen]=useState(false);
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
        const [e,a,s,f,c,n,lc]=await Promise.all([
          db.from("enrollments").select("id,batch_id,status,starts_at,ends_at").eq("student_profile_id",id).order("starts_at",{ascending:false}),
          db.from("attendance_records").select("id,session_id,status,marked_at").eq("student_profile_id",id).order("marked_at",{ascending:false}).limit(30),
          db.from("assessment_submissions").select("id,assessment_id,status,submitted_at,marks_awarded,feedback").eq("student_profile_id",id).order("submitted_at",{ascending:false}).limit(30),
          db.from("fee_invoices").select("id,invoice_number,total_minor,currency,status,due_date").eq("student_profile_id",id).order("created_at",{ascending:false}).limit(30),
          db.from("learner_certificates").select("id,certificate_number,title,status,issued_at,expires_at").eq("student_profile_id",id).order("created_at",{ascending:false}).limit(30),
          db.from("user_notifications").select("id,title,body,category,read_at,created_at").eq("recipient_user_id",user.id).order("created_at",{ascending:false}).limit(20),
          db.rpc("get_my_live_classes",{p_student_profile_id:id})
        ]);
        const failure=[e,a,s,f,c,n,lc].find(x=>x.error);if(failure?.error)throw failure.error;
        const invoiceIds=(f.data??[]).map(x=>x.id);
        const installmentRows=invoiceIds.length?await db.from("fee_invoice_installments").select("id,invoice_id,installment_no,label,amount_minor,paid_minor,due_date,status").in("invoice_id",invoiceIds).order("due_date"):{data:[],error:null};
        if(installmentRows.error)throw installmentRows.error;
        const batchIds=(e.data??[]).map(x=>x.batch_id);
        const av=batchIds.length?await db.from("assessments").select("id,institution_id,branch_id,batch_id,title,total_marks,opens_at,closes_at").in("batch_id",batchIds).eq("status","published").order("created_at",{ascending:false}):{data:[],error:null};
        if(av.error)throw av.error;
        if(active){setProfile(p.data as Row);setEnrollments((e.data??[]) as Row[]);setLiveClasses((lc.data??[]) as Row[]);setAttendance((a.data??[]) as Row[]);setAssessments((s.data??[]) as Row[]);setAvailableAssessments((av.data??[]) as Row[]);setInvoices((f.data??[]) as Row[]);setInstallments((installmentRows.data??[]) as Row[]);setCertificates((c.data??[]) as Row[]);setNotifications((n.data??[]) as Row[]);}
      }catch(cause){if(active)setError(cause instanceof Error?cause.message:"Could not load your student workspace.");}
      finally{if(active)setLoading(false);}
    }
    void load();return()=>{active=false;};
  },[user.id]);
  async function submitAssessment(){
    if(!profile||!selectedAssessmentId||!submissionText.trim())return;
    const selected=availableAssessments.find(a=>a.id===selectedAssessmentId);if(!selected)return;
    setSubmitting(true);setSubmitError("");setSubmitNotice("");
    try{
      const {error:e}=await getSupabaseClient().from("assessment_submissions").insert({
        institution_id:selected.institution_id,branch_id:selected.branch_id,assessment_id:selected.id,
        student_profile_id:profile.id,submission_text:submissionText.trim(),status:"submitted"
      });
      if(e)throw e;setSubmitNotice("Assessment submitted.");setSubmissionText("");setSelectedAssessmentId("");
    }catch(cause){setSubmitError(cause instanceof Error?cause.message:"Submission failed. Check the assessment window or whether you have already submitted.");}
    finally{setSubmitting(false);}
  }
  async function markRead(id:string){const {error:e}=await getSupabaseClient().from("user_notifications").update({read_at:new Date().toISOString()}).eq("id",id);if(e){setError(e.message);return;}setNotifications(old=>old.map(n=>n.id===id?{...n,read_at:new Date().toISOString()}:n));}
  const unreadCount=notifications.filter(n=>!n.read_at).length;
  const firstName=String(profile?.display_name??user.user_metadata?.display_name??"Learner").trim().split(/\s+/)[0]||"Learner";
  const today=new Intl.DateTimeFormat("en-IN",{weekday:"long",day:"numeric",month:"long"}).format(new Date());
  const formatDate=(value:unknown)=>{if(!value)return "—";const date=new Date(String(value));return Number.isNaN(date.getTime())?String(value):new Intl.DateTimeFormat("en-IN",{day:"numeric",month:"short",year:"numeric"}).format(date);};
  const formatMoney=(minor:unknown,currency:unknown)=>{const amount=Number(minor);if(!Number.isFinite(amount))return "—";try{return new Intl.NumberFormat("en-IN",{style:"currency",currency:String(currency||"INR").toUpperCase(),maximumFractionDigits:2}).format(amount/100);}catch{return `₹${(amount/100).toFixed(2)}`;}};
  const statusClass=(value:unknown)=>{const status=String(value??"").toLowerCase();return status.includes("paid")||status.includes("present")||status.includes("approved")||status.includes("completed")||status.includes("issued")?"positive":status.includes("pending")||status.includes("submitted")||status.includes("scheduled")?"pending":status.includes("absent")||status.includes("overdue")||status.includes("rejected")?"negative":"neutral";};
  const navItems=[{id:"overview",label:"Overview",Icon:LayoutDashboard},{id:"learning",label:"My learning",Icon:BookOpen},{id:"live-classes",label:"Live classes",Icon:Video},{id:"assessments",label:"Assessments",Icon:FileText},{id:"attendance",label:"Attendance",Icon:CalendarCheck},{id:"payments",label:"Fees & payments",Icon:Wallet},{id:"certificates",label:"Certificates",Icon:Award},{id:"notifications",label:"Notifications",Icon:Bell}];
  const scrollTo=(id:string)=>{document.getElementById(id)?.scrollIntoView({behavior:"smooth",block:"start"});setMobileOpen(false);};
  const empty=(title:string,description:string)=><div className="student-empty"><span className="student-empty-icon"><Sparkles size={19}/></span><strong>{title}</strong><p>{description}</p></div>;
  const sectionHead=(eyebrow:string,title:string,detail:string)=><div className="student-section-head"><div><span>{eyebrow}</span><h2>{title}</h2><p>{detail}</p></div></div>;
  const table=(headers:string[],rows:Row[],render:(row:Row)=>ReactNode,keyName="id")=><div className="student-table-wrap"><table className="student-table"><thead><tr>{headers.map(h=><th key={h}>{h}</th>)}</tr></thead><tbody>{rows.map((row,index)=><tr key={String(row[keyName]??index)}>{render(row)}</tr>)}</tbody></table></div>;
  return <main className="student-app">
    <aside className={`student-sidebar ${mobileOpen?"student-sidebar-open":""}`}>
      <div className="student-brand"><span className="student-brand-mark"><GraduationCap size={21}/></span><span><strong>ETHICAL LEARNER</strong><small>STUDENT SPACE</small></span></div>
      <div className="student-profile-mini"><span className="student-avatar">{firstName.slice(0,1).toUpperCase()}</span><span><strong>{String(profile?.display_name??user.user_metadata?.display_name??"Learner")}</strong><small>Student account</small></span><span className="student-online-dot"/></div>
      <nav className="student-nav" aria-label="Student navigation"><span className="student-nav-label">YOUR WORKSPACE</span>{navItems.map(({id,label,Icon},i)=><button key={id} className={i===0?"student-nav-active":""} onClick={()=>scrollTo(id)}><Icon size={17}/><span>{label}</span>{id==="notifications"&&unreadCount>0?<small>{unreadCount}</small>:null}</button>)}</nav>
      <div className="student-sidebar-bottom"><div className="student-support"><span><CircleHelp size={17}/></span><strong>Need a hand?</strong><p>Reach out to your institution for help with your account or classes.</p></div><button className="student-logout" onClick={()=>void logout()}><LogOut size={16}/> Sign out</button><small className="student-sidebar-foot">SECURE STUDENT WORKSPACE</small></div>
    </aside>
    <div className="student-main">
      <header className="student-topbar"><div><button className="student-mobile-menu" aria-label="Open navigation" onClick={()=>setMobileOpen(v=>!v)}><Menu size={19}/></button><span className="student-breadcrumb">Student space</span><ChevronRight size={14}/><strong>Overview</strong></div><div className="student-top-actions"><span className="student-secure-tag"><ShieldCheck size={14}/> Private workspace</span><button className="student-notification-button" aria-label="Go to notifications" onClick={()=>scrollTo("notifications")}><Bell size={18}/>{unreadCount>0&&<i/>}</button><button className="student-top-avatar" aria-label="Sign out" title="Sign out" onClick={()=>void logout()}>{firstName.slice(0,1).toUpperCase()}</button></div></header>
      <div className="student-content">
        <section className="student-welcome" id="overview"><div className="student-welcome-copy"><span className="student-eyebrow"><Sparkles size={13}/> YOUR LEARNING, IN ONE PLACE</span><h1>Good to see you, {firstName}<span>.</span></h1><p>Keep track of your learning journey, upcoming work and progress.</p><div className="student-welcome-meta"><span><CalendarCheck size={14}/>{today}</span><span><span className="student-live-dot"/> Your personal workspace</span></div></div><div className="student-welcome-art" aria-hidden="true"><div className="student-art-orbit student-orbit-one"/><div className="student-art-orbit student-orbit-two"/><div className="student-art-book"><BookOpen size={48}/></div><span className="student-art-star star-one">✦</span><span className="student-art-star star-two">✧</span></div></section>
        {error&&<div className="student-alert" role="alert">{error}</div>}
        {loading?<div className="student-loading"><LoaderCircle className="spin" size={23}/> Preparing your learning space…</div>:profile&&<>
          <section className="student-stats-grid" aria-label="Your learning summary">
            {[{Icon:BookOpen,label:"Enrolments",value:enrollments.length,foot:"Your active learning batches",tone:"violet"},{Icon:CalendarCheck,label:"Attendance",value:attendance.length,foot:"Recorded attendance entries",tone:"blue"},{Icon:FileText,label:"Submissions",value:assessments.length,foot:"Assessment work submitted",tone:"amber"},{Icon:Wallet,label:"Fee invoices",value:invoices.length,foot:"Your fee statements",tone:"green"}].map(({Icon,label,value,foot,tone})=><article className="student-stat-card" key={label}><span className={`student-stat-icon ${tone}`}><Icon size={18}/></span><div><small>{label}</small><strong>{value}</strong><span>{foot}</span></div></article>)}
          </section>
          <section className="student-section" id="learning">{sectionHead("LEARNING SPACE","My enrolments","Your courses and batches in one view")}
            <article className="student-panel">{enrollments.length?table(["Batch","Status","Starts","Ends"],enrollments,row=><><td><strong className="student-primary-cell">{String(row.batch_id??"—").slice(0,12)}</strong></td><td><span className={`student-status ${statusClass(row.status)}`}>{String(row.status??"—")}</span></td><td>{formatDate(row.starts_at)}</td><td>{formatDate(row.ends_at)}</td></>):empty("Your learning journey starts here","Your institution has not linked a batch to your account yet. Once you're enrolled, your learning details will appear here.")}</article>
          </section>
          <section className="student-section" id="live-classes">{sectionHead("LIVE LEARNING","Live classes","Upcoming and currently live sessions in your active enrolled batches")}
            <article className="student-panel">{liveClasses.length?table(["Class","Batch","Starts","Ends","Status","Join"],liveClasses,row=>{const joinUrl=typeof row.join_url==="string"&&/^https:\/\//i.test(row.join_url)?row.join_url:null;return <><td><strong className="student-primary-cell">{String(row.title??"Live class")}</strong><small>{String(row.provider??"External").replaceAll("_"," ")}</small></td><td>{String(row.batch_code??"—")} · {String(row.batch_name??"")}</td><td>{new Date(String(row.starts_at)).toLocaleString("en-IN",{day:"2-digit",month:"short",hour:"2-digit",minute:"2-digit"})}</td><td>{new Date(String(row.ends_at)).toLocaleString("en-IN",{day:"2-digit",month:"short",hour:"2-digit",minute:"2-digit"})}</td><td><span className={`student-status ${statusClass(row.status)}`}>{String(row.status??"—")}</span></td><td>{joinUrl?<a className="student-join-link" href={joinUrl} target="_blank" rel="noopener noreferrer">Join class <ArrowRight size={13}/></a>:"Link unavailable"}</td></>; }):empty("No upcoming live classes","Sessions scheduled for your active enrolled batches will appear here.")}</article>
          </section>
          <section className="student-section" id="assessments">{sectionHead("STAY ON TRACK","Assessments","Published work and the submissions you've completed")}
            <div className="student-feature-grid"><article className="student-panel student-assessment-panel"><div className="student-panel-heading"><span className="student-panel-icon purple"><FileText size={18}/></span><div><h3>Available assessments</h3><p>{availableAssessments.length} published in your enrolled batches</p></div></div>
              {submitError&&<div className="student-inline-error" role="alert">{submitError}</div>}{submitNotice&&<div className="student-inline-success" role="status">{submitNotice}</div>}
              {availableAssessments.length>0?<div className="student-submit-form"><label>Choose an assessment<select value={selectedAssessmentId} onChange={e=>setSelectedAssessmentId(e.target.value)}><option value="">Select assessment</option>{availableAssessments.map(a=><option key={String(a.id)} value={String(a.id)}>{String(a.title)} · {String(a.total_marks)} marks</option>)}</select></label><label>Your submission<textarea rows={5} value={submissionText} onChange={e=>setSubmissionText(e.target.value)} maxLength={20000} placeholder="Write your answer here…"/></label><button disabled={submitting||!selectedAssessmentId||!submissionText.trim()} onClick={()=>void submitAssessment()}>{submitting?<LoaderCircle className="spin" size={15}/>:<ArrowRight size={15}/>} Submit assessment</button><small>Text submission only. One submission per assessment; attachments and resubmission are not enabled.</small></div>:empty("You're all caught up","No assessments have been published for your enrolled batches yet. New work will appear here when it's assigned.")}</article>
              <article className="student-panel student-submissions-panel"><div className="student-panel-heading"><span className="student-panel-icon blue"><CheckCircle2 size={18}/></span><div><h3>My submissions</h3><p>Your submitted assessment work</p></div><strong className="student-count-pill">{assessments.length}</strong></div>
                {assessments.length?table(["Assessment","Status","Submitted","Marks"],assessments,row=><><td><strong className="student-primary-cell">{String(row.assessment_id??"—").slice(0,12)}</strong></td><td><span className={`student-status ${statusClass(row.status)}`}>{String(row.status??"—")}</span></td><td>{formatDate(row.submitted_at)}</td><td>{row.marks_awarded===null||row.marks_awarded===undefined?"Pending":String(row.marks_awarded)}</td></>):empty("Nothing submitted yet","When you submit an assessment, its status, marks and feedback will be shown here.")}</article></div>
          </section>
          <section className="student-section" id="attendance">{sectionHead("YOUR PARTICIPATION","Attendance","A record of your attended learning sessions")}
            <article className="student-panel">{attendance.length?table(["Session","Status","Marked on"],attendance,row=><><td><strong className="student-primary-cell">{String(row.session_id??"—").slice(0,14)}</strong></td><td><span className={`student-status ${statusClass(row.status)}`}>{String(row.status??"—")}</span></td><td>{formatDate(row.marked_at)}</td></>):empty("No attendance records yet","Your attendance history will show here after your institution marks a session.")}</article>
          </section>
          <section className="student-section" id="payments">{sectionHead("PAYMENT OVERVIEW","Fees & payments","Your invoices and scheduled instalments")}
            <div className="student-feature-grid"><article className="student-panel"><div className="student-panel-heading"><span className="student-panel-icon green"><Receipt size={18}/></span><div><h3>Fee invoices</h3><p>Statements shared with your account</p></div></div>
              {invoices.length?table(["Invoice","Total","Status","Due date"],invoices,row=><><td><strong className="student-primary-cell">{String(row.invoice_number??"—")}</strong></td><td>{formatMoney(row.total_minor,row.currency)}</td><td><span className={`student-status ${statusClass(row.status)}`}>{String(row.status??"—")}</span></td><td>{formatDate(row.due_date)}</td></>):empty("No invoices to show","Your fee invoices will appear here when they're issued by your institution.")}</article>
              <article className="student-panel"><div className="student-panel-heading"><span className="student-panel-icon amber"><Clock3 size={18}/></span><div><h3>Instalment schedule</h3><p>{installments.length} scheduled payments</p></div></div>
                {installments.length?table(["Instalment","Due date","Amount","Paid","Status"],installments,row=><><td><strong className="student-primary-cell">{String(row.label??row.installment_no??"—")}</strong><small className="student-table-sub">{String(invoices.find(invoice=>invoice.id===row.invoice_id)?.invoice_number??"Invoice")}</small></td><td>{formatDate(row.due_date)}</td><td>{formatMoney(row.amount_minor,"INR")}</td><td>{formatMoney(row.paid_minor,"INR")}</td><td><span className={`student-status ${statusClass(row.status)}`}>{String(row.status??"—")}</span></td></>):empty("No instalments scheduled","Any payment plan linked to your invoices will be listed here.")}</article></div>
          </section>
          <section className="student-section" id="certificates">{sectionHead("ACHIEVEMENTS","Certificates","Your earned and issued certificates")}
            <article className="student-panel">{certificates.length?table(["Certificate","Title","Status","Issued"],certificates,row=><><td><strong className="student-primary-cell">{String(row.certificate_number??"—")}</strong></td><td>{String(row.title??"—")}</td><td><span className={`student-status ${statusClass(row.status)}`}>{String(row.status??"—")}</span></td><td>{formatDate(row.issued_at)}</td></>):empty("Your achievements will live here","Certificates issued to you by your institution will be available in this section.")}</article>
          </section>
          <section className="student-section" id="notifications">{sectionHead("STAY CONNECTED","Notifications","Private updates and messages from your institution")}
            <article className="student-panel student-inbox-panel">{notifications.length?notifications.map(n=><div className={`student-inbox-row ${!n.read_at?"unread":""}`} key={String(n.id)}><span className="student-inbox-icon"><Bell size={17}/></span><div className="student-inbox-copy"><strong>{String(n.title)}</strong><p>{String(n.body)}</p><small>{String(n.category??"Update")} · {formatDate(n.created_at)}</small></div>{!n.read_at&&<button onClick={()=>void markRead(String(n.id))}>Mark as read</button>}</div>):empty("You're all caught up","There are no new messages right now. Important updates from your institution will appear here.")}</article>
          </section>
        </>}
        <footer className="student-footer"><span>ETHICAL LEARNER <i>·</i> STUDENT SPACE</span><span><ShieldCheck size={13}/> Your learning data is private and secure</span></footer>
      </div>
    </div>
  </main>;
}
