import { useState } from "react";
import { Activity, ArrowUpRight, BookOpen, CalendarDays, CheckCircle2, ChevronDown, ChevronRight, ClipboardCheck, FileBadge, FileText, GraduationCap, LayoutDashboard, Menu, MessageSquare, Settings2, ShieldCheck, Users, Video, Wallet, X, Clock3, LogOut, Shield, KeyRound } from "lucide-react";
import { AuthExperience } from "./AuthExperience";
import AccessManagement from "./AccessManagement";
import AcademicOperations from "./AcademicOperations";
import AcademicSetup from "./AcademicSetup";
import OperationsWorkspace from "./OperationsWorkspace";
import StudentPortal from "./StudentPortal";
import MentorPortal from "./MentorPortal";
import PlatformAdmin from "./PlatformAdmin";
import SuperAdminBootstrap from "./SuperAdminBootstrap";
import UserProvisioning from "./UserProvisioning";
import GuardianConsent from "./GuardianConsent";
import InstitutionSettings from "./InstitutionSettings";
import WorkspaceOverview from "./WorkspaceOverview";
import RoleOperationsPortal from "./RoleOperationsPortal";
import type { AccessContext } from "./lib/tenant-security";
import type { User } from "@supabase/supabase-js";

const groups = [
  { name: "Workspace", items: [["Overview", LayoutDashboard], ["Academic Setup", GraduationCap], ["Admissions", FileText], ["Learners", GraduationCap], ["Guardians & consent", ShieldCheck], ["Courses & batches", BookOpen], ["Mentors & staff", Users]] },
  { name: "Operations", items: [["Attendance", ClipboardCheck], ["Assessments", CheckCircle2], ["Fees & finance", Wallet], ["Live classes", Video], ["Certificates", FileBadge], ["Communication", MessageSquare]] },
  { name: "Insights", items: [["Reports", Activity]] },
] as const;
const descriptions: Record<string,string> = {
  Admissions:"Manage enquiries, applications and admission decisions.",
  Learners:"Learner profiles, enrolments and progress.",
  "Guardians & consent":"Verify guardian relationships and record purpose-specific consent.",
  "Courses & batches":"Organise courses, cohorts and mentor assignments.",
  "Mentors & staff":"Manage staff profiles, memberships and responsibilities.",
  Attendance:"Plan sessions and review attendance records.",
  Assessments:"Assignments, assessments, submissions and results.",
  "Fees & finance":"Invoices, fee plans and payment reconciliation.",
  "Live classes":"Schedule classes and manage secure joining.",
  Certificates:"Review eligibility, issue and verify certificates.",
  Communication:"Keep institution communication organised.",
  Reports:"Explore academic, operational and finance reports.",
  "Academic Setup":"Guided setup for mentors, courses, batches and learner assignments.",
  Settings:"Manage institution configuration and access controls.",
};


export default function App() {
  return <AuthExperience>{({user,access,logout,navigate})=><ManagementShell user={user} access={access} logout={logout} navigate={navigate}/>}</AuthExperience>;
}

function ManagementShell({user,access,logout,navigate}:{user:User;access:AccessContext|null;logout:()=>Promise<void>;navigate:(path:string)=>void}) {
  const [active,setActive] = useState("Overview");
  const [mobileOpen,setMobileOpen] = useState(false);
  const now = new Date();
  const today = new Intl.DateTimeFormat("en-IN",{weekday:"long",day:"numeric",month:"long",year:"numeric"}).format(now);
  const greeting = now.getHours()<12 ? "Good morning" : now.getHours()<17 ? "Good afternoon" : "Good evening";
  const go = (label:string) => { setActive(label); setMobileOpen(false); navigate("/"); };
  const isHome = active === "Overview";
  const canManageAccess=Boolean(access?.memberships.some(m=>m.membershipStatus==="active"&&m.roles.some(r=>r.role==="admin"&&r.status==="active"&&r.scope==="institution")));
  const activeRoles=Array.from(new Set([...(access?.platformRoles??[]).filter(r=>r.status==="active").map(r=>r.role),...(access?.memberships.flatMap(m=>m.roles.filter(r=>r.status==="active").map(r=>r.role))??[])]));
  const initials=(user.email??"EL").slice(0,2).toUpperCase();
  if(window.location.pathname==="/bootstrap") return <div className="management-shell-plain"><SuperAdminBootstrap user={user} logout={logout}/></div>;
  if(window.location.pathname==="/users" && (activeRoles.includes("super_admin") || canManageAccess)) return <div className="management-shell-plain"><UserProvisioning user={user} access={access} onBack={()=>navigate("/")}/></div>;
  if(activeRoles.includes("super_admin")) return <div className="management-shell-plain"><PlatformAdmin user={user} loginId={access?.loginId} logout={logout}/></div>;
  if(activeRoles.includes("student") && activeRoles.every(role=>role==="student")) return <div className="management-shell-plain"><StudentPortal user={user} logout={logout}/></div>;
  if(activeRoles.includes("mentor") && activeRoles.every(role=>role==="mentor")) return <div className="management-shell-plain"><MentorPortal user={user} logout={logout}/></div>;
  if(activeRoles.length>0 && activeRoles.every(role=>role==="admissions"||role==="finance")) return <div className="management-shell-plain"><RoleOperationsPortal user={user} access={access} logout={logout} roles={activeRoles as Array<"admissions"|"finance">}/></div>;
  if(window.location.pathname==="/access") return <div className="management-shell-plain"><AccessManagement user={user} access={access!} onBack={()=>go("Overview")}/></div>;
  return <div className="app-shell">
    {mobileOpen && <button className="mobile-scrim" aria-label="Close navigation" onClick={()=>setMobileOpen(false)} />}
    <aside className={`sidebar ${mobileOpen?"sidebar-open":""}`}>
      <div className="brand"><div className="brand-mark"><GraduationCap size={22}/></div><div className="brand-copy"><strong>ETHICAL LEARNER</strong><span>MANAGEMENT OS</span></div><button className="icon-button sidebar-close" onClick={()=>setMobileOpen(false)} aria-label="Close menu"><X size={18}/></button></div>
      <div className="workspace-switcher"><div className="workspace-avatar">EL</div><div className="workspace-copy"><strong>Institution workspace</strong><span>Institution workspace</span></div><ChevronDown size={15}/></div>
      <nav className="side-nav" aria-label="Main navigation">{groups.map(group=><div className="nav-group" key={group.name}><p className="nav-label">{group.name}</p>{group.items.map(([label,Icon])=><button key={label} onClick={()=>go(label)} className={`nav-item ${active===label?"nav-item-active":""}`}><Icon size={17}/><span>{label}</span></button>)}</div>)}</nav>
      <div className="sidebar-bottom">{canManageAccess&&<button className="nav-item" onClick={()=>{setMobileOpen(false);navigate("/access");}}><Shield size={17}/><span>Access management</span></button>}<button className="nav-item" onClick={()=>go("Settings")}><Settings2 size={17}/><span>Settings</span></button><div className="profile-row"><div className="profile-avatar">{initials}</div><div className="profile-copy"><strong>{access?.loginId ?? "Account ID pending"}</strong><span>{activeRoles.map(r=>r.replaceAll("_"," ")).join(", ")||"No active role"}</span></div><button className="profile-signout" onClick={()=>void logout()} aria-label="Sign out" title="Sign out"><LogOut size={16}/></button></div></div>
    </aside>
    <main className="main-panel">
      <header className="topbar"><div className="topbar-left"><button className="icon-button mobile-menu" onClick={()=>setMobileOpen(true)} aria-label="Open navigation"><Menu size={20}/></button><div className="breadcrumb"><span>Institution workspace</span><ChevronRight size={14}/><strong>{active}</strong></div></div><div className="topbar-actions">{access?.loginId && <span className="auth-session-label"><KeyRound size={14}/> {access.loginId}</span>}<span className="auth-session-label"><ShieldCheck size={15}/> Permissions verified</span><button className="top-signout" onClick={()=>void logout()}><LogOut size={15}/> Sign out</button></div></header>
      <div className="page-content">
        <div className="preview-notice"><i/>SECURE WORKSPACE <span>/</span> Tenant and branch scoped · External delivery providers pending</div>
        {isHome ? <>
          <section className="welcome-row"><div><p className="eyebrow">INSTITUTION OVERVIEW</p><h1>{greeting} <span>✦</span></h1><p className="welcome-subtitle">Here’s the operational overview for your workspace.</p></div><div className="date-chip"><CalendarDays size={16}/>{today}</div></section>
          <WorkspaceOverview access={access}/>
          <section className="dashboard-main-grid">
            <article className="panel dashboard-modules-panel">
              <div className="panel-heading"><div><p className="eyebrow">INSTITUTION OPERATIONS</p><h2>Workspace modules</h2><p>Open a module to manage its records and workflows.</p></div><span className="progress-label">Role-scoped</span></div>
              <div className="dashboard-module-groups">
                {groups.map(group=><section className="dashboard-module-group" key={group.name}>
                  <h3>{group.name}</h3>
                  <div>{group.items.map(([label,Icon])=><button key={label} onClick={()=>go(label)}><i><Icon size={17}/></i><span><strong>{label}</strong><small>{descriptions[label]}</small></span><ChevronRight size={15}/></button>)}</div>
                </section>)}
              </div>
            </article>
            <article className="panel dashboard-security-panel">
              <div className="panel-heading"><div><p className="eyebrow">ACCESS & GOVERNANCE</p><h2>Workspace controls</h2><p>Security boundaries for this institution.</p></div><ShieldCheck size={19}/></div>
              <div className="dashboard-control-list">
                <div><i className="ready"><CheckCircle2 size={16}/></i><span><strong>Tenant isolation</strong><small>Institution and branch RLS enforced</small></span><b>Active</b></div>
                <div><i className="ready"><CheckCircle2 size={16}/></i><span><strong>Role verification</strong><small>Permissions loaded from trusted access context</small></span><b>Active</b></div>
                <div><i className="ready"><CheckCircle2 size={16}/></i><span><strong>Audit trail</strong><small>Privileged changes recorded server-side</small></span><b>Active</b></div>
                <div><i className="pending"><Clock3 size={16}/></i><span><strong>External delivery</strong><small>Email, SMS and video providers are not connected</small></span><b>Not enabled</b></div>
              </div>
              {canManageAccess && <div className="dashboard-admin-actions"><button onClick={()=>navigate("/access")}><Shield size={16}/> Access management <ArrowUpRight size={15}/></button><button onClick={()=>navigate("/users")}><Users size={16}/> User management <ArrowUpRight size={15}/></button></div>}
            </article>
          </section>
          <section className="dashboard-bottom-panel panel">
            <div><p className="eyebrow">QUICK ACTIONS</p><h2>Continue with a task</h2><span>Jump directly into the most-used institution workflows.</span></div>
            <div className="dashboard-quick-actions">
              <button onClick={()=>go("Admissions")}><FileText size={17}/><span><strong>Review admissions</strong><small>Open enquiry and application pipeline</small></span><ArrowUpRight size={15}/></button>
              <button onClick={()=>go("Attendance")}><ClipboardCheck size={17}/><span><strong>Manage attendance</strong><small>Review sessions and learner attendance</small></span><ArrowUpRight size={15}/></button>
              <button onClick={()=>go("Fees & finance")}><Wallet size={17}/><span><strong>Review finance</strong><small>Invoices, receipts and instalments</small></span><ArrowUpRight size={15}/></button>
            </div>
          </section>
        </> : active==="Academic Setup" ? <AcademicSetup user={user} access={access} onBack={()=>go("Overview")} onOpenUsers={()=>navigate("/users")}/> : active==="Guardians & consent" ? <GuardianConsent user={user} access={access} onBack={()=>go("Overview")}/> : (["Admissions","Learners","Courses & batches","Mentors & staff","Attendance"].includes(active)) ? <AcademicOperations module={active as "Admissions"|"Learners"|"Courses & batches"|"Mentors & staff"|"Attendance"} user={user} access={access} onBack={()=>go("Overview")}/> : (["Assessments","Fees & finance","Live classes","Certificates","Communication","Reports"].includes(active)) ? <OperationsWorkspace module={active as "Assessments"|"Fees & finance"|"Live classes"|"Certificates"|"Communication"|"Reports"} user={user} access={access} onBack={()=>go("Overview")}/> : active==="Settings" ? <InstitutionSettings access={access} onBack={()=>go("Overview")}/> : <section className="module-page"><div className="module-icon"><ShieldCheck size={25}/></div><p className="eyebrow">WORKSPACE MODULE</p><h1>{active}</h1><p>{descriptions[active]??"Configure your institution workspace and security settings."}</p><div className="module-status-card"><div><ShieldCheck size={20}/></div><section><strong>Secure module foundation</strong><p>This module follows the approved product architecture. Data access, role permissions and workflows will be connected after the database foundation is implemented and verified.</p></section><small>In build</small></div><button className="back-button" onClick={()=>go("Overview")}>‹ &nbsp;Back to overview</button></section>}
        <footer className="page-footer"><span>ETHICAL LEARNER MANAGEMENT OS</span><span>Independent workspace · Security-first architecture</span></footer>
      </div>
    </main>
  </div>;
}
