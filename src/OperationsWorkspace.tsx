import { useCallback, useEffect, useMemo, useState, type FormEvent } from "react";
import { Activity, AlertCircle, BadgeCheck, CalendarClock, ClipboardList, CreditCard, LoaderCircle, MessageSquare, Plus, RefreshCw, Users } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import type { AccessContext } from "./lib/tenant-security";
import { getSupabaseClient } from "./lib/supabase";

type ModuleName = "Assessments" | "Fees & finance" | "Live classes" | "Certificates" | "Communication" | "Reports";
type Row = Record<string, string | number | null>;
type Props = { module: ModuleName; user: User; access: AccessContext | null; onBack: () => void };
const configs: Record<ModuleName,{table:string;title:string;description:string;icon:typeof Activity;columns:Array<[string,string]>}> = {
  "Assessments":{table:"assessments",title:"Assessments",description:"Create assessments and review learner submissions.",icon:ClipboardList,columns:[["title","Assessment"],["assessment_type","Type"],["total_marks","Total marks"],["status","Status"],["opens_at","Opens"]]},
  "Fees & finance":{table:"fee_invoices",title:"Fees & finance",description:"Track invoices and manually reconcile receipts. No payment gateway is enabled.",icon:CreditCard,columns:[["invoice_number","Invoice"],["student_profile_id","Learner"],["total_minor","Total (minor units)"],["currency","Currency"],["status","Status"],["due_date","Due date"]]},
  "Live classes":{table:"live_class_sessions",title:"Live classes",description:"Schedule sessions and store provider join links. Provider integration requires credentials.",icon:CalendarClock,columns:[["title","Class"],["provider","Provider"],["starts_at","Starts"],["ends_at","Ends"],["status","Status"]]},
  "Certificates":{table:"learner_certificates",title:"Certificates",description:"Prepare, issue and revoke institution certificates.",icon:BadgeCheck,columns:[["certificate_number","Certificate"],["title","Title"],["student_profile_id","Learner"],["status","Status"],["issued_at","Issued"]]},
  "Communication":{table:"institution_announcements",title:"Communication",description:"Draft and publish institution announcements.",icon:MessageSquare,columns:[["title","Announcement"],["audience","Audience"],["status","Status"],["publish_at","Publish time"],["created_at","Created"]]},
  "Reports":{table:"",title:"Reports & analytics",description:"Branch-scoped operational record counts based on currently visible rows.",icon:Activity,columns:[]},
};
export default function OperationsWorkspace({module,user,access,onBack}:Props){
  const config=configs[module];
  const scopes=useMemo(()=>(access?.memberships??[]).filter(m=>m.membershipStatus==="active").flatMap(m=>m.branches.filter(b=>b.status==="active").map(b=>({institutionId:m.institutionId,branchId:b.branchId}))).filter((x,i,a)=>a.findIndex(y=>y.institutionId===x.institutionId&&y.branchId===x.branchId)===i),[access]);
  const [scopeKey,setScopeKey]=useState("");
  const scope=scopes.find(s=>s.institutionId+":"+s.branchId===scopeKey)??scopes[0];
  const [rows,setRows]=useState<Row[]>([]);
  const [receipts,setReceipts]=useState<Row[]>([]);
  const [showReceiptForm,setShowReceiptForm]=useState(false);
  const [reportCounts,setReportCounts]=useState<Array<[string,number]>>([]);
  const [loading,setLoading]=useState(false);
  const [saving,setSaving]=useState(false);
  const [error,setError]=useState("");
  const [notice,setNotice]=useState("");
  const [showForm,setShowForm]=useState(false);
  const [fields,setFields]=useState<Record<string,string>>({});
  const writeRoles: string[]=module==="Fees & finance"?["admin","finance"]:module==="Assessments"||module==="Live classes"?["admin","mentor"]:module==="Certificates"||module==="Communication"?["admin","admissions"]:[];
  const canWrite=Boolean(scope&&access?.memberships.some(m=>m.institutionId===scope.institutionId&&m.membershipStatus==="active"&&m.roles.some(r=>r.status==="active"&&writeRoles.includes(r.role))));
  const canIssueCertificates=Boolean(scope&&access?.memberships.some(m=>m.institutionId===scope.institutionId&&m.membershipStatus==="active"&&m.roles.some(r=>r.role==="admin"&&r.status==="active")));
  const load=useCallback(async()=>{
    if(!scope)return;
    setLoading(true);setError("");
    try{
      const db=getSupabaseClient();
      if(module==="Reports"){
        const targets:[string,string][]=[["Learners","student_profiles"],["Admissions","admission_enquiries"],["Courses","courses"],["Attendance sessions","attendance_sessions"],["Invoices","fee_invoices"],["Assessments","assessments"],["Certificates","learner_certificates"]];
        const counts=await Promise.all(targets.map(async([label,table])=>{
          const q=await db.from(table).select("id",{count:"exact",head:true}).eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId);
          if(q.error)throw q.error;return [label,q.count??0] as [string,number];
        }));
        setReportCounts(counts);setRows([]);
      }else{
        if(module==="Fees & finance"){
          const [invoices,receiptRows]=await Promise.all([
            db.from("fee_invoices").select("*").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("created_at",{ascending:false}).limit(100),
            db.from("fee_receipts").select("*").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("received_at",{ascending:false}).limit(100)
          ]);
          if(invoices.error)throw invoices.error;if(receiptRows.error)throw receiptRows.error;
          setRows((invoices.data??[]) as Row[]);setReceipts((receiptRows.data??[]) as Row[]);
        }else{
        const q=await db.from(config.table).select("*").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("created_at",{ascending:false}).limit(100);
        if(q.error)throw q.error;setRows((q.data??[]) as Row[]);
        }
      }
    }catch(e){setError(e instanceof Error?e.message:"Could not load this module.");}
    finally{setLoading(false);}
  },[scope,module,config.table]);
  useEffect(()=>{void load();},[load]);
  const set=(key:string,value:string)=>setFields(old=>({...old,[key]:value}));
  async function invoiceAction(id:string,action:"issue_fee_invoice"|"void_fee_invoice"){
    try{const {error:e}=await getSupabaseClient().rpc(action,{p_invoice_id:id});if(e)throw e;setNotice(action==="issue_fee_invoice"?"Invoice issued and ready for receipts.":"Invoice voided.");await load();}
    catch(e){setError(e instanceof Error?e.message:"Invoice action failed.");}
  }
  async function certificateAction(id:string,action:"issue_learner_certificate"|"revoke_learner_certificate"){
    try{const {error:e}=await getSupabaseClient().rpc(action,{p_certificate_id:id});if(e)throw e;setNotice(action==="issue_learner_certificate"?"Certificate issued.":"Certificate revoked.");await load();}
    catch(e){setError(e instanceof Error?e.message:"Certificate action failed.");}
  }
  async function updateAnnouncementStatus(id:string,status:"draft"|"published"|"archived"){
    try{const {error:e}=await getSupabaseClient().from("institution_announcements").update({status,updated_at:new Date().toISOString()}).eq("id",id);if(e)throw e;setNotice(status==="published"?"Announcement published to the in-app inbox.":"Announcement status updated.");await load();}
    catch(e){setError(e instanceof Error?e.message:"Could not update announcement status.");}
  }
  async function updateAssessmentStatus(id:string,status:"draft"|"published"|"closed"|"archived"){
    try{const {error:e}=await getSupabaseClient().from("assessments").update({status,updated_at:new Date().toISOString()}).eq("id",id);if(e)throw e;setNotice("Assessment status updated.");await load();}
    catch(e){setError(e instanceof Error?e.message:"Could not update assessment status.");}
  }
  async function submit(e:FormEvent){
    e.preventDefault();if(!scope)return;setSaving(true);setError("");setNotice("");
    try{
      const db=getSupabaseClient();let payload:Record<string,unknown>={institution_id:scope.institutionId,branch_id:scope.branchId};
      if(module==="Assessments")payload={...payload,batch_id:fields.batch_id,title:fields.title?.trim(),assessment_type:fields.assessment_type||"assignment",total_marks:Number(fields.total_marks),instructions:fields.instructions||null,created_by:user.id};
      if(module==="Fees & finance" && showReceiptForm){payload={...payload,invoice_id:fields.invoice_id,amount_minor:Number(fields.amount_minor),currency:(fields.currency||"INR").toUpperCase(),method:fields.method||"upi_manual",reference_note:fields.reference_note||null,recorded_by:user.id,status:"recorded"};}
      else if(module==="Fees & finance")payload={...payload,student_profile_id:fields.student_profile_id,invoice_number:fields.invoice_number?.trim(),subtotal_minor:Number(fields.subtotal_minor),tax_minor:Number(fields.tax_minor||0),due_date:fields.due_date||null,description:fields.description||null,created_by:user.id};
      if(module==="Live classes")payload={...payload,batch_id:fields.batch_id,title:fields.title?.trim(),provider:fields.provider||"external",join_url:fields.join_url||null,starts_at:new Date(fields.starts_at).toISOString(),ends_at:new Date(fields.ends_at).toISOString(),created_by:user.id};
      if(module==="Certificates")payload={...payload,student_profile_id:fields.student_profile_id,certificate_number:fields.certificate_number?.trim(),title:fields.title?.trim()};
      if(module==="Communication")payload={...payload,title:fields.title?.trim(),body:fields.body?.trim(),audience:fields.audience||"all",status:"draft",created_by:user.id};
      const targetTable=module==="Fees & finance"&&showReceiptForm?"fee_receipts":config.table;
      const q=await db.from(targetTable).insert(payload);
      if(q.error)throw q.error;
      setNotice("Record created successfully.");setFields({});setShowForm(false);setShowReceiptForm(false);await load();
    }catch(e){setError(e instanceof Error?e.message:"Could not save the record.");}
    finally{setSaving(false);}
  }
  const field=(key:string,label:string,type="text",required=true)=><label key={key}>{label}<input type={type} value={fields[key]??""} onChange={e=>set(key,e.target.value)} required={required}/></label>;
  return <section className="academic-workspace">
    <div className="academic-heading"><div><p className="eyebrow">INSTITUTION OPERATIONS</p><h1>{config.title}</h1><p>{config.description}</p></div><button className="back-button" onClick={onBack}>‹ Back to overview</button></div>
    <div className="academic-toolbar"><label>Branch scope<select value={scope?scope.institutionId+":"+scope.branchId:""} onChange={e=>setScopeKey(e.target.value)}>{!scopes.length&&<option value="">No active branch access</option>}{scopes.map(s=><option key={s.branchId} value={s.institutionId+":"+s.branchId}>{s.institutionId.slice(0,8)} · {s.branchId.slice(0,8)}</option>)}</select></label><div className="academic-actions"><button className="academic-secondary" onClick={()=>void load()} disabled={loading}><RefreshCw size={15}/> Refresh</button>{module!=="Reports"&&canWrite&&<><button className="academic-primary" onClick={()=>{setShowForm(v=>!v);setShowReceiptForm(false);}}><Plus size={15}/> Create</button>{module==="Fees & finance"&&<button className="academic-secondary" onClick={()=>{setShowReceiptForm(v=>!v);setShowForm(false);}}><Plus size={15}/> Record receipt</button>}</>}</div></div>
    {error&&<div className="academic-alert academic-error" role="alert"><AlertCircle size={16}/>{error}</div>}{notice&&<div className="academic-alert" role="status">{notice}</div>}
    {(showForm||showReceiptForm)&&<form className="academic-form" onSubmit={submit}><h2>{showReceiptForm?"Record manual fee receipt":`New ${config.title.toLowerCase()} record`}</h2>
      {module==="Assessments"&&<>{field("batch_id","Batch ID")}{field("title","Assessment title")}{field("total_marks","Total marks","number")}<label>Type<select value={fields.assessment_type??"assignment"} onChange={e=>set("assessment_type",e.target.value)}><option value="assignment">Assignment</option><option value="quiz">Quiz</option><option value="exam">Exam</option><option value="project">Project</option></select></label><label>Instructions<textarea value={fields.instructions??""} onChange={e=>set("instructions",e.target.value)}/></label></>}
      {module==="Fees & finance"&&showReceiptForm&&<>{field("invoice_id","Invoice ID")}{field("amount_minor","Amount (paise)","number")}{field("currency","Currency code","text",false)}<label>Method<select value={fields.method??"upi_manual"} onChange={e=>set("method",e.target.value)}><option value="upi_manual">UPI (manual)</option><option value="cash">Cash</option><option value="bank_transfer">Bank transfer</option><option value="cheque">Cheque</option><option value="other">Other</option></select></label>{field("reference_note","Reference note","text",false)}<p className="academic-help">Receipt is immutable once recorded. The database checks currency, invoice balance and concurrent overpayments.</p></>}
      {module==="Fees & finance"&&!showReceiptForm&&<>{field("student_profile_id","Learner profile ID")}{field("invoice_number","Invoice number")}{field("subtotal_minor","Subtotal (paise)","number")}{field("tax_minor","Tax (paise)","number",false)}{field("due_date","Due date","date",false)}{field("description","Description","text",false)}<p className="academic-help">Amounts are stored in minor units (₹1 = 100 paise). This creates an invoice only; payment collection is not connected.</p></>}
      {module==="Live classes"&&<>{field("batch_id","Batch ID")}{field("title","Class title")}{field("starts_at","Starts at","datetime-local")}{field("ends_at","Ends at","datetime-local")}<label>Provider<select value={fields.provider??"external"} onChange={e=>set("provider",e.target.value)}><option value="external">External</option><option value="zoom">Zoom</option><option value="google_meet">Google Meet</option><option value="teams">Microsoft Teams</option></select></label>{field("join_url","Join URL","url",false)}</>}
      {module==="Certificates"&&<>{field("student_profile_id","Learner profile ID")}{field("certificate_number","Certificate number")}{field("title","Certificate title")}<p className="academic-help">New certificates are created as drafts. Issuance requires the authorized review workflow.</p></>}
      {module==="Communication"&&<>{field("title","Announcement title")}<label>Message<textarea required value={fields.body??""} onChange={e=>set("body",e.target.value)}/></label><label>Audience<select value={fields.audience??"all"} onChange={e=>set("audience",e.target.value)}><option value="all">All members</option><option value="students">Students</option><option value="mentors">Mentors</option><option value="staff">Staff</option></select></label></>}
      <div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>{setShowForm(false);setShowReceiptForm(false);}}>Cancel</button><button className="academic-primary" disabled={saving}>{saving?<LoaderCircle className="spin" size={15}/>:<Plus size={15}/>} Save draft</button></div>
    </form>}
    {module==="Fees & finance"&&scope&&!loading&&<div className="academic-card"><div className="academic-card-head"><div><h2>Payment receipts</h2><p>{receipts.length} manual receipts · latest 100</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Invoice ID</th><th>Amount (minor units)</th><th>Method</th><th>Received</th><th>Status</th></tr></thead><tbody>{receipts.map((row,i)=><tr key={String(row.id??i)}><td>{String(row.invoice_id??"").slice(0,8)}…</td><td>{String(row.amount_minor??"—")} {String(row.currency??"INR")}</td><td>{String(row.method??"—")}</td><td>{String(row.received_at??"").slice(0,10)}</td><td>{String(row.status??"—")}</td></tr>)}</tbody></table>{!receipts.length&&<p className="academic-no-data">No receipts recorded yet.</p>}</div></div>}
    {!scope?<div className="academic-empty"><Users size={26}/><h2>No active branch assigned</h2><p>An institution administrator must assign branch access before records can be shown.</p></div>:loading?<div className="academic-empty"><LoaderCircle className="spin" size={24}/> Loading records…</div>:module==="Reports"?<div className="stat-grid">{reportCounts.map(([label,count])=><article className="stat-card" key={label}><div className="stat-top"><span>{label}</span><i className="blue"><Activity size={18}/></i></div><strong className="stat-value">{count}</strong><span className="stat-foot">Visible in selected branch</span></article>)}</div>:<div className="academic-card"><div className="academic-card-head"><div><h2>{config.title} register</h2><p>{rows.length} records shown · latest 100</p></div></div><div className="academic-table-wrap"><table><thead><tr>{config.columns.map(([key,label])=><th key={key}>{label}</th>)}</tr></thead><tbody>{rows.map((row,i)=><tr key={String(row.id??i)}>{config.columns.map(([key])=><td key={key}>{module==="Fees & finance"&&key==="status"&&canWrite&&row.status==="draft"?<button className="academic-primary" onClick={()=>void invoiceAction(String(row.id),"issue_fee_invoice")}>Issue invoice</button>:module==="Fees & finance"&&key==="status"&&canWrite&&row.status==="issued"?<button className="academic-secondary" onClick={()=>void invoiceAction(String(row.id),"void_fee_invoice")}>Void invoice</button>:module==="Certificates"&&key==="status"&&canIssueCertificates&&row.status==="draft"?<button className="academic-primary" onClick={()=>void certificateAction(String(row.id),"issue_learner_certificate")}>Issue</button>:module==="Certificates"&&key==="status"&&canIssueCertificates&&row.status==="issued"?<button className="academic-secondary" onClick={()=>void certificateAction(String(row.id),"revoke_learner_certificate")}>Revoke</button>:module==="Communication"&&key==="status"&&canWrite?<select aria-label={"Announcement status "+String(row.title??"")} value={String(row.status??"draft")} onChange={e=>void updateAnnouncementStatus(String(row.id),e.target.value as "draft"|"published"|"archived")}><option value="draft">Draft</option><option value="published">Publish</option><option value="archived">Archived</option></select>:module==="Assessments"&&key==="status"&&canWrite?<select aria-label={"Assessment status "+String(row.title??"")} value={String(row.status??"draft")} onChange={e=>void updateAssessmentStatus(String(row.id),e.target.value as "draft"|"published"|"closed"|"archived")}><option value="draft">Draft</option><option value="published">Published</option><option value="closed">Closed</option><option value="archived">Archived</option></select>:row[key]===null||row[key]===undefined?"—":key.endsWith("_at")?String(row[key]).replace("T"," ").slice(0,16):String(row[key])}</td>)}</tr>)}</tbody></table>{!rows.length&&<p className="academic-no-data">No records available in this branch yet.</p>}</div></div>}
  </section>;
}
