import { useEffect, useMemo, useState, type FormEvent } from "react";
import { Building2, LoaderCircle, LogOut, RefreshCw, Search, ShieldCheck } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import { getSupabaseClient } from "./lib/supabase";

type Institution={id:string;slug:string;display_name:string;status:string;timezone:string;created_at:string};
type Branch={id:string;institution_id:string;display_name:string;status:string};
type Props={user:User;logout:()=>Promise<void>};

export default function PlatformAdmin({user,logout}:Props){
  const [institutions,setInstitutions]=useState<Institution[]>([]);
  const [branches,setBranches]=useState<Branch[]>([]);
  const [query,setQuery]=useState("");
  const [loading,setLoading]=useState(true);
  const [error,setError]=useState("");
  const [notice,setNotice]=useState("");
  const [saving,setSaving]=useState(false);
  const [showProvisionForm,setShowProvisionForm]=useState(false);
  const [showBranchForm,setShowBranchForm]=useState(false);
  const [provision,setProvision]=useState({slug:"",display_name:"",timezone:"Asia/Kolkata",branch_slug:"main",branch_name:"Main Branch",admin_email:""});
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
  async function provisionInstitution(e:FormEvent){
    e.preventDefault();setSaving(true);setError("");setNotice("");
    try{
      const {data,error:rpcError}=await getSupabaseClient().rpc("provision_institution_with_admin",{
        p_slug:provision.slug,p_display_name:provision.display_name,p_timezone:provision.timezone,
        p_initial_branch_slug:provision.branch_slug,p_initial_branch_name:provision.branch_name,
        p_initial_admin_email:provision.admin_email
      });
      if(rpcError)throw rpcError;
      setNotice("Institution and initial branch provisioned. A confirmed account was assigned institution-admin access.");
      setProvision({slug:"",display_name:"",timezone:"Asia/Kolkata",branch_slug:"main",branch_name:"Main Branch",admin_email:""});
      setShowProvisionForm(false);await load();
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not provision institution.");}
    finally{setSaving(false);}
  }
  async function createBranch(e:FormEvent){
    e.preventDefault();setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("create_institution_branch",{
        p_institution_id:branchForm.institution_id,p_slug:branchForm.slug,
        p_display_name:branchForm.display_name,p_timezone:branchForm.timezone||null
      });
      if(rpcError)throw rpcError;
      setNotice("Branch created and audited.");setBranchForm({institution_id:"",slug:"",display_name:"",timezone:""});setShowBranchForm(false);await load();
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
  return <main className="academic-workspace">
    <header className="academic-heading"><div><p className="eyebrow">PLATFORM CONTROL PLANE</p><h1>Super Admin</h1><p>Institution provisioning, branch lifecycle and platform-wide visibility.</p><p className="academic-help">Signed in as {user.email??"verified platform account"}</p></div><div className="academic-actions"><button className="academic-secondary" onClick={()=>setShowBranchForm(v=>!v)}>Add branch</button><button className="academic-primary" onClick={()=>setShowProvisionForm(v=>!v)}>Provision institution</button><button className="academic-secondary" onClick={()=>void load()} disabled={loading}><RefreshCw size={15}/> Refresh</button><button className="academic-secondary" onClick={()=>void logout()}><LogOut size={15}/> Sign out</button></div></header>
    <div className="academic-alert"><ShieldCheck size={16}/> Platform-level access verified. Provisioning and lifecycle changes are restricted to audited super-admin RPCs. Initial administrators must already have a confirmed account.</div>
    {error&&<div className="academic-alert academic-error" role="alert">{error}</div>}{notice&&<div className="academic-alert" role="status">{notice}</div>}
    {showProvisionForm&&<form className="academic-form" onSubmit={provisionInstitution}><h2>Provision institution and initial administrator</h2><label>Institution slug<input required pattern="[a-z0-9][a-z0-9-]{1,62}" value={provision.slug} onChange={e=>setProvision(v=>({...v,slug:e.target.value.toLowerCase()}))}/></label><label>Institution name<input required maxLength={160} value={provision.display_name} onChange={e=>setProvision(v=>({...v,display_name:e.target.value}))}/></label><label>Timezone<input required value={provision.timezone} onChange={e=>setProvision(v=>({...v,timezone:e.target.value}))}/></label><label>Initial branch slug<input required pattern="[a-z0-9][a-z0-9-]{1,62}" value={provision.branch_slug} onChange={e=>setProvision(v=>({...v,branch_slug:e.target.value.toLowerCase()}))}/></label><label>Initial branch name<input required maxLength={160} value={provision.branch_name} onChange={e=>setProvision(v=>({...v,branch_name:e.target.value}))}/></label><label>Initial administrator confirmed email<input required type="email" value={provision.admin_email} onChange={e=>setProvision(v=>({...v,admin_email:e.target.value.toLowerCase()}))}/></label><p className="academic-help">The selected email must belong to an existing Auth account with a confirmed email. The user receives institution-admin membership and can sign in immediately. Platform super-admin cannot assign themselves as the tenant admin.</p><div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowProvisionForm(false)}>Cancel</button><button className="academic-primary" disabled={saving}>{saving?<LoaderCircle className="spin" size={15}/>:<ShieldCheck size={15}/>} Provision securely</button></div></form>}
    {showBranchForm&&<form className="academic-form" onSubmit={createBranch}><h2>Create institution branch</h2><label>Institution<select required value={branchForm.institution_id} onChange={e=>setBranchForm(v=>({...v,institution_id:e.target.value}))}><option value="">Select active institution</option>{institutions.filter(x=>x.status==="active").map(x=><option key={x.id} value={x.id}>{x.display_name} · {x.slug}</option>)}</select></label><label>Branch slug<input required pattern="[a-z0-9][a-z0-9-]{1,62}" value={branchForm.slug} onChange={e=>setBranchForm(v=>({...v,slug:e.target.value.toLowerCase()}))}/></label><label>Branch name<input required maxLength={160} value={branchForm.display_name} onChange={e=>setBranchForm(v=>({...v,display_name:e.target.value}))}/></label><label>Timezone override (optional)<input value={branchForm.timezone} onChange={e=>setBranchForm(v=>({...v,timezone:e.target.value}))}/></label><div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowBranchForm(false)}>Cancel</button><button className="academic-primary" disabled={saving||!institutions.some(x=>x.id===branchForm.institution_id&&x.status==="active")}>Create branch</button></div></form>}
    <section className="stat-grid">
      {[["Institutions",institutions.length],["Active institutions",active],["Suspended institutions",suspended],["Active branches",activeBranches]].map(([label,value])=><article className="stat-card" key={String(label)}><div className="stat-top"><span>{label}</span><i className="blue"><Building2 size={17}/></i></div><strong className="stat-value">{loading?<LoaderCircle className="spin" size={20}/>:value}</strong></article>)}
    </section>
    <section className="academic-card">
      <div className="academic-card-head"><div><h2>Institution directory</h2><p>{visible.length} of {institutions.length} institutions</p></div><label className="platform-search"><Search size={15}/><input value={query} onChange={e=>setQuery(e.target.value)} placeholder="Search institutions"/></label></div>
      {loading?<div className="academic-empty"><LoaderCircle className="spin" size={22}/> Loading platform directory…</div>:<div className="academic-table-wrap"><table><thead><tr><th>Institution</th><th>Slug</th><th>Branches</th><th>Active branches</th><th>Status</th><th>Timezone</th><th>Created</th><th>Lifecycle</th></tr></thead><tbody>{visible.map(row=>{const scoped=branches.filter(b=>b.institution_id===row.id);return <tr key={row.id}><td><strong>{row.display_name}</strong></td><td>{row.slug}</td><td>{scoped.length}</td><td>{scoped.filter(b=>b.status==="active").length}</td><td><span className="academic-status">{row.status}</span></td><td>{row.timezone}</td><td>{new Date(row.created_at).toLocaleDateString("en-IN")}</td><td>{row.status==="closed"?"Terminal":<button className="academic-secondary" disabled={saving} onClick={()=>void changeInstitutionStatus(row.id,row.status==="active"?"suspended":"active")}>{row.status==="active"?"Suspend":"Reactivate"}</button>}</td></tr>;})}</tbody></table>{!visible.length&&<p className="academic-no-data">No institutions match this search.</p>}</div>}
    </section>
    <section className="academic-card"><div className="academic-card-head"><div><h2>Branch lifecycle</h2><p>{branches.length} branches across the visible institutions.</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Institution</th><th>Branch</th><th>Status</th><th>Lifecycle</th></tr></thead><tbody>{branches.map(branch=>{const institution=institutions.find(x=>x.id===branch.institution_id);return <tr key={branch.id}><td>{institution?.display_name??branch.institution_id.slice(0,8)}</td><td>{branch.display_name}</td><td><span className="academic-status">{branch.status}</span></td><td>{branch.status==="closed"?"Terminal":<button className="academic-secondary" disabled={saving||institution?.status!=="active"} onClick={()=>void changeBranchStatus(branch.id,branch.status==="active"?"suspended":"active")}>{branch.status==="active"?"Suspend":"Reactivate"}</button>}</td></tr>;})}</tbody></table>{!branches.length&&<p className="academic-no-data">No branches provisioned yet.</p>}</div></section>
    <section className="academic-card"><div className="academic-card-head"><div><h2>Platform access boundary</h2><p>Protected by platform-scoped role assignment and database RLS.</p></div></div><p className="academic-help">This account can view institution and branch directory records. It cannot read learner records, fee records, admission details or institution audit payloads through this directory.</p></section>
  </main>;
}
