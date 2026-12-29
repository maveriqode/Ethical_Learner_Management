import { useEffect, useMemo, useState } from "react";
import { Activity, ArrowUpRight, BookOpen, CalendarDays, CheckCircle2, ChevronDown, ChevronRight, ClipboardCheck, FileBadge, FileText, GraduationCap, LayoutDashboard, Menu, MessageSquare, Settings2, ShieldCheck, Users, Video, Wallet, X, LogOut, Shield, Search, Building2, Sparkles } from "lucide-react";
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
  const [moduleSearch,setModuleSearch] = useState("");
  const [portalPreferenceVersion,setPortalPreferenceVersion] = useState(0);
  useEffect(()=>{const refresh=()=>setPortalPreferenceVersion(version=>version+1);window.addEventListener("ethical-learner-portal-change",refresh);return()=>window.removeEventListener("ethical-learner-portal-change",refresh);},[]);
  const now = new Date();
  const today = new Intl.DateTimeFormat("en-IN",{weekday:"long",day:"numeric",month:"long",year:"numeric"}).format(now);
  const greeting = now.getHours()<12 ? "Good morning" : now.getHours()<17 ? "Good afternoon" : "Good evening";
  const go = (label:string) => { setActive(label); setMobileOpen(false); setModuleSearch(""); navigate("/"); };
  const isHome = active === "Overview";
  const canManageAccess=Boolean(access?.memberships.some(m=>m.membershipStatus==="active"&&m.roles.some(r=>r.role==="admin"&&r.status==="active"&&r.scope==="institution")));
  const activeRoles=Array.from(new Set([...(access?.platformRoles??[]).filter(r=>r.status==="active").map(r=>r.role),...(access?.memberships.flatMap(m=>m.roles.filter(r=>r.status==="active").map(r=>r.role))??[])]));
  const preferredPortal=useMemo(()=>{try{const value=JSON.parse(sessionStorage.getItem("ethical_learner_portal")??"null") as {userId?:string;role?:string}|null;return (value && (value.userId===access?.userId||value.userId===user.id))?value.role??null:null;}catch{return null;}},[access?.userId,user.id,portalPreferenceVersion]);
  const hasSelectedPortal=(role:string)=>preferredPortal===role&&activeRoles.includes(role as (typeof activeRoles)[number]);
  const hasExplicitPortal=activeRoles.some(role=>hasSelectedPortal(role));
  const initials=(user.email??"EL").slice(0,2).toUpperCase();
  const institutionCount=new Set((access?.memberships??[]).filter(m=>m.membershipStatus==="active"&&m.roles.some(r=>r.status==="active")).map(m=>m.institutionId)).size;
  const visibleGroups=useMemo(()=>groups.map(group=>({...group,items:group.items.filter(([label])=>label.toLowerCase().includes(moduleSearch.trim().toLowerCase())||(descriptions[label]??"").toLowerCase().includes(moduleSearch.trim().toLowerCase()))})).filter(group=>group.items.length),[moduleSearch]);
  if(window.location.pathname==="/bootstrap") return <div className="management-shell-plain"><SuperAdminBootstrap user={user} logout={logout}/></div>;
  if(window.location.pathname==="/users" && (activeRoles.includes("super_admin") || canManageAccess)) return <div className="management-shell-plain"><UserProvisioning user={user} access={access} onBack={()=>navigate("/")}/></div>;
  if(activeRoles.includes("super_admin") && (!hasExplicitPortal || hasSelectedPortal("super_admin"))) return <div className="management-shell-plain"><PlatformAdmin user={user} loginId={access?.loginId} logout={logout}/></div>;
  if(activeRoles.includes("student") && (hasSelectedPortal("student") || (!hasExplicitPortal && activeRoles.every(role=>role==="student")))) return <div className="management-shell-plain"><StudentPortal user={user} logout={logout}/></div>;
  if(activeRoles.includes("mentor") && (hasSelectedPortal("mentor") || (!hasExplicitPortal && activeRoles.every(role=>role==="mentor")))) return <div className="management-shell-plain"><MentorPortal user={user} logout={logout}/></div>;
  if((hasSelectedPortal("admissions") || hasSelectedPortal("finance")) || (activeRoles.length>0 && activeRoles.every(role=>role==="admissions"||role==="finance"))) return <div className="management-shell-plain"><RoleOperationsPortal user={user} access={access} logout={logout} roles={hasSelectedPortal("admissions")?["admissions"]:hasSelectedPortal("finance")?["finance"]:activeRoles as Array<"admissions"|"finance">}/></div>;
  if(window.location.pathname==="/access") return <div className="management-shell-plain"><AccessManagement user={user} access={access!} onBack={()=>go("Overview")}/></div>;
  return <div className="app-shell institution-app-shell">
    {mobileOpen && <button className="mobile-scrim" aria-label="Close navigation" onClick={()=>setMobileOpen(false)} />}
    <aside className={`sidebar institution-sidebar ${mobileOpen?"sidebar-open":""}`}>
      <div className="brand institution-brand"><div className="brand-mark"><GraduationCap size={22}/></div><div className="brand-copy"><strong>ETHICAL LEARNER</strong><span>MANAGEMENT OS</span></div><button className="icon-button sidebar-close" onClick={()=>setMobileOpen(false)} aria-label="Close menu"><X size={18}/></button></div>
      <div className="workspace-switcher institution-switcher"><div className="workspace-avatar"><Building2 size={17}/></div><div className="workspace-copy"><strong>Institute workspace</strong><span>{institutionCount===1?"1 institution assigned":`${institutionCount} institutions assigned`}</span></div><ChevronDown size={15}/></div>
      <nav className="side-nav institution-side-nav" aria-label="Main navigation">{groups.map(group=><div className="nav-group" key={group.name}><p className="nav-label">{group.name}</p>{group.items.map(([label,Icon])=><button key={label} onClick={()=>go(label)} className={`nav-item ${active===label?"nav-item-active":""}`}><Icon size={17}/><span>{label}</span></button>)}</div>)}</nav>
      <div className="sidebar-bottom institution-sidebar-bottom">{canManageAccess&&<button className="nav-item" onClick={()=>{setMobileOpen(false);navigate("/access");}}><Shield size={17}/><span>Access management</span></button>}<button className={`nav-item ${active==="Settings"?"nav-item-active":""}`} onClick={()=>go("Settings")}><Settings2 size={17}/><span>Settings</span></button><div className="profile-row institution-profile-row"><div className="profile-avatar">{initials}</div><div className="profile-copy"><strong>{access?.loginId ?? "Account ID pending"}</strong><span>{activeRoles.map(r=>r.replaceAll("_"," ")).join(", ")||"No active role"}</span></div><button className="profile-signout" onClick={()=>void logout()} aria-label="Sign out" title="Sign out"><LogOut size={16}/></button></div></div>
    </aside>
    <main className="main-panel institution-main-panel">
      <header className="topbar institution-topbar"><div className="topbar-left"><button className="icon-button mobile-menu" onClick={()=>setMobileOpen(true)} aria-label="Open navigation"><Menu size={20}/></button><div className="breadcrumb"><span>Institute workspace</span><ChevronRight size={14}/><strong>{active}</strong></div></div><div className="topbar-actions"><span className="institution-access-pill"><ShieldCheck size={15}/> Secure session</span><button className="top-signout" onClick={()=>void logout()}><LogOut size={15}/> Sign out</button></div></header>
      <div className="page-content institution-page-content">
        {isHome ? <>
          <section className="institution-hero">
            <div className="institution-hero-copy"><div className="institution-hero-kicker"><Sparkles size={14}/> INSTITUTE MANAGEMENT</div><h1>{greeting}{access?.loginId?", "+(user.user_metadata?.full_name??user.email?.split("@")[0]??"there"):""}</h1><p>Your institution, people and daily operations — all in one workspace.</p><div className="institution-hero-meta"><span><CalendarDays size={15}/>{today}</span><span><ShieldCheck size={15}/> Access verified</span></div></div>
            <div className="institution-hero-art" aria-hidden="true"><div className="institution-hero-orbit orbit-one"/><div className="institution-hero-orbit orbit-two"/><div className="institution-hero-building"><Building2 size={54}/></div><span className="hero-dot hero-dot-one"/><span className="hero-dot hero-dot-two"/></div>
          </section>
          <WorkspaceOverview access={access}/>
          <section className="institution-workspace-section">
            <div className="institution-section-heading"><div><p className="eyebrow">YOUR WORKSPACE</p><h2>Everything your institute needs</h2><p>Choose a workspace to continue. Your access is controlled by your assigned role.</p></div><div className="institution-module-search"><Search size={17}/><input value={moduleSearch} onChange={e=>setModuleSearch(e.target.value)} placeholder="Find a module..." aria-label="Find a module"/></div></div>
            {visibleGroups.length?visibleGroups.map(group=><section className="institution-module-group" key={group.name}><div className="institution-module-group-heading"><h3>{group.name}</h3><span>{group.items.length} {group.items.length===1?"module":"modules"}</span></div><div className="institution-module-grid">{group.items.map(([label,Icon])=><button className={`institution-module-card ${active===label?"selected":""}`} key={label} onClick={()=>go(label)}><span className="institution-module-icon"><Icon size={20}/></span><span className="institution-module-copy"><strong>{label}</strong><small>{descriptions[label]}</small></span><ArrowUpRight size={17} className="institution-module-arrow"/></button>)}</div></section>):<div className="institution-no-results"><Search size={22}/><strong>No matching modules</strong><span>Try a different search term.</span></div>}
          </section>
          <section className="institution-bottom-grid">
            <article className="institution-info-card"><div className="institution-info-icon"><ShieldCheck size={20}/></div><div><p className="eyebrow">SECURITY & GOVERNANCE</p><h3>Your workspace is protected</h3><p>Institution and branch access is checked by server-side permissions and database policies. Dashboard visibility does not grant additional access.</p></div><span className="institution-secure-label"><i/> Protected</span></article>
            <article className="institution-info-card institution-help-card"><div className="institution-info-icon"><Users size={20}/></div><div><p className="eyebrow">ADMINISTRATOR TOOLS</p><h3>Manage your team</h3><p>Review roles, access and account assignments for your institution.</p><div className="institution-info-actions">{canManageAccess?<><button onClick={()=>navigate("/access")}>Access management <ArrowUpRight size={14}/></button><button onClick={()=>navigate("/users")}>User management <ArrowUpRight size={14}/></button></>:<span>Contact your Institution Admin for account changes.</span>}</div></div></article>
          </section>
        </> : active==="Academic Setup" ? <AcademicSetup user={user} access={access} onBack={()=>go("Overview")} onOpenUsers={()=>navigate("/users")}/> : active==="Guardians & consent" ? <GuardianConsent user={user} access={access} onBack={()=>go("Overview")}/> : (["Admissions","Learners","Courses & batches","Mentors & staff","Attendance"].includes(active)) ? <AcademicOperations module={active as "Admissions"|"Learners"|"Courses & batches"|"Mentors & staff"|"Attendance"} user={user} access={access} onBack={()=>go("Overview")}/> : (["Assessments","Fees & finance","Live classes","Certificates","Communication","Reports"].includes(active)) ? <OperationsWorkspace module={active as "Assessments"|"Fees & finance"|"Live classes"|"Certificates"|"Communication"|"Reports"} user={user} access={access} onBack={()=>go("Overview")}/> : active==="Settings" ? <InstitutionSettings access={access} onBack={()=>go("Overview")}/> : <section className="module-page"><div className="module-icon"><ShieldCheck size={25}/></div><p className="eyebrow">WORKSPACE MODULE</p><h1>{active}</h1><p>{descriptions[active]??"Configure your institution workspace and security settings."}</p><div className="module-status-card"><div><ShieldCheck size={20}/></div><section><strong>Secure module foundation</strong><p>This module follows the approved product architecture. Data access, role permissions and workflows will be connected after the database foundation is implemented and verified.</p></section><small>In build</small></div><button className="back-button" onClick={()=>go("Overview")}>‹ &nbsp;Back to overview</button></section>}
        <footer className="page-footer institution-page-footer"><span>ETHICAL LEARNER MANAGEMENT OS</span><span>Secure institution workspace</span></footer>
      </div>
    </main>
  </div>;
}
