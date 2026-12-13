import { useCallback, useEffect, useMemo, useState, type FormEvent } from "react";
import { Activity, AlertCircle, BadgeCheck, CalendarClock, ClipboardList, CreditCard, LoaderCircle, MessageSquare, Plus, RefreshCw, Users } from "lucide-react";
import type { User } from "@supabase/supabase-js";
import type { AccessContext } from "./lib/tenant-security";
import { getSupabaseClient } from "./lib/supabase";

type ModuleName = "Assessments" | "Fees & finance" | "Live classes" | "Certificates" | "Communication" | "Reports";
type Row = Record<string, string | number | null>;
type LearnerOption = { student_profile_id: string; display_name: string; status: string };
type BatchOption = { id: string; code: string; display_name: string; status: string };
type Props = { module: ModuleName; user: User; access: AccessContext | null; onBack: () => void };
const configs: Record<ModuleName,{table:string;title:string;description:string;icon:typeof Activity;columns:Array<[string,string]>}> = {
  "Assessments":{table:"assessments",title:"Assessments",description:"Create assessments and review learner submissions.",icon:ClipboardList,columns:[["title","Assessment"],["assessment_type","Type"],["total_marks","Total marks"],["status","Status"],["opens_at","Opens"]]},
  "Fees & finance":{table:"fee_invoices",title:"Fees & finance",description:"Track invoices and manually reconcile receipts. No payment gateway is enabled.",icon:CreditCard,columns:[["invoice_number","Invoice"],["student_profile_id","Learner"],["total_minor","Total"],["currency","Currency"],["status","Status"],["due_date","Due date"]]},
  "Live classes":{table:"live_class_sessions",title:"Live classes",description:"Schedule sessions and store provider join links. Provider integration requires credentials.",icon:CalendarClock,columns:[["title","Class"],["provider","Provider"],["starts_at","Starts"],["ends_at","Ends"],["status","Status"]]},
  "Certificates":{table:"learner_certificates",title:"Certificates",description:"Prepare, issue and revoke institution certificates.",icon:BadgeCheck,columns:[["certificate_number","Certificate"],["title","Title"],["student_profile_id","Learner"],["status","Status"],["issued_at","Issued"]]},
  "Communication":{table:"institution_announcements",title:"Communication",description:"Draft and publish institution announcements.",icon:MessageSquare,columns:[["title","Announcement"],["audience","Audience"],["status","Status"],["publish_at","Publish time"],["created_at","Created"]]},
  "Reports":{table:"",title:"Reports & analytics",description:"Branch-scoped operational record counts based on currently visible rows.",icon:Activity,columns:[]},
};
export default function OperationsWorkspace({module,user,access,onBack}:Props){
  const config=configs[module];
  const scopes=useMemo(()=>(access?.memberships??[]).filter(m=>m.membershipStatus==="active").flatMap(m=>m.branches.filter(b=>b.status==="active"&&m.roles.some(r=>r.status==="active"&&(r.scope==="institution"||(r.scope==="branch"&&r.branchId===b.branchId)))).map(b=>({institutionId:m.institutionId,branchId:b.branchId}))).filter((x,i,a)=>a.findIndex(y=>y.institutionId===x.institutionId&&y.branchId===x.branchId)===i),[access]);
  const [scopeKey,setScopeKey]=useState("");
  const scope=scopes.find(s=>s.institutionId+":"+s.branchId===scopeKey)??scopes[0];
  const [rows,setRows]=useState<Row[]>([]);
  const [learners,setLearners]=useState<LearnerOption[]>([]);
  const [batches,setBatches]=useState<BatchOption[]>([]);
  const [receipts,setReceipts]=useState<Row[]>([]);
  const [installments,setInstallments]=useState<Row[]>([]);
  const [refundRequests,setRefundRequests]=useState<Row[]>([]);
  const [showReceiptForm,setShowReceiptForm]=useState(false);
  const [showInstallmentForm,setShowInstallmentForm]=useState(false);
  const [showRefundForm,setShowRefundForm]=useState(false);
  const [refundEvidence,setRefundEvidence]=useState<Record<string,string>>({});
  const [reportCounts,setReportCounts]=useState<Array<[string,number]>>([]);
  const [loading,setLoading]=useState(false);
  const [saving,setSaving]=useState(false);
  const [error,setError]=useState("");
  const [notice,setNotice]=useState("");
  const [showForm,setShowForm]=useState(false);
  const [fields,setFields]=useState<Record<string,string>>({});
  const writeRoles: string[]=module==="Fees & finance"?["admin","finance"]:module==="Assessments"||module==="Live classes"?["admin","mentor"]:module==="Certificates"||module==="Communication"?["admin","admissions"]:[];
  const hasScopedRole=(roles:string[])=>Boolean(scope&&access?.memberships.some(m=>m.institutionId===scope.institutionId&&m.membershipStatus==="active"&&m.roles.some(r=>roles.includes(r.role)&&r.status==="active"&&(r.scope==="institution"||(r.scope==="branch"&&r.branchId===scope.branchId)))));
  const canWrite=hasScopedRole(writeRoles);
  const canIssueCertificates=hasScopedRole(["admin"]);
  const load=useCallback(async()=>{
    if(!scope)return;
    setLoading(true);setError("");
    try{
      const db=getSupabaseClient();
      if(module==="Reports"){
        const targets:[string,string][]=[];
        if(hasScopedRole(["admin","admissions"]))targets.push(["Admissions","admission_enquiries"],["Attendance sessions","attendance_sessions"],["Certificates","learner_certificates"]);
        if(hasScopedRole(["admin"]))targets.push(["Courses","courses"],["Assessments","assessments"]);
        if(hasScopedRole(["admin","finance"]))targets.push(["Invoices","fee_invoices"],["Receipts","fee_receipts"],["Refund requests","fee_refund_requests"]);
        const counts=await Promise.all(targets.map(async([label,table])=>{
          const q=await db.from(table).select("id",{count:"exact",head:true}).eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId);
          if(q.error)throw q.error;return [label,q.count??0] as [string,number];
        }));
        const learnerCount=hasScopedRole(["admin","admissions"])
          ? await db.rpc("list_branch_learner_options",{p_institution_id:scope.institutionId,p_branch_id:scope.branchId})
          : {data:[],error:null};
        if(learnerCount.error)throw learnerCount.error;
        setReportCounts([...(hasScopedRole(["admin","admissions"])?[["Learners",(learnerCount.data??[]).length] as [string,number]]:[]),...counts]);setRows([]);
      }else{
        if(module==="Fees & finance"||module==="Certificates"){
          const {data:learnerRows,error:learnerError}=await db.rpc("list_branch_learner_options",{p_institution_id:scope.institutionId,p_branch_id:scope.branchId});
          if(learnerError)throw learnerError;
          setLearners((learnerRows??[]) as LearnerOption[]);
        }else setLearners([]);
        if(module==="Assessments"||module==="Live classes"){
          const {data:batchRows,error:batchError}=await db.from("batches").select("id,code,display_name,status").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("display_name");
          if(batchError)throw batchError;
          setBatches((batchRows??[]) as BatchOption[]);
        }else setBatches([]);
        if(module==="Fees & finance"){
          const [invoices,receiptRows,installmentRows,refundRows]=await Promise.all([
            db.from("fee_invoices").select("*").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("created_at",{ascending:false}).limit(100),
            db.from("fee_receipts").select("*").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("received_at",{ascending:false}).limit(100),
            db.from("fee_invoice_installments").select("*").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("invoice_id").order("installment_no"),
            db.from("fee_refund_requests").select("*").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("requested_at",{ascending:false}).limit(100)
          ]);
          if(invoices.error)throw invoices.error;if(receiptRows.error)throw receiptRows.error;if(installmentRows.error)throw installmentRows.error;if(refundRows.error)throw refundRows.error;
          setRows((invoices.data??[]) as Row[]);setReceipts((receiptRows.data??[]) as Row[]);setInstallments((installmentRows.data??[]) as Row[]);setRefundRequests((refundRows.data??[]) as Row[]);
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
  function exportReportSummary(){
    const rows=[["Metric","Count"],...reportCounts];
    const csv=rows.map(row=>row.map(value=>'"'+String(value).replace(/"/g,'""')+'"').join(",")).join("\r\n");
    const blob=new Blob([csv],{type:"text/csv;charset=utf-8"});
    const url=URL.createObjectURL(blob);
    const link=document.createElement("a");
    link.href=url;link.download="ethical-learner-branch-summary-"+new Date().toISOString().slice(0,10)+".csv";
    document.body.appendChild(link);link.click();link.remove();URL.revokeObjectURL(url);
  }

  async function invoiceAction(id:string,action:"issue_fee_invoice"|"void_fee_invoice"){
    try{const {error:e}=await getSupabaseClient().rpc(action,{p_invoice_id:id});if(e)throw e;setNotice(action==="issue_fee_invoice"?"Invoice issued and ready for receipts.":"Invoice voided.");await load();}
    catch(e){setError(e instanceof Error?e.message:"Invoice action failed.");}
  }
  async function createInstallmentSchedule(e:FormEvent){
    e.preventDefault();setSaving(true);setError("");setNotice("");
    try{
      const invoice=rows.find(row=>row.id===fields.installment_invoice_id);
      if(!invoice)throw new Error("Select a draft invoice.");
      const count=Number(fields.installment_count);
      const interval=Number(fields.interval_days||30);
      const total=Number(invoice.total_minor);
      if(!Number.isInteger(count)||count<2||count>24||!Number.isInteger(interval)||interval<1||interval>365||!Number.isSafeInteger(total)||total<=0)throw new Error("Enter 2–24 installments and an interval of 1–365 days.");
      if(!fields.first_due_date)throw new Error("Choose the first due date.");
      const base=Math.floor(total/count),remainder=total-base*count;
      const first=new Date(fields.first_due_date+"T00:00:00.000Z");
      const schedule=Array.from({length:count},(_,index)=>{
        const due=new Date(first);due.setUTCDate(first.getUTCDate()+index*interval);
        return {installment_no:index+1,label:"Installment "+(index+1),amount_minor:base+(index===count-1?remainder:0),due_date:due.toISOString().slice(0,10)};
      });
      const {error:e}=await getSupabaseClient().rpc("create_fee_invoice_installments",{p_invoice_id:String(invoice.id),p_installments:schedule});
      if(e)throw e;setNotice("Installment schedule created and locked to the invoice total.");setFields({});setShowInstallmentForm(false);await load();
    }catch(e){setError(e instanceof Error?e.message:"Could not create installment schedule.");}
    finally{setSaving(false);}
  }
  async function requestRefund(e:FormEvent){
    e.preventDefault();setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("request_fee_refund",{
        p_invoice_id:fields.refund_invoice_id,p_amount_minor:toMinorUnits(fields.refund_amount_rupees,"Refund amount"),
        p_reason_code:fields.refund_reason_code,p_details:fields.refund_details||null
      });
      if(rpcError)throw rpcError;setNotice("Refund request recorded for independent review.");setFields({});setShowRefundForm(false);await load();
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not request refund.");}
    finally{setSaving(false);}
  }
  async function decideRefund(id:string,approve:boolean){
    setSaving(true);setError("");setNotice("");
    try{
      const {error:e}=await getSupabaseClient().rpc("decide_fee_refund",{p_refund_request_id:id,p_approve:approve,p_reason_code:approve?"approved_after_review":"rejected_after_review"});
      if(e)throw e;setNotice(approve?"Refund approved; manual evidence is required to mark it processed.":"Refund request rejected.");await load();
    }catch(e){setError(e instanceof Error?e.message:"Refund decision failed.");}
    finally{setSaving(false);}
  }
  async function processRefund(id:string){
    setSaving(true);setError("");setNotice("");
    try{
      const {error:e}=await getSupabaseClient().rpc("record_fee_refund",{p_refund_request_id:id,p_evidence_reference:refundEvidence[id]??""});
      if(e)throw e;setNotice("Manual refund evidence recorded. This does not execute a gateway transfer.");setRefundEvidence(old=>({...old,[id]:""}));await load();
    }catch(e){setError(e instanceof Error?e.message:"Could not record refund evidence.");}
    finally{setSaving(false);}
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
      if(module==="Fees & finance" && showReceiptForm){payload={...payload,invoice_id:fields.invoice_id,amount_minor:toMinorUnits(fields.amount_rupees,"Receipt amount"),currency:(fields.currency||"INR").toUpperCase(),method:fields.method||"upi_manual",reference_note:fields.reference_note||null,recorded_by:user.id,status:"recorded"};}
      else if(module==="Fees & finance")payload={...payload,student_profile_id:fields.student_profile_id,invoice_number:fields.invoice_number?.trim(),subtotal_minor:toMinorUnits(fields.subtotal_rupees,"Subtotal"),tax_minor:toMinorUnits(fields.tax_rupees||"0","Tax",true),due_date:fields.due_date||null,description:fields.description||null,created_by:user.id};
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
  function toMinorUnits(raw:string,label:string,allowZero=false){
    const value=raw.trim();
    if(!/^\\d{1,12}(?:\\.\\d{1,2})?$/.test(value))throw new Error(label+" must be a valid rupee amount with up to two decimal places.");
    const [whole,fraction=""]=value.split(".");
    const minor=Number(whole)*100+Number((fraction+"00").slice(0,2));
    if(!Number.isSafeInteger(minor)||minor<0||(!allowZero&&minor===0))throw new Error(label+" is outside the supported amount range.");
    return minor;
  }
  function formatMoney(minor:unknown,currency:unknown="INR"){
    const amount=Number(minor);
    if(!Number.isFinite(amount))return "—";
    try{return new Intl.NumberFormat("en-IN",{style:"currency",currency:String(currency||"INR").toUpperCase(),maximumFractionDigits:2}).format(amount/100);}
    catch{return (amount/100).toFixed(2)+" "+String(currency||"INR");}
  }
  const field=(key:string,label:string,type="text",required=true)=><label key={key}>{label}<input type={type} value={fields[key]??""} onChange={e=>set(key,e.target.value)} required={required}/></label>;
  return <section className="academic-workspace">
    <div className="academic-heading"><div><p className="eyebrow">INSTITUTION OPERATIONS</p><h1>{config.title}</h1><p>{config.description}</p></div><button className="back-button" onClick={onBack}>‹ Back to overview</button></div>
    <div className="academic-toolbar"><label>Branch scope<select value={scope?scope.institutionId+":"+scope.branchId:""} onChange={e=>setScopeKey(e.target.value)}>{!scopes.length&&<option value="">No active branch access</option>}{scopes.map(s=><option key={s.branchId} value={s.institutionId+":"+s.branchId}>{s.institutionId.slice(0,8)} · {s.branchId.slice(0,8)}</option>)}</select></label><div className="academic-actions"><button className="academic-secondary" onClick={()=>void load()} disabled={loading}><RefreshCw size={15}/> Refresh</button>{module!=="Reports"&&canWrite&&<><button className="academic-primary" onClick={()=>{setShowForm(v=>!v);setShowReceiptForm(false);setShowInstallmentForm(false);setShowRefundForm(false);}}><Plus size={15}/> Create</button>{module==="Fees & finance"&&<><button className="academic-secondary" onClick={()=>{setShowReceiptForm(v=>!v);setShowForm(false);setShowInstallmentForm(false);setShowRefundForm(false);}}><Plus size={15}/> Record receipt</button><button className="academic-secondary" onClick={()=>{setShowInstallmentForm(v=>!v);setShowForm(false);setShowReceiptForm(false);setShowRefundForm(false);}}>Schedule installments</button><button className="academic-secondary" onClick={()=>{setShowRefundForm(v=>!v);setShowForm(false);setShowReceiptForm(false);setShowInstallmentForm(false);}}>Request refund</button></>}</>}</div></div>
    {error&&<div className="academic-alert academic-error" role="alert"><AlertCircle size={16}/>{error}</div>}{notice&&<div className="academic-alert" role="status">{notice}</div>}
    {(showForm||showReceiptForm)&&<form className="academic-form" onSubmit={submit}><h2>{showReceiptForm?"Record manual fee receipt":`New ${config.title.toLowerCase()} record`}</h2>
      {module==="Assessments"&&<><label>Batch<select required value={fields.batch_id??""} onChange={e=>set("batch_id",e.target.value)}><option value="">Select active batch</option>{batches.filter(batch=>batch.status==="active").map(batch=><option key={batch.id} value={batch.id}>{batch.code} · {batch.display_name}</option>)}</select></label>{field("title","Assessment title")}{field("total_marks","Total marks","number")}<label>Type<select value={fields.assessment_type??"assignment"} onChange={e=>set("assessment_type",e.target.value)}><option value="assignment">Assignment</option><option value="quiz">Quiz</option><option value="exam">Exam</option><option value="project">Project</option></select></label><label>Instructions<textarea value={fields.instructions??""} onChange={e=>set("instructions",e.target.value)}/></label></>}
      {module==="Fees & finance"&&showReceiptForm&&<><label>Invoice<select required value={fields.invoice_id??""} onChange={e=>set("invoice_id",e.target.value)}><option value="">Select payable invoice</option>{rows.filter(row=>["issued","partially_paid","overdue"].includes(String(row.status))).map(row=><option key={String(row.id)} value={String(row.id)}>{String(row.invoice_number)} · {formatMoney(row.total_minor,row.currency)}</option>)}</select></label><label>Amount (₹)<input type="number" min="0.01" step="0.01" value={fields.amount_rupees??""} onChange={e=>set("amount_rupees",e.target.value)} required/></label>{field("currency","Currency code","text",false)}<label>Method<select value={fields.method??"upi_manual"} onChange={e=>set("method",e.target.value)}><option value="upi_manual">UPI (manual)</option><option value="cash">Cash</option><option value="bank_transfer">Bank transfer</option><option value="cheque">Cheque</option><option value="other">Other</option></select></label>{field("reference_note","Reference note","text",false)}<p className="academic-help">Receipt is immutable once recorded. The database checks currency, invoice balance and concurrent overpayments.</p></>}
      {module==="Fees & finance"&&!showReceiptForm&&<><label>Learner<select required value={fields.student_profile_id??""} onChange={e=>set("student_profile_id",e.target.value)}><option value="">Select learner</option>{learners.map(learner=><option key={learner.student_profile_id} value={learner.student_profile_id}>{learner.display_name} · {learner.status}</option>)}</select></label>{field("invoice_number","Invoice number")}<label>Subtotal (₹)<input type="number" min="0.01" step="0.01" value={fields.subtotal_rupees??""} onChange={e=>set("subtotal_rupees",e.target.value)} required/></label><label>Tax (₹)<input type="number" min="0" step="0.01" value={fields.tax_rupees??"0"} onChange={e=>set("tax_rupees",e.target.value)}/></label>{field("due_date","Due date","date",false)}{field("description","Description","text",false)}<p className="academic-help">Amounts are stored in minor units (₹1 = 100 paise). This creates an invoice only; payment collection is not connected.</p></>}
      {module==="Live classes"&&<><label>Batch<select required value={fields.batch_id??""} onChange={e=>set("batch_id",e.target.value)}><option value="">Select active batch</option>{batches.filter(batch=>batch.status==="active").map(batch=><option key={batch.id} value={batch.id}>{batch.code} · {batch.display_name}</option>)}</select></label>{field("title","Class title")}{field("starts_at","Starts at","datetime-local")}{field("ends_at","Ends at","datetime-local")}<label>Provider<select value={fields.provider??"external"} onChange={e=>set("provider",e.target.value)}><option value="external">External</option><option value="zoom">Zoom</option><option value="google_meet">Google Meet</option><option value="teams">Microsoft Teams</option></select></label>{field("join_url","Join URL","url",false)}</>}
      {module==="Certificates"&&<><label>Learner<select required value={fields.student_profile_id??""} onChange={e=>set("student_profile_id",e.target.value)}><option value="">Select learner</option>{learners.map(learner=><option key={learner.student_profile_id} value={learner.student_profile_id}>{learner.display_name} · {learner.status}</option>)}</select></label>{field("certificate_number","Certificate number")}{field("title","Certificate title")}<p className="academic-help">New certificates are created as drafts. Issuance requires the authorized review workflow.</p></>}
      {module==="Communication"&&<>{field("title","Announcement title")}<label>Message<textarea required value={fields.body??""} onChange={e=>set("body",e.target.value)}/></label><label>Audience<select value={fields.audience??"all"} onChange={e=>set("audience",e.target.value)}><option value="all">All members</option><option value="students">Students</option><option value="mentors">Mentors</option><option value="staff">Staff</option></select></label></>}
      <div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>{setShowForm(false);setShowReceiptForm(false);setShowInstallmentForm(false);setShowRefundForm(false);}}>Cancel</button><button className="academic-primary" disabled={saving}>{saving?<LoaderCircle className="spin" size={15}/>:<Plus size={15}/>} Save draft</button></div>
    </form>}
    {module==="Fees & finance"&&showInstallmentForm&&<form className="academic-form" onSubmit={createInstallmentSchedule}>
      <h2>Create invoice installment schedule</h2>
      <label>Draft invoice<select required value={fields.installment_invoice_id??""} onChange={e=>set("installment_invoice_id",e.target.value)}><option value="">Select draft invoice</option>{rows.filter(row=>row.status==="draft"&&!installments.some(i=>i.invoice_id===row.id)).map(row=><option key={String(row.id)} value={String(row.id)}>{String(row.invoice_number)} · {formatMoney(row.total_minor,row.currency)}</option>)}</select></label>
      {field("installment_count","Number of installments","number")}
      {field("first_due_date","First due date","date")}
      {field("interval_days","Days between installments","number",false)}
      <p className="academic-help">Amounts are split evenly in paise; any remainder is added to the final installment. The database requires the schedule to equal the invoice total exactly. Create the schedule before issuing the invoice.</p>
      <div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowInstallmentForm(false)}>Cancel</button><button className="academic-primary" disabled={saving||!rows.some(row=>row.status==="draft"&&!installments.some(i=>i.invoice_id===row.id))}>{saving?<LoaderCircle className="spin" size={15}/>:<Plus size={15}/>} Save schedule</button></div>
    </form>}
    {module==="Fees & finance"&&showRefundForm&&<form className="academic-form" onSubmit={requestRefund}>
      <h2>Request manual refund</h2>
      <label>Invoice<select required value={fields.refund_invoice_id??""} onChange={e=>set("refund_invoice_id",e.target.value)}><option value="">Select paid invoice</option>{rows.filter(row=>["paid","partially_paid"].includes(String(row.status))).map(row=><option key={String(row.id)} value={String(row.id)}>{String(row.invoice_number)} · {formatMoney(row.total_minor,row.currency)}</option>)}</select></label>
      <label>Refund amount (₹)<input type="number" min="0.01" step="0.01" value={fields.refund_amount_rupees??""} onChange={e=>set("refund_amount_rupees",e.target.value)} required/></label>
      <label>Reason<select required value={fields.refund_reason_code??""} onChange={e=>set("refund_reason_code",e.target.value)}><option value="">Select reason</option><option value="overpayment">Overpayment</option><option value="course_withdrawal">Course withdrawal</option><option value="billing_adjustment">Billing adjustment</option><option value="other">Other</option></select></label>
      <label>Details<textarea value={fields.refund_details??""} onChange={e=>set("refund_details",e.target.value)} maxLength={2000}/></label>
      <p className="academic-help">The request reserves available recorded receipts and requires a different staff member to approve it. Processing records a manual/external evidence reference only; no payment gateway transfer is executed.</p>
      <div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowRefundForm(false)}>Cancel</button><button className="academic-primary" disabled={saving||!rows.some(row=>["paid","partially_paid"].includes(String(row.status)))}>{saving?<LoaderCircle className="spin" size={15}/>:<Plus size={15}/>} Submit refund request</button></div>
    </form>}
    {module==="Fees & finance"&&scope&&!loading&&<div className="academic-card"><div className="academic-card-head"><div><h2>Payment receipts</h2><p>{receipts.length} manual receipts · latest 100</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Invoice ID</th><th>Amount (minor units)</th><th>Method</th><th>Received</th><th>Status</th></tr></thead><tbody>{receipts.map((row,i)=><tr key={String(row.id??i)}><td>{String(row.invoice_id??"").slice(0,8)}…</td><td>{formatMoney(row.amount_minor,row.currency)}</td><td>{String(row.method??"—")}</td><td>{String(row.received_at??"").slice(0,10)}</td><td>{String(row.status??"—")}</td></tr>)}</tbody></table>{!receipts.length&&<p className="academic-no-data">No receipts recorded yet.</p>}</div></div>}
    {module==="Fees & finance"&&scope&&!loading&&<div className="academic-card"><div className="academic-card-head"><div><h2>Installment schedules</h2><p>{installments.length} scheduled installments</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Invoice</th><th>Installment</th><th>Due date</th><th>Amount</th><th>Paid</th><th>Status</th></tr></thead><tbody>{installments.map((row,i)=><tr key={String(row.id??i)}><td>{String(rows.find(x=>x.id===row.invoice_id)?.invoice_number??String(row.invoice_id??"").slice(0,8))}</td><td>{String(row.label??row.installment_no)}</td><td>{String(row.due_date??"—")}</td><td>{formatMoney(row.amount_minor,rows.find(x=>x.id===row.invoice_id)?.currency??"INR")}</td><td>{formatMoney(row.paid_minor,rows.find(x=>x.id===row.invoice_id)?.currency??"INR")}</td><td><span className="academic-status">{String(row.status??"—")}</span></td></tr>)}</tbody></table>{!installments.length&&<p className="academic-no-data">No installment schedules created.</p>}</div></div>}
    {module==="Fees & finance"&&scope&&!loading&&<div className="academic-card"><div className="academic-card-head"><div><h2>Refund requests</h2><p>{refundRequests.length} requests · independent approval required</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Invoice</th><th>Amount</th><th>Reason</th><th>Status</th><th>Requested by</th><th>Decision / processing</th></tr></thead><tbody>{refundRequests.map((row,i)=><tr key={String(row.id??i)}><td>{String(rows.find(x=>x.id===row.invoice_id)?.invoice_number??String(row.invoice_id??"").slice(0,8))}</td><td>{String(row.amount_minor??"—")} {String(row.currency??"INR")}</td><td>{String(row.reason_code??"—")}</td><td><span className="academic-status">{String(row.status??"—")}</span></td><td>{String(row.requested_by??"").slice(0,8)}…</td><td>{row.status==="requested"?<div className="academic-actions"><button className="academic-primary" disabled={saving||row.requested_by===user.id} onClick={()=>void decideRefund(String(row.id),true)}>Approve</button><button className="academic-secondary" disabled={saving||row.requested_by===user.id} onClick={()=>void decideRefund(String(row.id),false)}>Reject</button></div>:row.status==="approved"?<div className="academic-form"><input aria-label="Manual refund evidence reference" value={refundEvidence[String(row.id)]??""} onChange={e=>setRefundEvidence(old=>({...old,[String(row.id)]:e.target.value}))} placeholder="Evidence reference"/><button className="academic-secondary" disabled={saving||!refundEvidence[String(row.id)]?.trim()||row.requested_by===user.id} onClick={()=>void processRefund(String(row.id))}>Record manual refund</button></div>:String(row.evidence_reference??row.decision_reason_code??"—")}</td></tr>)}</tbody></table>{!refundRequests.length&&<p className="academic-no-data">No refund requests yet.</p>}</div></div>}
    {!scope?<div className="academic-empty"><Users size={26}/><h2>No active branch assigned</h2><p>An institution administrator must assign branch access before records can be shown.</p></div>:loading?<div className="academic-empty"><LoaderCircle className="spin" size={24}/> Loading records…</div>:module==="Reports"?<><div className="academic-card"><div className="academic-card-head"><div><h2>Branch snapshot</h2><p>Aggregate counts only; no learner-level personal data is included in this export.</p></div><button className="academic-secondary" onClick={exportReportSummary} disabled={!reportCounts.length||loading}>Export summary CSV</button></div></div><div className="stat-grid">{reportCounts.map(([label,count])=><article className="stat-card" key={label}><div className="stat-top"><span>{label}</span><i className="blue"><Activity size={18}/></i></div><strong className="stat-value">{count}</strong><span className="stat-foot">Visible in selected branch</span></article>)}</div></>:<div className="academic-card"><div className="academic-card-head"><div><h2>{config.title} register</h2><p>{rows.length} records shown · latest 100</p></div></div><div className="academic-table-wrap"><table><thead><tr>{config.columns.map(([key,label])=><th key={key}>{label}</th>)}</tr></thead><tbody>{rows.map((row,i)=><tr key={String(row.id??i)}>{config.columns.map(([key])=><td key={key}>{module==="Fees & finance"&&key==="total_minor"?formatMoney(row.total_minor,row.currency):module==="Fees & finance"&&key==="status"&&canWrite&&row.status==="draft"?<button className="academic-primary" onClick={()=>void invoiceAction(String(row.id),"issue_fee_invoice")}>Issue invoice</button>:module==="Fees & finance"&&key==="status"&&canWrite&&row.status==="issued"?<button className="academic-secondary" onClick={()=>void invoiceAction(String(row.id),"void_fee_invoice")}>Void invoice</button>:module==="Certificates"&&key==="status"&&canIssueCertificates&&row.status==="draft"?<button className="academic-primary" onClick={()=>void certificateAction(String(row.id),"issue_learner_certificate")}>Issue</button>:module==="Certificates"&&key==="status"&&canIssueCertificates&&row.status==="issued"?<button className="academic-secondary" onClick={()=>void certificateAction(String(row.id),"revoke_learner_certificate")}>Revoke</button>:module==="Communication"&&key==="status"&&canWrite?<select aria-label={"Announcement status "+String(row.title??"")} value={String(row.status??"draft")} onChange={e=>void updateAnnouncementStatus(String(row.id),e.target.value as "draft"|"published"|"archived")}><option value="draft">Draft</option><option value="published">Publish</option><option value="archived">Archived</option></select>:module==="Assessments"&&key==="status"&&canWrite?<select aria-label={"Assessment status "+String(row.title??"")} value={String(row.status??"draft")} onChange={e=>void updateAssessmentStatus(String(row.id),e.target.value as "draft"|"published"|"closed"|"archived")}><option value="draft">Draft</option><option value="published">Published</option><option value="closed">Closed</option><option value="archived">Archived</option></select>:row[key]===null||row[key]===undefined?"—":key.endsWith("_at")?String(row[key]).replace("T"," ").slice(0,16):String(row[key])}</td>)}</tr>)}</tbody></table>{!rows.length&&<p className="academic-no-data">No records available in this branch yet.</p>}</div></div>}
  </section>;
}
