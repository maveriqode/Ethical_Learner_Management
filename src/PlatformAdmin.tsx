import { useEffect, useMemo, useState } from "react";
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
  useEffect(()=>{void load();},[]);
  const visible=useMemo(()=>institutions.filter(x=>(x.display_name+" "+x.slug+" "+x.status).toLowerCase().includes(query.toLowerCase())),[institutions,query]);
  const active=institutions.filter(x=>x.status==="active").length;
  const suspended=institutions.filter(x=>x.status==="suspended").length;
  const activeBranches=branches.filter(x=>x.status==="active").length;
  return <main className="academic-workspace">
    <header className="academic-heading"><div><p className="eyebrow">PLATFORM CONTROL PLANE</p><h1>Super Admin</h1><p>Institution directory and platform-wide visibility.</p><p className="academic-help">Signed in as {user.email??"verified platform account"}</p></div><div className="academic-actions"><button className="academic-secondary" onClick={()=>void load()} disabled={loading}><RefreshCw size={15}/> Refresh</button><button className="academic-secondary" onClick={()=>void logout()}><LogOut size={15}/> Sign out</button></div></header>
    <div className="academic-alert"><ShieldCheck size={16}/> Platform-level access verified. This directory is read-only; institution provisioning and suspension require a separate audited workflow.</div>
    {error&&<div className="academic-alert academic-error" role="alert">{error}</div>}
    <section className="stat-grid">
      {[["Institutions",institutions.length],["Active institutions",active],["Suspended institutions",suspended],["Active branches",activeBranches]].map(([label,value])=><article className="stat-card" key={String(label)}><div className="stat-top"><span>{label}</span><i className="blue"><Building2 size={17}/></i></div><strong className="stat-value">{loading?<LoaderCircle className="spin" size={20}/>:value}</strong></article>)}
    </section>
    <section className="academic-card">
      <div className="academic-card-head"><div><h2>Institution directory</h2><p>{visible.length} of {institutions.length} institutions</p></div><label className="platform-search"><Search size={15}/><input value={query} onChange={e=>setQuery(e.target.value)} placeholder="Search institutions"/></label></div>
      {loading?<div className="academic-empty"><LoaderCircle className="spin" size={22}/> Loading platform directory…</div>:<div className="academic-table-wrap"><table><thead><tr><th>Institution</th><th>Slug</th><th>Branches</th><th>Active branches</th><th>Status</th><th>Timezone</th><th>Created</th></tr></thead><tbody>{visible.map(row=>{const scoped=branches.filter(b=>b.institution_id===row.id);return <tr key={row.id}><td><strong>{row.display_name}</strong></td><td>{row.slug}</td><td>{scoped.length}</td><td>{scoped.filter(b=>b.status==="active").length}</td><td><span className="academic-status">{row.status}</span></td><td>{row.timezone}</td><td>{new Date(row.created_at).toLocaleDateString("en-IN")}</td></tr>;})}</tbody></table>{!visible.length&&<p className="academic-no-data">No institutions match this search.</p>}</div>}
    </section>
    <section className="academic-card"><div className="academic-card-head"><div><h2>Platform access boundary</h2><p>Protected by platform-scoped role assignment and database RLS.</p></div></div><p className="academic-help">This account can view institution and branch directory records. It cannot read learner records, fee records, admission details or institution audit payloads through this directory.</p></section>
  </main>;
}
