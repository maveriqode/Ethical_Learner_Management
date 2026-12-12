import { useState } from "react";
import { Activity, ArrowUpRight, Bell, BookOpen, CalendarDays, CheckCircle2, ChevronDown, ChevronRight, ClipboardCheck, CreditCard, FileBadge, FileText, GraduationCap, LayoutDashboard, LifeBuoy, Menu, MessageSquare, MoreHorizontal, Plus, Search, Settings2, ShieldCheck, Users, Video, Wallet, X, Clock3 } from "lucide-react";

const groups = [
  { name: "Workspace", items: [["Overview", LayoutDashboard], ["Admissions", FileText], ["Learners", GraduationCap], ["Courses & batches", BookOpen], ["Mentors & staff", Users]] },
  { name: "Operations", items: [["Attendance", ClipboardCheck], ["Assessments", CheckCircle2], ["Fees & finance", Wallet], ["Live classes", Video], ["Certificates", FileBadge], ["Communication", MessageSquare]] },
  { name: "Insights", items: [["Reports", Activity]] },
] as const;
const descriptions: Record<string,string> = {
  Admissions:"Manage enquiries, applications and admission decisions.",
  Learners:"Learner profiles, enrolments and progress.",
  "Courses & batches":"Organise courses, cohorts and mentor assignments.",
  "Mentors & staff":"Manage staff profiles, memberships and responsibilities.",
  Attendance:"Plan sessions and review attendance records.",
  Assessments:"Assignments, assessments, submissions and results.",
  "Fees & finance":"Invoices, fee plans and payment reconciliation.",
  "Live classes":"Schedule classes and manage secure joining.",
  Certificates:"Review eligibility, issue and verify certificates.",
  Communication:"Keep institution communication organised.",
  Reports:"Explore academic, operational and finance reports.",
  Settings:"Manage institution configuration and access controls.",
};
const stats = [
  { label:"Active learners", icon:GraduationCap, tone:"violet", note:"Learner directory" },
  { label:"New applications", icon:FileText, tone:"blue", note:"Admissions pipeline" },
  { label:"Attendance today", icon:ClipboardCheck, tone:"green", note:"Today's sessions" },
  { label:"Fees collected", icon:CreditCard, tone:"amber", note:"Current period" },
];

export default function App() {
  const [active,setActive] = useState("Overview");
  const [mobileOpen,setMobileOpen] = useState(false);
  const today = new Intl.DateTimeFormat("en-IN",{weekday:"long",day:"numeric",month:"long",year:"numeric"}).format(new Date());
  const go = (label:string) => { setActive(label); setMobileOpen(false); };
  const isHome = active === "Overview";
  return <div className="app-shell">
    {mobileOpen && <button className="mobile-scrim" aria-label="Close navigation" onClick={()=>setMobileOpen(false)} />}
    <aside className={`sidebar ${mobileOpen?"sidebar-open":""}`}>
      <div className="brand"><div className="brand-mark"><GraduationCap size={22}/></div><div className="brand-copy"><strong>ETHICAL LEARNER</strong><span>MANAGEMENT OS</span></div><button className="icon-button sidebar-close" onClick={()=>setMobileOpen(false)} aria-label="Close menu"><X size={18}/></button></div>
      <div className="workspace-switcher"><div className="workspace-avatar">EL</div><div className="workspace-copy"><strong>Institution workspace</strong><span>Workspace preview</span></div><ChevronDown size={15}/></div>
      <nav className="side-nav" aria-label="Main navigation">{groups.map(group=><div className="nav-group" key={group.name}><p className="nav-label">{group.name}</p>{group.items.map(([label,Icon])=><button key={label} onClick={()=>go(label)} className={`nav-item ${active===label?"nav-item-active":""}`}><Icon size={17}/><span>{label}</span>{label==="Admissions"&&<i className="nav-dot"/>}</button>)}</div>)}</nav>
      <div className="sidebar-bottom"><button className="nav-item" onClick={()=>go("Settings")}><Settings2 size={17}/><span>Settings</span></button><div className="help-card"><LifeBuoy size={18}/><div><strong>Need a hand?</strong><span>Help centre & support</span></div><ChevronRight size={15}/></div><div className="profile-row"><div className="profile-avatar">EL</div><div className="profile-copy"><strong>Workspace admin</strong><span>Preview account</span></div><MoreHorizontal size={18}/></div></div>
    </aside>
    <main className="main-panel">
      <header className="topbar"><div className="topbar-left"><button className="icon-button mobile-menu" onClick={()=>setMobileOpen(true)} aria-label="Open navigation"><Menu size={20}/></button><div className="breadcrumb"><span>Workspace</span><ChevronRight size={14}/><strong>{active}</strong></div></div><div className="topbar-actions"><label className="search-box"><Search size={16}/><input placeholder="Search anything..." aria-label="Search"/><kbd>⌘ K</kbd></label><button className="icon-button notification-button" aria-label="Notifications"><Bell size={18}/><i/></button><div className="topbar-divider"/><button className="top-user"><span className="top-user-avatar">EL</span><ChevronDown size={15}/></button></div></header>
      <div className="page-content">
        <div className="preview-notice"><i/>PRODUCT FOUNDATION <span>/</span> Preview interface · No live learner data connected</div>
        {isHome ? <>
          <section className="welcome-row"><div><p className="eyebrow">INSTITUTION OVERVIEW</p><h1>Good morning <span>✦</span></h1><p className="welcome-subtitle">Here’s the operational overview for your workspace.</p></div><div className="date-chip"><CalendarDays size={16}/>{today}</div></section>
          <section className="stat-grid">{stats.map(({label,icon:Icon,tone,note})=><article className="stat-card" key={label}><div className="stat-top"><span>{label}</span><i className={tone}><Icon size={18}/></i></div><strong className="stat-value">—</strong><span className="stat-foot">{note} · Connect data to view</span></article>)}</section>
          <section className="content-grid">
            <article className="panel"><div className="panel-heading"><div><p className="eyebrow">WORKSPACE HEALTH</p><h2>Operations snapshot</h2></div><button className="subtle-button">This month <ChevronDown size={14}/></button></div><div className="snapshot-empty"><div className="snapshot-graphic"><div/><Activity size={25}/></div><h3>Your workspace is ready to take shape</h3><p>When the database is connected, this area will show learner growth, attendance and fee trends.</p><button className="text-action" onClick={()=>go("Courses & batches")}>Explore workspace modules <ArrowUpRight size={15}/></button></div></article>
            <article className="panel"><div className="panel-heading"><div><p className="eyebrow">IMPLEMENTATION</p><h2>Build progress</h2></div><span className="progress-label">Foundation</span></div><div className="progress-track"><i/></div><div className="progress-meta"><strong>Core foundation</strong><span>In progress</span></div><div className="check-list"><div><CheckCircle2/><span>Project & repository connected</span><small>Done</small></div><div><CheckCircle2/><span>Architecture & role model documented</span><small>Done</small></div><div><Clock3/><span>Database foundation & RLS policies</span><small>Next</small></div><div><Clock3/><span>Authentication & onboarding</span><small>Queued</small></div></div></article>
          </section>
          <section className="bottom-grid"><article className="panel"><div className="panel-heading"><div><p className="eyebrow">SYSTEM MODULES</p><h2>Workspace capabilities</h2></div><MoreHorizontal size={19}/></div><div className="activity-list">{[{icon:FileText,title:"Admissions workspace",detail:"Application review and approval queue",tag:"Planned"},{icon:Users,title:"Learner records",detail:"Profiles, enrolments and learner access",tag:"Planned"},{icon:ShieldCheck,title:"Access controls",detail:"Role-based permissions and audit history",tag:"In design"}].map(({icon:Icon,title,detail,tag})=><div className="activity-item" key={title}><i><Icon size={17}/></i><div><strong>{title}</strong><span>{detail}</span></div><small>{tag}</small></div>)}</div></article><article className="panel"><div className="panel-heading"><div><p className="eyebrow">QUICK ACCESS</p><h2>Jump back in</h2></div></div><div className="quick-links">{[["Admissions",Plus],["Learners",GraduationCap],["Reports",Activity]].map(([label,Icon])=><button key={label as string} onClick={()=>go(label as string)}><i><Icon size={17}/></i><span><strong>{label as string}</strong><small>{descriptions[label as string]}</small></span><ChevronRight size={16}/></button>)}</div></article></section>
        </> : <section className="module-page"><div className="module-icon"><ShieldCheck size={25}/></div><p className="eyebrow">WORKSPACE MODULE</p><h1>{active}</h1><p>{descriptions[active]??"Configure your institution workspace and security settings."}</p><div className="module-status-card"><div><ShieldCheck size={20}/></div><section><strong>Secure module foundation</strong><p>This module follows the approved product architecture. Data access, role permissions and workflows will be connected after the database foundation is implemented and verified.</p></section><small>In build</small></div><button className="back-button" onClick={()=>go("Overview")}>‹ &nbsp;Back to overview</button></section>}
        <footer className="page-footer"><span>ETHICAL LEARNER MANAGEMENT OS</span><span>Independent workspace · Security-first architecture</span></footer>
      </div>
    </main>
  </div>;
}
