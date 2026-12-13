import { useState } from "react";
import { ArrowRight, BriefcaseBusiness, Building2, FileText, LayoutDashboard, LogOut, Menu, ShieldCheck, Wallet, X } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import type { AccessContext } from "./lib/tenant-security";
import AcademicOperations from "./AcademicOperations";
import OperationsWorkspace from "./OperationsWorkspace";

type Role = "admissions" | "finance";
type Module = "Admissions" | "Fees & finance" | "Reports";
type Props = { user: User; access: AccessContext | null; logout: () => Promise<void>; roles: Role[] };

const moduleInfo: Record<Module, { description: string; icon: typeof FileText }> = {
  "Admissions": { description: "Review enquiries and manage the institution's admission pipeline.", icon: FileText },
  "Fees & finance": { description: "Manage fee invoices, receipts, instalments and reconciliation.", icon: Wallet },
  "Reports": { description: "Review role-scoped operational and finance summaries.", icon: BriefcaseBusiness }
};

export default function RoleOperationsPortal({ user, access, logout, roles }: Props) {
  const available: Module[] = [
    ...(roles.includes("admissions") ? ["Admissions" as const] : []),
    ...(roles.includes("finance") ? ["Fees & finance" as const, "Reports" as const] : [])
  ];
  const [active, setActive] = useState<Module | "Overview">("Overview");
  const [mobileOpen, setMobileOpen] = useState(false);
  const displayName = String(user.user_metadata?.display_name ?? user.user_metadata?.full_name ?? "Team member").trim() || "Team member";
  const roleLabel = roles.map(role => role === "admissions" ? "Admissions" : "Finance").join(" & ");

  const navigate = (module: Module | "Overview") => { setActive(module); setMobileOpen(false); };

  return <div className="role-portal">
    {mobileOpen && <button className="role-scrim" aria-label="Close navigation" onClick={() => setMobileOpen(false)} />}
    <aside className={"role-sidebar" + (mobileOpen ? " role-sidebar-open" : "")}>
      <div className="role-brand"><div className="role-brand-icon"><Building2 size={20}/></div><div><strong>ETHICAL LEARNER</strong><span>MANAGEMENT OS</span></div><button className="role-close" aria-label="Close navigation" onClick={() => setMobileOpen(false)}><X size={18}/></button></div>
      <div className="role-profile"><div className="role-avatar">{displayName.slice(0,1).toUpperCase()}</div><div><strong>{displayName}</strong><span>{roleLabel} workspace</span></div></div>
      <p className="role-nav-label">YOUR WORKSPACE</p>
      <nav className="role-nav" aria-label="Role workspace navigation">
        <button className={active === "Overview" ? "active" : ""} onClick={() => navigate("Overview")}><LayoutDashboard size={17}/><span>Overview</span></button>
        {available.map(module => { const Icon = moduleInfo[module].icon; return <button key={module} className={active === module ? "active" : ""} onClick={() => navigate(module)}><Icon size={17}/><span>{module}</span></button>; })}
      </nav>
      <div className="role-sidebar-bottom"><span><ShieldCheck size={15}/> Role permissions verified</span><button onClick={() => void logout()}><LogOut size={16}/> Sign out</button></div>
    </aside>
    <main className="role-main">
      <header className="role-topbar"><button className="role-menu" aria-label="Open navigation" onClick={() => setMobileOpen(true)}><Menu size={20}/></button><div><span>Institution workspace</span><ArrowRight size={14}/><strong>{active}</strong></div><div className="role-topbar-right">{access?.loginId && <span>{access.loginId}</span>}<button onClick={() => void logout()}><LogOut size={15}/> Sign out</button></div></header>
      <div className="role-content">
        <div className="role-kicker">SECURE INSTITUTION WORKSPACE <span>·</span> {roleLabel.toUpperCase()}</div>
        {active === "Overview" ? <>
          <section className="role-welcome"><div><p>{roleLabel.toUpperCase()} PORTAL</p><h1>Welcome back, {displayName.split(" ")[0]}.</h1><span>Your workspace is limited to the responsibilities assigned to your account.</span></div><div className="role-welcome-icon"><BriefcaseBusiness size={34}/></div></section>
          <div className="role-module-grid">{available.map(module => { const Icon = moduleInfo[module].icon; return <button className="role-module-card" key={module} onClick={() => navigate(module)}><i><Icon size={20}/></i><span><strong>{module}</strong><small>{moduleInfo[module].description}</small></span><ArrowRight size={17}/></button>; })}</div>
          <section className="role-security-note"><ShieldCheck size={19}/><div><strong>Access is verified server-side</strong><p>This portal only displays modules assigned to your active role. Institution and branch permissions remain enforced by the database and trusted server functions.</p></div></section>
        </> : active === "Admissions" ? <AcademicOperations module="Admissions" user={user} access={access} onBack={() => navigate("Overview")}/> : <OperationsWorkspace module={active} user={user} access={access} onBack={() => navigate("Overview")}/>}
        <footer className="role-footer"><span>ETHICAL LEARNER MANAGEMENT OS</span><span>Tenant-scoped · Role-based workspace</span></footer>
      </div>
    </main>
  </div>;
}
