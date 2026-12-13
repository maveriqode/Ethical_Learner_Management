import { useEffect, useMemo, useState, type FormEvent } from "react";
import { ArrowLeft, Building2, Copy, GitBranch, KeyRound, LayoutDashboard, LoaderCircle, Plus, RefreshCw, ShieldCheck, Users } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import type { AccessContext, AppRole } from "./lib/tenant-security";
import { getSupabaseClient } from "./lib/supabase";

type Institution={id:string;display_name:string;status:string};
type Branch={id:string;institution_id:string;display_name:string;status:string};
type ManagedUser={user_id:string;display_name:string|null;login_id:string|null;role:AppRole;scope_type:string;branch_id:string|null;role_status:string;membership_status:string;created_at:string};
type ProvisionRole=Extract<AppRole,"admin"|"admissions"|"finance"|"mentor"|"student">;
type Credentials={loginId:string;password:string;displayName:string;role:string};
type PendingAccount={userId:string;institutionId:string;branchId:string|null;role:ProvisionRole;displayName:string};
const roleNames:Record<string,string>={admin:"Institution Admin",admissions:"Staff · Admissions",finance:"Staff · Finance",mentor:"Teacher / Mentor",student:"Student"};
const roleLabel=(role:string)=>roleNames[role]??role;
const safeError=(message:string)=>message.includes("account_already_exists")?"This email already has an Auth account. Use the verified existing-account attachment action.":message.includes("verified_existing_account_required")?"No confirmed Auth account was found for this exact email. Verify the address and try again.":message.includes("existing_account_attachment_not_authorized")?"Only an authorized Super Admin can attach this existing account to an active institution.":message.includes("staging_workflow_disabled")?"Temporary account provisioning is disabled outside the staging project.":message.includes("not_authorized")?"Your account does not have permission to manage users in this institution.": "The account operation could not be completed. Check your permissions and try again.";

export default function UserProvisioning({user,access,onBack}:{user:User;access:AccessContext|null;onBack:()=>void}){
  const isSuperAdmin=Boolean(access?.platformRoles?.some(r=>r.role==="super_admin"&&r.status==="active"));
  const adminMemberships=useMemo(()=>access?.memberships.filter(m=>m.membershipStatus==="active"&&m.roles.some(r=>r.role==="admin"&&r.status==="active"))??[],[access]);
  const [institutions,setInstitutions]=useState<Institution[]>([]);
  const [branches,setBranches]=useState<Branch[]>([]);
  const [accounts,setAccounts]=useState<ManagedUser[]>([]);
  const [institutionId,setInstitutionId]=useState("");
  const [displayName,setDisplayName]=useState("");
  const [email,setEmail]=useState("");
  const [role,setRole]=useState<ProvisionRole>("student");
  const [branchId,setBranchId]=useState("");
  const [credentials,setCredentials]=useState<Credentials|null>(null);
  const [pendingAccount,setPendingAccount]=useState<PendingAccount|null>(null);
  const [busy,setBusy]=useState(false);
  const [loading,setLoading]=useState(true);
  const [error,setError]=useState("");
  const [notice,setNotice]=useState("");

  async function loadInstitutions(){
    const db=getSupabaseClient();
    const ids=isSuperAdmin?null:adminMemberships.map(m=>m.institutionId);
    if(!isSuperAdmin&&!ids?.length){setInstitutions([]);setLoading(false);return;}
    let query=db.from("institutions").select("id,display_name,status").eq("status","active").order("display_name");
    if(ids)query=query.in("id",ids);
    const {data,error:loadError}=await query;
    if(loadError)throw loadError;
    const rows=(data??[]) as Institution[];
    setInstitutions(rows);
    setInstitutionId(current=>rows.some(x=>x.id===current)?current:rows[0]?.id??"");
  }
  async function loadScope(id:string){
    if(!id){setBranches([]);setAccounts([]);return;}
    const db=getSupabaseClient();
    const [branchResult,accountResult]=await Promise.all([
      db.from("branches").select("id,institution_id,display_name,status").eq("institution_id",id).eq("status","active").order("display_name"),
      db.rpc("list_managed_user_accounts",{p_institution_id:id}),
    ]);
    if(branchResult.error)throw branchResult.error;
    if(accountResult.error)throw accountResult.error;
    setBranches((branchResult.data??[]) as Branch[]);
    setAccounts((accountResult.data??[]) as ManagedUser[]);
  }
  async function reload(){
    setLoading(true);setError("");
    try{await loadInstitutions();}
    catch{setError("Institution access could not be loaded. Check your active role and tenant permissions.");}
    finally{setLoading(false);}
  }
  useEffect(()=>{void reload();},[]);
  useEffect(()=>{if(institutionId){setLoading(true);void loadScope(institutionId).catch(()=>setError("Users or branches could not be loaded for this institution.")).finally(()=>setLoading(false));}},[institutionId]);
  const allowedRoles:ProvisionRole[]=isSuperAdmin?["admin","admissions","finance","mentor","student"]:["admissions","finance","mentor","student"];
  const needsBranch=role==="mentor"||role==="student";
  const branchAllowed=role!=="admin";
  async function createAccount(event:FormEvent){
    event.preventDefault();setBusy(true);setError("");setNotice("");setCredentials(null);setPendingAccount(null);
    try{
      const cleanName=displayName.trim();
      const selectedBranch=branchAllowed?(branchId||null):null;
      const {data,error:invokeError}=await getSupabaseClient().functions.invoke("staging-user-provision",{
        body:{action:"create",institutionId,branchId:selectedBranch,role,email:email.trim().toLowerCase(),displayName:cleanName}
      });
      if(invokeError||!data?.userId||!data?.temporaryPassword)throw new Error(data?.error??invokeError?.message??"account_creation_failed");
      setCredentials({loginId:"Pending email confirmation",password:data.temporaryPassword,displayName:cleanName,role:roleLabel(role)});
      setPendingAccount({userId:data.userId,institutionId,branchId:selectedBranch,role,displayName:cleanName});
      setNotice("Auth account created but not activated. Confirm the email address manually in Supabase Auth → Users, then finalize this account below.");
      setDisplayName("");setEmail("");setBranchId("");
    }catch(cause){setError(safeError(cause instanceof Error?cause.message:"account_creation_failed"));}
    finally{setBusy(false);}
  }
  async function attachExistingAccount(){
    if(!isSuperAdmin||role!=="admin"||!institutionId)return;
    setBusy(true);setError("");setNotice("");setCredentials(null);setPendingAccount(null);
    try{
      const cleanName=displayName.trim();
      const normalizedEmail=email.trim().toLowerCase();
      const {data,error:invokeError}=await getSupabaseClient().functions.invoke("staging-user-provision",{
        body:{action:"attach-existing",institutionId,branchId:null,role:"admin",email:normalizedEmail,displayName:cleanName}
      });
      if(invokeError||!data?.loginId)throw new Error(data?.error??invokeError?.message??"existing_account_attachment_failed");
      setCredentials({loginId:data.loginId,password:"",displayName:cleanName,role:roleLabel("admin")});
      setDisplayName("");setEmail("");
      setNotice("Existing verified Auth account attached as Institution Admin. Its existing password was not changed. Ask the account owner to sign in using their existing password.");
      await loadScope(institutionId);
    }catch(cause){setError(safeError(cause instanceof Error?cause.message:"existing_account_attachment_failed"));}
    finally{setBusy(false);}
  }
  async function finalizeAccount(){
    if(!pendingAccount)return;
    setBusy(true);setError("");setNotice("");
    try{
      const {data,error:invokeError}=await getSupabaseClient().functions.invoke("staging-user-provision",{
        body:{action:"activate",...pendingAccount}
      });
      if(invokeError||!data?.loginId)throw new Error(data?.error??invokeError?.message??"account_activation_failed");
      setCredentials(current=>current?{...current,loginId:data.loginId}:null);
      setPendingAccount(null);
      setNotice("Account activated. The user can now sign in with the generated Login ID and temporary password.");
      await loadScope(institutionId);
    }catch(cause){
      const message=cause instanceof Error?cause.message:"account_activation_failed";
      setError(message.includes("email_confirmation_required")?"Email is not confirmed yet. Confirm the correct address in Supabase Auth → Users, then retry.":safeError(message));
    }finally{setBusy(false);}
  }
  async function resetPassword(account:ManagedUser){
    setBusy(true);setError("");setNotice("");setCredentials(null);
    try{
      const {data,error:invokeError}=await getSupabaseClient().functions.invoke("staging-user-provision",{
        body:{action:"reset-password",institutionId,userId:account.user_id}
      });
      if(invokeError||!data?.temporaryPassword)throw new Error(data?.error??invokeError?.message??"password_reset_failed");
      setCredentials({loginId:account.login_id??"Login ID unavailable",password:data.temporaryPassword,displayName:account.display_name??"User",role:roleLabel(account.role)});
      setNotice("Temporary password reset. Share it securely; it will not be emailed.");
    }catch(cause){setError(safeError(cause instanceof Error?cause.message:"password_reset_failed"));}
    finally{setBusy(false);}
  }
  async function copy(value:string,label:string){
    try{await navigator.clipboard.writeText(value);setNotice(label+" copied. Share it through a private channel.");}
    catch{setError("Clipboard access is unavailable. Select and copy the value manually.");}
  }
  return <div className="platform-shell platform-user-shell">
    <aside className="platform-sidebar">
      <div className="platform-brand"><span><Building2 size={20}/></span><div><strong>ETHICAL LEARNER</strong><small>PLATFORM CONTROL</small></div></div>
      <div className="platform-account"><div className="platform-account-icon"><ShieldCheck size={18}/></div><div><strong>{isSuperAdmin?"Super Admin":"Institution Admin"}</strong><small>{isSuperAdmin?"Platform-level access":"Institution-scoped access"}</small></div><i/></div>
      <p className="platform-nav-label">CONTROL CENTER</p>
      <nav className="platform-nav" aria-label="Platform administration">
        <button onClick={onBack}><LayoutDashboard size={17}/><span>Overview</span><ArrowLeft size={14}/></button>
        <button onClick={onBack}><Building2 size={17}/><span>Institutions</span><ArrowLeft size={14}/></button>
        <button onClick={onBack}><GitBranch size={17}/><span>Branches</span><ArrowLeft size={14}/></button>
        <button className="active" aria-current="page"><Users size={17}/><span>User management</span><Users size={14}/></button>
      </nav>
      <div className="platform-sidebar-foot"><div className="platform-user"><div className="platform-user-avatar">{(user.email??"EL").slice(0,2).toUpperCase()}</div><div><strong>{access?.loginId??"Verified administrator"}</strong><small>Secure staging session</small></div></div><button className="platform-logout" onClick={onBack}><ArrowLeft size={16}/> Back to platform</button></div>
    </aside>
    <main className="platform-main">
      <header className="platform-topbar"><div><span>Platform</span><ArrowLeft size={14}/><strong>User management</strong></div><div className="platform-top-actions"><span className="platform-secure"><ShieldCheck size={14}/> Secure session</span><button onClick={()=>void reload()} disabled={loading}><RefreshCw size={15}/> Refresh</button></div></header>
      <div className="platform-content">
      <div className="access-page platform-user-management">
    <div className="access-head">
      <button className="access-back" onClick={onBack}><ArrowLeft size={15}/> Back to dashboard</button>
      <div className="access-title-row"><div><p className="eyebrow">USER & ACCESS MANAGEMENT</p><h1>Manage accounts</h1><p>Create role-based logins and manage temporary staging credentials.</p></div><button className="access-refresh" onClick={()=>void reload()} disabled={loading}><RefreshCw size={15}/> Refresh</button></div>
    </div>
    <div className="access-alert"><ShieldCheck size={16}/> STAGING ONLY — Email delivery is paused. Accounts are manually provisioned with confirmed Auth email and one-time temporary passwords for this demo. Do not use this workflow in production.</div>
    {error&&<div className="access-alert access-alert-error" role="alert">{error}</div>}
    {notice&&<div className="access-alert" role="status">{notice}</div>}
    {!institutions.length&&!loading&&<section className="access-card"><h2>No institution access</h2><p>Only Super Admins and active Institution Admins can provision accounts.</p></section>}
    {institutions.length>0&&<>
      <div className="access-scope"><ShieldCheck size={17}/><label htmlFor="provision-institution">Institution</label><select id="provision-institution" value={institutionId} onChange={e=>{setInstitutionId(e.target.value);setBranchId("");setCredentials(null);}}>{institutions.map(x=><option key={x.id} value={x.id}>{x.display_name}</option>)}</select><span>{isSuperAdmin?"Platform-wide institution access":"Restricted to your institution"}</span></div>
      <section className="access-card" style={{marginBottom:18}}>
        <div className="access-card-heading"><div><span className="access-card-icon"><Plus size={17}/></span><div><h2>Create a user account</h2><p>Unique login ID and random temporary password are generated automatically.</p></div></div></div>
        <form className="access-form" onSubmit={createAccount}>
          <label>Full name<input value={displayName} onChange={e=>setDisplayName(e.target.value)} required minLength={2} maxLength={120} placeholder="Enter user's full name"/></label>
          <label>Email address<input type="email" value={email} onChange={e=>setEmail(e.target.value)} required maxLength={254} placeholder="user@institution.edu"/></label>
          <label>Role<select value={role} onChange={e=>{setRole(e.target.value as ProvisionRole);setBranchId("");}}>{allowedRoles.map(r=><option key={r} value={r}>{roleLabel(r)}</option>)}</select></label>
          <label>Branch{needsBranch?" · required":" · optional"}<select disabled={!branchAllowed} value={branchId} onChange={e=>setBranchId(e.target.value)} required={needsBranch}><option value=""> {needsBranch?"Select branch":"Institution-wide access"} </option>{branches.map(b=><option key={b.id} value={b.id}>{b.display_name}</option>)}</select></label>
          <div className="academic-help">Institution Admin accounts can only be created by Super Admin. Institution Admins can create admissions staff, finance staff, teachers/mentors and students inside their own institution.</div>
          <button className="access-submit" disabled={busy||loading||!institutionId||(needsBranch&&!branchId)}>{busy?<LoaderCircle className="spin" size={16}/>:<Plus size={16}/>} Create account</button>
          {isSuperAdmin&&role==="admin"&&<button type="button" className="access-refresh" style={{gridColumn:"1/-1",justifyContent:"center",minHeight:42}} disabled={busy||loading||!institutionId||displayName.trim().length<2||!/^\\S+@\\S+\\.\\S+$/.test(email.trim())} onClick={()=>void attachExistingAccount()}><ShieldCheck size={15}/> Attach existing verified account</button>}
        </form>
      </section>
      {credentials&&<section className="access-card" style={{marginBottom:18,border:"1px solid var(--accent,#8b7cff)"}}>
        <div className="access-card-heading"><div><span className="access-card-icon access-icon-blue"><KeyRound size={17}/></span><div><h2>One-time login credentials</h2><p>{credentials.displayName} · {credentials.role}</p></div></div></div>
        <div className="access-form">
          <label>Login ID<div style={{display:"flex",gap:8}}><input readOnly value={credentials.loginId}/><button type="button" className="access-refresh" onClick={()=>void copy(credentials.loginId,"Login ID")}><Copy size={15}/> Copy</button></div></label>
          {credentials.password?<label>Temporary password<div style={{display:"flex",gap:8}}><input readOnly value={credentials.password}/><button type="button" className="access-refresh" onClick={()=>void copy(credentials.password,"Temporary password")}><Copy size={15}/> Copy</button></div></label>:<p className="academic-help">Existing password unchanged. The account owner should use their current password.</p>}
        </div>
        {pendingAccount&&<div className="academic-help">Step 1: verify the email address with the account owner. Step 2: in Supabase Dashboard → Authentication → Users, open this pending user and confirm the email. Step 3: return here and finalize activation. No email is sent by this temporary staging workflow.<button type="button" className="access-submit" style={{marginTop:12}} disabled={busy} onClick={()=>void finalizeAccount()}>{busy?<LoaderCircle className="spin" size={16}/>:<ShieldCheck size={16}/>} Finalize after email confirmation</button></div>}
        {!pendingAccount&&<p className="academic-help">Ask the user to sign in with this ID and temporary password, then change the password immediately. Credentials are not stored in the application database or sent by email.</p>}
      </section>}
      <section className="access-card access-wide">
        <div className="access-card-heading"><div><span className="access-card-icon access-icon-blue"><Users size={17}/></span><div><h2>Institution users</h2><p>{accounts.length} role assignments · Login IDs are safe to display; email addresses are not exposed here.</p></div></div></div>
        {loading?<div className="access-loading"><LoaderCircle className="spin"/> Loading accounts…</div>:accounts.length?<div className="access-table-wrap"><table className="access-table"><thead><tr><th>User</th><th>Login ID</th><th>Role</th><th>Scope</th><th>Status</th><th>Credential</th></tr></thead><tbody>{accounts.map((a,i)=><tr key={a.user_id+"-"+a.role+"-"+i}><td>{a.display_name??"User"}<small>{a.user_id.slice(0,8)}…</small></td><td><strong>{a.login_id??"—"}</strong></td><td>{roleLabel(a.role)}</td><td>{a.scope_type==="branch"?"Branch":"Institution"}{a.branch_id?<small>{a.branch_id.slice(0,8)}…</small>:null}</td><td>{a.role_status} / {a.membership_status}</td><td><button className="table-action-danger" disabled={busy||a.user_id===user.id||a.role==="super_admin"||a.role_status!=="active"||a.membership_status!=="active"||(!isSuperAdmin&&a.role==="admin")} onClick={()=>void resetPassword(a)}>Reset password</button></td></tr>)}</tbody></table></div>:<p className="access-empty">No user accounts are assigned to this institution yet.</p>}
      </section>
    </>}
      </div>
      </div>
    </main>
  </div>;
}
