import { useEffect,useMemo,useState } from "react";
import { CalendarCheck,CreditCard,FileText,GraduationCap,LoaderCircle } from "lucide-react";
import type { AccessContext } from "./lib/tenant-security";
import { getSupabaseClient } from "./lib/supabase";
type Props={access:AccessContext|null};
type Counts={learners:number;applications:number;attendance:number;fees:number};
export default function WorkspaceOverview({access}:Props){
  const scopes=useMemo(()=>(access?.memberships??[]).filter(m=>m.membershipStatus==="active").flatMap(m=>m.branches.filter(b=>b.status==="active"&&m.roles.some(r=>r.status==="active"&&(r.scope==="institution"||(r.scope==="branch"&&r.branchId===b.branchId)))).map(b=>({institutionId:m.institutionId,branchId:b.branchId}))).filter((x,i,a)=>a.findIndex(y=>y.institutionId===x.institutionId&&y.branchId===x.branchId)===i),[access]);
  const [counts,setCounts]=useState<Counts|null>(null);
  const [loading,setLoading]=useState(true);
  const [error,setError]=useState("");
  useEffect(()=>{
    let active=true;
    async function load(){
      setLoading(true);setError("");
      try{
        const db=getSupabaseClient();
        const grouped=new Map<string,string[]>();
        for(const s of scopes){const list=grouped.get(s.institutionId)??[];list.push(s.branchId);grouped.set(s.institutionId,list);}
        const totals:Counts={learners:0,applications:0,attendance:0,fees:0};
        for(const [institutionId,branchIds] of grouped){
          const [l,a,t,f]=await Promise.all([
            db.from("student_profiles").select("id",{count:"exact",head:true}).eq("institution_id",institutionId).in("branch_id",branchIds),
            db.from("admission_applications").select("id",{count:"exact",head:true}).eq("institution_id",institutionId).in("branch_id",branchIds),
            db.from("attendance_sessions").select("id",{count:"exact",head:true}).eq("institution_id",institutionId).in("branch_id",branchIds),
            db.from("fee_invoices").select("id",{count:"exact",head:true}).eq("institution_id",institutionId).in("branch_id",branchIds)
          ]);
          const fail=[l,a,t,f].find(x=>x.error);if(fail?.error)throw fail.error;
          totals.learners+=l.count??0;totals.applications+=a.count??0;totals.attendance+=t.count??0;totals.fees+=f.count??0;
        }
        if(active)setCounts(totals);
      }catch(cause){if(active)setError(cause instanceof Error?cause.message:"Dashboard metrics could not be loaded.");}
      finally{if(active)setLoading(false);}
    }
    void load();return()=>{active=false;};
  },[scopes]);
  const items=[{label:"Active learners",value:counts?.learners,Icon:GraduationCap,note:"Visible learner profiles"},{label:"Applications",value:counts?.applications,Icon:FileText,note:"Admission applications"},{label:"Attendance sessions",value:counts?.attendance,Icon:CalendarCheck,note:"Scheduled sessions"},{label:"Fee invoices",value:counts?.fees,Icon:CreditCard,note:"Invoices in selected branches"}];
  return <><section className="stat-grid">{items.map(({label,value,Icon,note})=><article className="stat-card" key={label}><div className="stat-top"><span>{label}</span><i className="blue"><Icon size={18}/></i></div><strong className="stat-value">{loading?<LoaderCircle className="spin" size={20}/>:value??"—"}</strong><span className="stat-foot">{note}</span></article>)}</section>{error&&<div className="academic-alert academic-error" role="alert">{error}</div>}{!scopes.length&&!loading&&<div className="academic-alert">No active branch scope is assigned to this account.</div>}</>;
}
