import { useEffect, useMemo, useState, type FormEvent } from "react";
import { AlertTriangle, ArrowUpRight, Building2, CheckCircle2, ChevronRight, Clock3, GitBranch, LayoutDashboard, LoaderCircle, LogOut, Plus, RefreshCw, Search, ShieldCheck, Users, X } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import { getSupabaseClient } from "./lib/supabase";

type Institution={id:string;slug:string;display_name:string;status:string;timezone:string;created_at:string};
type Branch={id:string;institution_id:string;display_name:string;status:string};
type AuditEvent={id:string;institution_id:string|null;branch_id:string|null;actor_user_id:string|null;action:string;entity_type:string;entity_id:string|null;outcome:string;reason_code:string|null;occurred_at:string};
type Props={user:User;loginId?:string|null;logout:()=>Promise<void>};
type View="Overview"|"Institutions"|"Branches"|"Governance";

export default function PlatformAdmin({user,loginId,logout}:Props){
  const [institutions,setInstitutions]=useState<Institution[]>([]);
  const [branches,setBranches]=useState<Branch[]>([]);
  const [auditEvents,setAuditEvents]=useState<AuditEvent[]>([]);
  const [auditLoading,setAuditLoading]=useState(false);
  const [query,setQuery]=useState("");
  const [loading,setLoading]=useState(true);
  const [error,setError]=useState("");
  const [notice,setNotice]=useState("");
  const [saving,setSaving]=useState(false);
  const [view,setView]=useState<View>("Overview");
  const [showProvisionForm,setShowProvisionForm]=useState(false);
  const [showBranchForm,setShowBranchForm]=useState(false);
  const [showAdminActivationForm,setShowAdminActivationForm]=useState(false);
  const [adminActivation,setAdminActivation]=useState({institution_id:"",email:""});
  const [adminActivationDetails,setAdminActivationDetails]=useState<{url:string;code:string;expiresAt:string}|null>(null);
  const [provision,setProvision]=useState({slug:"",display_name:"",timezone:"Asia/Kolkata",branch_slug:"main",branch_name:"Main Branch"});
  const [branchForm,setBranchForm]=useState({institution_id:"",slug:"",display_name:"",timezone:""});
  async function load(){
    setLoading(true);setError("");
    try{
      const db=getSupabaseClient();
      const result=await db.from("institutions").select("id,slug,display_name,status,timezone,created_at").order("created_at",{ascending:false});
      if(result.error)throw result.error;
      const rows=(result.data??[]) as Institution[];
      const branchResult=rows.length?await db.from("branches").select("id,institution_id,display_name,status").in("institution_id",rows.map(x=>x.id)).order("display_name"):{data:[],error:null};
      if(branchResult.error)throw branchResult.error;
      setInstitutions(rows);setBranches((branchResult.data??[]) as Branch[]);
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not load the platform directory.");}
    finally{setLoading(false);}
  }
  async function loadAuditEvents(){
    setAuditLoading(true);setError("");
    try{
      const {data,error:queryError}=await getSupabaseClient().from("audit_events")
        .select("id,institution_id,branch_id,actor_user_id,action,entity_type,entity_id,outcome,reason_code,occurred_at")
        .order("occurred_at",{ascending:false}).limit(100);
      if(queryError)throw queryError;
      setAuditEvents((data??[]) as AuditEvent[]);
    }catch{
      setError("Platform audit events could not be loaded. Verify the Super Admin session and refresh.");
    }finally{setAuditLoading(false);}
  }
  useEffect(()=>{if(view==="Governance")void loadAuditEvents();},[view]);

  function readableError(cause:unknown,fallback:string){
    if(cause&&typeof cause==="object"){
      const item=cause as {message?:unknown;details?:unknown;hint?:unknown;code?:unknown};
      const message=typeof item.message==="string"?item.message:"";
      const details=typeof item.details==="string"?item.details:"";
      const hint=typeof item.hint==="string"?item.hint:"";
      const combined=[message,details,hint].filter(Boolean).join(" — ");
      if(combined)return combined;
      if(typeof item.code==="string")return `${fallback} (code: ${item.code})`;
    }
    return cause instanceof Error&&cause.message?cause.message:fallback;
  }
  async function provisionInstitution(e:FormEvent){
    e.preventDefault();setError("");setNotice("");
    setSaving(true);
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("provision_institution_with_admin",{
        p_slug:provision.slug,p_display_name:provision.display_name,p_timezone:provision.timezone,
        p_initial_branch_slug:provision.branch_slug,p_initial_branch_name:provision.branch_name,
        p_initial_admin_email:null
      });
      if(rpcError)throw rpcError;
      setNotice("Institution and first branch created successfully. Assign an Institution Admin through the separate verified onboarding workflow.");
      setProvision({slug:"",display_name:"",timezone:"Asia/Kolkata",branch_slug:"main",branch_name:"Main Branch"});
      setShowProvisionForm(false);await load();setView("Institutions");
    }catch(cause){setError(readableError(cause,"Institution provisioning failed. Check that the admin account exists and has a confirmed email."));}
    finally{setSaving(false);}
  }
  async function createInitialAdminActivation(e:FormEvent){
    e.preventDefault();setSaving(true);setError("");setNotice("");setAdminActivationDetails(null);
    try{
      const {data,error:invokeError}=await getSupabaseClient().functions.invoke("admin-activation",{
        body:{action:"create",requestId:crypto.randomUUID(),institutionId:adminActivation.institution_id,email:adminActivation.email.trim().toLowerCase()}
      });
      if(invokeError||!data?.activationId||!data?.activationCode||!data?.expiresAt)throw invokeError??new Error("The activation service returned no result.");
      const url=new URL(`/activate-admin?activation=${data.activationId}`,window.location.origin).toString();
      setAdminActivationDetails({url,code:data.activationCode,expiresAt:data.expiresAt});
      setNotice("Activation code generated. Share the activation page and one-time code separately through secure channels. The recipient must verify the registered email before access is activated.");
      setAdminActivation({institution_id:"",email:""});setShowAdminActivationForm(false);
    }catch(cause){setError(readableError(cause,"Initial Institution Admin activation could not be created."));}
    finally{setSaving(false);}
  }
  async function copyActivationValue(value:string,label:string){
    try{await navigator.clipboard.writeText(value);setNotice(`${label} copied. Keep the activation code private.`);}
    catch{setError("Clipboard access is unavailable. Select the value and copy it manually.");}
  }
  async function createBranch(e:FormEvent){
    e.preventDefault();setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("create_institution_branch",{
        p_institution_id:branchForm.institution_id,p_slug:branchForm.slug,
        p_display_name:branchForm.display_name,p_timezone:branchForm.timezone||null
      });
      if(rpcError)throw rpcError;
      setNotice("Branch created and audited.");setBranchForm({institution_id:"",slug:"",display_name:"",timezone:""});setShowBranchForm(false);await load();setView("Branches");
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not create branch.");}
    finally{setSaving(false);}
  }
  async function changeInstitutionStatus(id:string,status:"active"|"suspended"){
    setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("set_institution_status",{p_institution_id:id,p_status:status,p_reason_code:status==="active"?"platform_reactivated":"platform_suspended"});
      if(rpcError)throw rpcError;setNotice("Institution status updated and audited.");await load();
    }catch(cause){setError(cause instanceof Error?cause.message:"Institution status update failed.");}
    finally{setSaving(false);}
  }
  async function changeBranchStatus(id:string,status:"active"|"suspended"){
    setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("set_branch_status",{p_branch_id:id,p_status:status,p_reason_code:status==="active"?"platform_reactivated":"platform_suspended"});
      if(rpcError)throw rpcError;setNotice("Branch status updated and audited.");await load();
    }catch(cause){setError(cause instanceof Error?cause.message:"Branch status update failed.");}
    finally{setSaving(false);}
  }
  useEffect(()=>{void load();},[]);
  const visible=useMemo(()=>institutions.filter(x=>(x.display_name+" "+x.slug+" "+x.status).toLowerCase().includes(query.toLowerCase())),[institutions,query]);
  const active=institutions.filter(x=>x.status==="active").length;
  const suspended=institutions.filter(x=>x.status==="suspended").length;
  const activeBranches=branches.filter(x=>x.status==="active").length;
  const nav: {label:View;icon:typeof LayoutDashboard;hint:string}[]=[
    {label:"Overview",icon:LayoutDashboard,hint:"Platform health and activity"},
    {label:"Institutions",icon:Building2,hint:"Tenant directory and lifecycle"},
    {label:"Branches",icon:GitBranch,hint:"Branch directory and lifecycle"},
    {label:"Governance",icon:ShieldCheck,hint:"Access boundaries and controls"}
  ];
  const pageTitle=view==="Governance"?"Governance & security":view;
  return <div className="platform-shell">
    <aside className="platform-sidebar">
      <div className="platform-brand"><span><Building2 size={20}/></span><div><strong>ETHICAL LEARNER</strong><small>PLATFORM CONTROL</small></div></div>
      <div className="platform-account"><div className="platform-account-icon"><ShieldCheck size={18}/></div><div><strong>Super Admin</strong><small>Platform-level access</small></div><i/></div>
      <p className="platform-nav-label">CONTROL CENTER</p>
      <nav className="platform-nav" aria-label="Platform administration">{nav.map(item=>{const Icon=item.icon;return <button key={item.label} className={view===item.label?"active":""} onClick={()=>setView(item.label)}><Icon size={17}/><span>{item.label}</span><ChevronRight size={14}/></button>;})}</nav>
      <div className="platform-sidebar-foot"><div className="platform-user"><div className="platform-user-avatar">{(user.email??"SA").slice(0,2).toUpperCase()}</div><div><strong>{loginId??"Super Admin ID pending"}</strong><small>Verified platform administrator</small></div></div><button className="platform-logout" onClick={()=>void logout()}><LogOut size={16}/> Sign out</button></div>
    </aside>
    <main className="platform-main">
      <header className="platform-topbar"><div><span>Platform</span><ChevronRight size={14}/><strong>{pageTitle}</strong></div><div className="platform-top-actions"><span className="platform-secure"><ShieldCheck size={14}/> Secure session</span><button onClick={()=>{window.location.href="/users";}}><Users size={15}/> User management</button><button onClick={()=>void load()} disabled={loading}><RefreshCw size={15}/> Refresh</button></div></header>
      <div className="platform-content">
        <div className="platform-heading"><div><p className="eyebrow">PLATFORM CONTROL PLANE</p><h1>{view==="Overview"?"Platform overview":pageTitle}</h1><p>{view==="Overview"?"A single place to monitor and administer institution workspaces.":nav.find(x=>x.label===view)?.hint}</p></div><div className="platform-heading-actions"><button className="platform-btn secondary" onClick={()=>{setShowBranchForm(v=>!v);setShowProvisionForm(false);}}><Plus size={15}/> Add branch</button><button className="platform-btn primary" onClick={()=>{setShowProvisionForm(v=>!v);setShowBranchForm(false);}}><Plus size={15}/> Provision institution</button></div></div>
        <div className="platform-access-banner"><ShieldCheck size={17}/><div><strong>Platform access verified</strong><span>Tenant provisioning and lifecycle changes use audited, super-admin-only database procedures.</span></div><span className="platform-live-pill"><i/> STAGING</span></div>
        {error&&<div className="academic-alert academic-error" role="alert"><AlertTriangle size={16}/>{error}</div>}
        {notice&&<div className="academic-alert" role="status"><CheckCircle2 size={16}/>{notice}{adminActivationDetails&&<div className="platform-activation-details"><p><strong>Activation page</strong></p><p><a href={adminActivationDetails.url} target="_blank" rel="noreferrer">{adminActivationDetails.url}</a></p><button type="button" className="academic-secondary" onClick={()=>void copyActivationValue(adminActivationDetails.url,"Activation page link")}>Copy activation link</button><p><strong>One-time activation code</strong></p><p><code>{adminActivationDetails.code}</code></p><button type="button" className="academic-secondary" onClick={()=>void copyActivationValue(adminActivationDetails.code,"Activation code")}>Copy activation code</button><p className="academic-help">Expires {new Date(adminActivationDetails.expiresAt).toLocaleString("en-IN")}. This code is shown only once; generate a new one if it is lost.</p></div>}</div>}
        {showProvisionForm&&<form className="academic-form platform-form" onSubmit={provisionInstitution}><div className="platform-form-head"><div><h2>Provision institution</h2><p>Create the institution and its first branch now. Institution Admin onboarding is handled separately after creation.</p></div><button type="button" onClick={()=>setShowProvisionForm(false)} aria-label="Close"><X size={17}/></button></div><label>Institution name<input required maxLength={160} value={provision.display_name} onChange={e=>setProvision(v=>({...v,display_name:e.target.value}))}/></label><label>Institution slug<input required pattern="[a-z0-9][a-z0-9-]{1,62}" value={provision.slug} onChange={e=>setProvision(v=>({...v,slug:e.target.value.toLowerCase()}))}/></label><label>Timezone<input required value={provision.timezone} onChange={e=>setProvision(v=>({...v,timezone:e.target.value}))}/></label><label>First branch name<input required maxLength={160} value={provision.branch_name} onChange={e=>setProvision(v=>({...v,branch_name:e.target.value}))}/></label><label>First branch slug<input required pattern="[a-z0-9][a-z0-9-]{1,62}" value={provision.branch_slug} onChange={e=>setProvision(v=>({...v,branch_slug:e.target.value.toLowerCase()}))}/></label><p className="academic-help platform-form-note">No admin account is required to create the institution. Tenant access will remain restricted until a verified Institution Admin is onboarded.</p><div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowProvisionForm(false)}>Cancel</button><button className="academic-primary" disabled={saving}>{saving?<LoaderCircle className="spin" size={15}/>:<ShieldCheck size={15}/>} Provision securely</button></div></form>}
        {showBranchForm&&<form className="academic-form platform-form" onSubmit={createBranch}><div className="platform-form-head"><div><h2>Create institution branch</h2><p>Add a branch under an active institution.</p></div><button type="button" onClick={()=>setShowBranchForm(false)} aria-label="Close"><X size={17}/></button></div><label>Institution<select required value={branchForm.institution_id} onChange={e=>setBranchForm(v=>({...v,institution_id:e.target.value}))}><option value="">Select active institution</option>{institutions.filter(x=>x.status==="active").map(x=><option key={x.id} value={x.id}>{x.display_name} · {x.slug}</option>)}</select></label><label>Branch name<input required maxLength={160} value={branchForm.display_name} onChange={e=>setBranchForm(v=>({...v,display_name:e.target.value}))}/></label><label>Branch slug<input required pattern="[a-z0-9][a-z0-9-]{1,62}" value={branchForm.slug} onChange={e=>setBranchForm(v=>({...v,slug:e.target.value.toLowerCase()}))}/></label><label>Timezone override<input value={branchForm.timezone} onChange={e=>setBranchForm(v=>({...v,timezone:e.target.value}))} placeholder="Use institution timezone"/></label><div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowBranchForm(false)}>Cancel</button><button className="academic-primary" disabled={saving||!institutions.some(x=>x.id===branchForm.institution_id&&x.status==="active")}>Create branch</button></div></form>}
        {view==="Overview"&&<>
          <section className="platform-stat-grid">
            <article><span>Total institutions</span><i><Building2 size={18}/></i><strong>{loading?<LoaderCircle className="spin"/>:institutions.length}</strong><small>Registered tenant workspaces</small></article>
            <article><span>Active institutions</span><i className="green"><CheckCircle2 size={18}/></i><strong>{loading?<LoaderCircle className="spin"/>:active}</strong><small>Currently enabled tenants</small></article>
            <article><span>Branches</span><i className="blue"><GitBranch size={18}/></i><strong>{loading?<LoaderCircle className="spin"/>:branches.length}</strong><small>{activeBranches} active branches</small></article>
            <article><span>Suspended tenants</span><i className="amber"><AlertTriangle size={18}/></i><strong>{loading?<LoaderCircle className="spin"/>:suspended}</strong><small>Require lifecycle review</small></article>
          </section>
          {!loading&&institutions.length===0&&<section className="platform-empty-state"><div><Building2 size={24}/></div><p className="eyebrow">YOUR PLATFORM IS READY</p><h2>No institutions have been provisioned yet</h2><p>Create the first institution and assign its confirmed Institution Admin. The workspace will appear here as soon as provisioning succeeds.</p><button className="platform-btn primary" onClick={()=>setShowProvisionForm(true)}><Plus size={15}/> Provision first institution</button></section>}
          <section className="platform-overview-grid"><article className="platform-panel"><div className="platform-panel-head"><div><p className="eyebrow">TENANT DIRECTORY</p><h2>Recently added institutions</h2></div><button onClick={()=>setView("Institutions")}>View all <ArrowUpRight size={14}/></button></div>{institutions.slice(0,5).map(row=><div className="platform-list-row" key={row.id}><span className="platform-list-icon"><Building2 size={17}/></span><div><strong>{row.display_name}</strong><small>{row.slug} · {row.timezone}</small></div><span className={"platform-status "+row.status}>{row.status}</span></div>)}{!institutions.length&&<p className="platform-muted">Institution records will appear here after the first tenant is provisioned.</p>}</article>
          <article className="platform-panel"><div className="platform-panel-head"><div><p className="eyebrow">PLATFORM CAPABILITIES</p><h2>Control center</h2></div><ShieldCheck size={18}/></div><button className="platform-capability" onClick={()=>setView("Institutions")}><Building2 size={17}/><span><strong>Institution lifecycle</strong><small>Provision, suspend and reactivate tenants</small></span><ChevronRight size={15}/></button><button className="platform-capability" onClick={()=>setView("Branches")}><GitBranch size={17}/><span><strong>Branch operations</strong><small>Create and manage institution branches</small></span><ChevronRight size={15}/></button><button className="platform-capability" onClick={()=>setView("Governance")}><ShieldCheck size={17}/><span><strong>Governance & security</strong><small>Review platform access boundaries</small></span><ChevronRight size={15}/></button></article></section>
          <section className="platform-panel platform-bottom-panel"><div className="platform-panel-head"><div><p className="eyebrow">OPERATIONAL STATUS</p><h2>Platform readiness</h2></div><span className="platform-status active">Staging active</span></div><div className="platform-readiness-grid"><div><CheckCircle2 size={17}/><span><strong>Super Admin access</strong><small>Dual-control bootstrap completed</small></span></div><div><CheckCircle2 size={17}/><span><strong>Tenant lifecycle controls</strong><small>Audited provisioning and suspension</small></span></div><div><Clock3 size={17}/><span><strong>Global audit viewer</strong><small>Not exposed to this role's current read API</small></span></div><div><Clock3 size={17}/><span><strong>Platform configuration</strong><small>Delegated settings workflow not implemented</small></span></div></div></section>
        </>}
        {view==="Institutions"&&<section className="platform-panel platform-directory"><div className="platform-panel-head"><div><p className="eyebrow">TENANT MANAGEMENT</p><h2>Institution directory</h2><small>{visible.length} of {institutions.length} institutions</small></div><label className="platform-search"><Search size={15}/><input value={query} onChange={e=>setQuery(e.target.value)} placeholder="Search name, slug or status"/></label></div>{showAdminActivationForm&&<form className="academic-form platform-form" onSubmit={createInitialAdminActivation}><div className="platform-form-head"><div><h2>Create first Institution Admin activation</h2><p>{institutions.find(x=>x.id===adminActivation.institution_id)?.display_name??"Selected institution"} · Access is granted only after activation-code validation and verified email OTP.</p></div><button type="button" onClick={()=>setShowAdminActivationForm(false)} aria-label="Close"><X size={17}/></button></div><label>Verified contact email<input required type="email" maxLength={254} value={adminActivation.email} onChange={e=>setAdminActivation(v=>({...v,email:e.target.value}))} placeholder="admin@institution.edu"/></label><p className="academic-help platform-form-note">The system creates a one-time activation code. Share the activation page and code separately. The recipient verifies this email by OTP and sets a password before an Admin ID and institution access are issued.</p><div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowAdminActivationForm(false)}>Cancel</button><button className="academic-primary" disabled={saving||!adminActivation.institution_id}>{saving?<LoaderCircle className="spin" size={15}/>:<ShieldCheck size={15}/>} Generate activation code</button></div></form>}{loading?<div className="academic-empty"><LoaderCircle className="spin"/> Loading institutions…</div>:<div className="academic-table-wrap"><table><thead><tr><th>Institution</th><th>Slug</th><th>Branches</th><th>Status</th><th>Timezone</th><th>Created</th><th>Admin onboarding</th><th>Lifecycle</th></tr></thead><tbody>{visible.map(row=>{const scoped=branches.filter(b=>b.institution_id===row.id);return <tr key={row.id}><td><strong>{row.display_name}</strong></td><td>{row.slug}</td><td>{scoped.length}</td><td><span className={"platform-status "+row.status}>{row.status}</span></td><td>{row.timezone}</td><td>{new Date(row.created_at).toLocaleDateString("en-IN")}</td><td>{row.status==="active"?<button className="academic-secondary" disabled={saving} onClick={()=>{setAdminActivation({institution_id:row.id,email:""});setShowAdminActivationForm(true);setAdminActivationDetails(null);}}>Generate activation code</button>:"—"}</td><td>{row.status==="closed"?"Terminal":<button className="academic-secondary" disabled={saving} onClick={()=>void changeInstitutionStatus(row.id,row.status==="active"?"suspended":"active")}>{row.status==="active"?"Suspend":"Reactivate"}</button>}</td></tr>;})}</tbody></table>{!visible.length&&<p className="academic-no-data">No institutions match this search.</p>}</div>}</section>}
        {view==="Branches"&&<section className="platform-panel platform-directory"><div className="platform-panel-head"><div><p className="eyebrow">BRANCH MANAGEMENT</p><h2>Branch directory</h2><small>{branches.length} branches · {activeBranches} active</small></div><button className="platform-btn primary" onClick={()=>setShowBranchForm(true)}><Plus size={15}/> Add branch</button></div>{loading?<div className="academic-empty"><LoaderCircle className="spin"/> Loading branches…</div>:<div className="academic-table-wrap"><table><thead><tr><th>Institution</th><th>Branch</th><th>Status</th><th>Lifecycle</th></tr></thead><tbody>{branches.map(branch=>{const institution=institutions.find(x=>x.id===branch.institution_id);return <tr key={branch.id}><td>{institution?.display_name??"Unknown institution"}</td><td><strong>{branch.display_name}</strong></td><td><span className={"platform-status "+branch.status}>{branch.status}</span></td><td>{branch.status==="closed"?"Terminal":<button className="academic-secondary" disabled={saving||institution?.status!=="active"} onClick={()=>void changeBranchStatus(branch.id,branch.status==="active"?"suspended":"active")}>{branch.status==="active"?"Suspend":"Reactivate"}</button>}</td></tr>;})}</tbody></table>{!branches.length&&<p className="academic-no-data">No branches exist yet. Provision an institution to create its first branch.</p>}</div>}</section>}
        {view==="Governance"&&<><section className="platform-panel"><div className="platform-panel-head"><div><p className="eyebrow">SECURITY MODEL</p><h2>Platform governance</h2><small>What this Super Admin session can and cannot access</small></div><ShieldCheck size={21}/></div><div className="platform-governance-list"><div><CheckCircle2/><span><strong>Platform role verification</strong><small>Active super_admin role is checked by the authorization layer.</small></span><b>Enabled</b></div><div><CheckCircle2/><span><strong>Institution and branch directory</strong><small>Read access is limited to tenant and branch metadata.</small></span><b>Enabled</b></div><div><CheckCircle2/><span><strong>Lifecycle actions</strong><small>Provisioning, suspension and reactivation use guarded database procedures.</small></span><b>Enabled</b></div><div><AlertTriangle/><span><strong>Learner and finance records</strong><small>Not available through platform directory access; tenant data remains isolated.</small></span><b>Restricted</b></div><div><CheckCircle2/><span><strong>Global audit event explorer</strong><small>Read-only access to the latest platform audit events; learner and finance records remain outside this view.</small></span><b>Enabled</b></div><div><Clock3/><span><strong>Platform settings and delegated admin</strong><small>Configuration and delegated platform-role management require a separate approved workflow.</small></span><b>Planned</b></div></div></section><section className="platform-panel platform-directory"><div className="platform-panel-head"><div><p className="eyebrow">AUDIT & ACCOUNTABILITY</p><h2>Recent platform audit events</h2><small>Latest 100 events · metadata only · no learner or finance payloads</small></div><button className="academic-secondary" onClick={()=>void loadAuditEvents()} disabled={auditLoading}><RefreshCw size={15}/> Refresh events</button></div>{auditLoading?<div className="academic-empty"><LoaderCircle className="spin"/> Loading audit events…</div>:<div className="academic-table-wrap"><table><thead><tr><th>Time</th><th>Institution</th><th>Action</th><th>Entity</th><th>Outcome</th><th>Actor</th></tr></thead><tbody>{auditEvents.map(event=><tr key={event.id}><td>{new Date(event.occurred_at).toLocaleString("en-IN")}</td><td>{institutions.find(row=>row.id===event.institution_id)?.display_name??(event.institution_id?event.institution_id.slice(0,8)+"…":"Platform")}</td><td><strong>{event.action}</strong>{event.reason_code&&<small className="platform-muted"> · {event.reason_code}</small>}</td><td>{event.entity_type}{event.entity_id?" · "+event.entity_id.slice(0,8)+"…":""}</td><td><span className={"platform-status "+event.outcome}>{event.outcome}</span></td><td>{event.actor_user_id?event.actor_user_id.slice(0,8)+"…":"System"}</td></tr>)}</tbody></table>{!auditEvents.length&&<p className="academic-no-data">No platform audit events have been recorded yet.</p>}</div>}</section><section className="platform-security-note"><ShieldCheck size={19}/><div><strong>Security boundary is intentional</strong><p>Super Admin manages institutions and branches without unrestricted access to student profiles, admissions, fees or private institution data. Additional controls will be added through narrowly scoped, audited workflows rather than broad database access.</p></div></section></>}
        <footer className="platform-footer"><span>ETHICAL LEARNER MANAGEMENT OS</span><span>Platform administration · Tenant isolation enforced</span></footer>
      </div>
    </main>
  </div>;
}
