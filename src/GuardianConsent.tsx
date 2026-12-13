import { useEffect, useMemo, useState, type FormEvent } from "react";
import { AlertTriangle, CheckCircle2, ClipboardList, LoaderCircle, Plus, RefreshCw, ShieldCheck } from "lucide-react";
import type { AccessContext } from "./lib/tenant-security";
import { getSupabaseClient } from "./lib/supabase";
import type { User } from "@supabase/supabase-js";

type Props={user:User;access:AccessContext|null;onBack:()=>void};
type Student={id:string;display_name:string;status:string};
type Relationship={id:string;student_profile_id:string;relationship:string;guardian_full_name:string;guardian_email:string|null;guardian_phone:string|null;verification_status:string;verification_method:string;verification_reference:string|null;created_by:string;created_at:string};
type Consent={id:string;guardian_relationship_id:string;student_profile_id:string;purpose_code:string;subject_basis:string;notice_version:string;status:string;received_at:string;expires_at:string|null;evidence_reference:string|null};

export default function GuardianConsent({user,access,onBack}:Props){
  const scopes=useMemo(()=>(access?.memberships??[]).filter(m=>m.membershipStatus==="active").flatMap(m=>m.branches.filter(b=>b.status==="active"&&m.roles.some(r=>["admin","admissions"].includes(r.role)&&r.status==="active"&&(r.scope==="institution"||(r.scope==="branch"&&r.branchId===b.branchId)))).map(b=>({institutionId:m.institutionId,branchId:b.branchId}))).filter((s,i,a)=>a.findIndex(x=>x.institutionId===s.institutionId&&x.branchId===s.branchId)===i),[access]);
  const [scopeKey,setScopeKey]=useState("");
  const scope=scopes.find(s=>`${s.institutionId}:${s.branchId}`===scopeKey)??scopes[0];
  const [students,setStudents]=useState<Student[]>([]);
  const [relationships,setRelationships]=useState<Relationship[]>([]);
  const [consents,setConsents]=useState<Consent[]>([]);
  const [loading,setLoading]=useState(false);
  const [saving,setSaving]=useState(false);
  const [error,setError]=useState("");
  const [notice,setNotice]=useState("");
  const [showRelationshipForm,setShowRelationshipForm]=useState(false);
  const [studentId,setStudentId]=useState("");
  const [relationship,setRelationship]=useState("parent");
  const [guardianName,setGuardianName]=useState("");
  const [guardianEmail,setGuardianEmail]=useState("");
  const [guardianPhone,setGuardianPhone]=useState("");
  const [verificationMethod,setVerificationMethod]=useState("signed_form");
  const [verificationReference,setVerificationReference]=useState("");
  const [consentRelationshipId,setConsentRelationshipId]=useState("");
  const [purpose,setPurpose]=useState("education_updates");
  const [subjectBasis,setSubjectBasis]=useState("child");
  const [noticeVersion,setNoticeVersion]=useState("v1");
  const [consentMethod,setConsentMethod]=useState("signed_form");
  const [evidenceReference,setEvidenceReference]=useState("");
  const [expiresAt,setExpiresAt]=useState("");

  async function reload(){
    if(!scope)return;
    setLoading(true);setError("");
    try{
      const db=getSupabaseClient();
      const [s,r,c]=await Promise.all([
        db.from("student_profiles").select("id,display_name,status").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("display_name"),
        db.from("guardian_relationships").select("id,student_profile_id,relationship,guardian_full_name,guardian_email,guardian_phone,verification_status,verification_method,verification_reference,created_by,created_at").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("created_at",{ascending:false}),
        db.from("guardian_consent_records").select("id,guardian_relationship_id,student_profile_id,purpose_code,subject_basis,notice_version,status,received_at,expires_at,evidence_reference").eq("institution_id",scope.institutionId).eq("branch_id",scope.branchId).order("received_at",{ascending:false})
      ]);
      if(s.error)throw s.error;if(r.error)throw r.error;if(c.error)throw c.error;
      setStudents(s.data??[]);setRelationships(r.data??[]);setConsents(c.data??[]);
    }catch(cause){setError(cause instanceof Error?cause.message:"Guardian records could not be loaded. Confirm the local guardian-consent migration is applied.");}
    finally{setLoading(false);}
  }
  useEffect(()=>{if(scope)void reload();},[scope?.institutionId,scope?.branchId]);
  async function createRelationship(e:FormEvent){
    e.preventDefault();if(!studentId)return;
    setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("create_guardian_relationship",{
        p_student_profile_id:studentId,p_relationship:relationship,p_guardian_full_name:guardianName,
        p_guardian_email:guardianEmail||null,p_guardian_phone:guardianPhone||null,
        p_verification_method:verificationMethod,p_verification_reference:verificationReference
      });
      if(rpcError)throw rpcError;
      setNotice("Guardian relationship recorded as pending verification.");
      setGuardianName("");setGuardianEmail("");setGuardianPhone("");setVerificationReference("");setShowRelationshipForm(false);
      await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not create guardian relationship.");}
    finally{setSaving(false);}
  }
  async function verifyRelationship(id:string){
    setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("verify_guardian_relationship",{p_relationship_id:id,p_verification_reference:null});
      if(rpcError)throw rpcError;
      setNotice("Guardian relationship marked verified. Keep the source evidence in the institution's approved record system.");
      await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not verify guardian relationship.");}
    finally{setSaving(false);}
  }
  async function recordConsent(e:FormEvent){
    e.preventDefault();if(!consentRelationshipId)return;
    setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("record_guardian_consent",{
        p_relationship_id:consentRelationshipId,p_purpose_code:purpose,p_subject_basis:subjectBasis,
        p_notice_version:noticeVersion,p_consent_method:consentMethod,
        p_evidence_reference:evidenceReference,p_expires_at:expiresAt?new Date(expiresAt+"T23:59:59").toISOString():null
      });
      if(rpcError)throw rpcError;
      setNotice("Purpose-specific consent recorded. This does not grant guardian portal or learner-record access.");
      setEvidenceReference("");setExpiresAt("");await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not record consent.");}
    finally{setSaving(false);}
  }
  async function revokeRelationship(id:string){
    if(!window.confirm("Revoke this guardian relationship and withdraw its active consent records?"))return;
    setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("revoke_guardian_relationship",{p_relationship_id:id});
      if(rpcError)throw rpcError;
      setNotice("Guardian relationship revoked; active consents were withdrawn and audited.");await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not revoke guardian relationship.");}
    finally{setSaving(false);}
  }
  async function withdrawConsent(id:string){
    setSaving(true);setError("");setNotice("");
    try{
      const {error:rpcError}=await getSupabaseClient().rpc("withdraw_guardian_consent",{p_consent_id:id});
      if(rpcError)throw rpcError;
      setNotice("Consent withdrawal recorded and audited.");await reload();
    }catch(cause){setError(cause instanceof Error?cause.message:"Could not withdraw consent.");}
    finally{setSaving(false);}
  }
  const verified=relationships.filter(r=>r.verification_status==="verified");
  const activeConsents=consents.filter(c=>c.status==="granted"&&(!c.expires_at||new Date(c.expires_at)>new Date()));
  return <section className="academic-page">
    <button className="academic-back" onClick={onBack}>← Back to overview</button>
    <div className="academic-heading"><div className="academic-icon"><ShieldCheck size={22}/></div><div><p className="eyebrow">PRIVACY & SAFEGUARDING</p><h1>Guardians & consent</h1><p>Staff-managed relationship verification and purpose-specific consent records.</p></div></div>
    <div className="academic-toolbar"><label>Institution branch<select value={scopeKey||(scope?`${scope.institutionId}:${scope.branchId}`:"")} onChange={e=>setScopeKey(e.target.value)} disabled={!scopes.length}>{!scopes.length&&<option value="">No active branch access</option>}{scopes.map(s=><option key={s.branchId} value={`${s.institutionId}:${s.branchId}`}>{s.institutionId.slice(0,8)} · {s.branchId.slice(0,8)}</option>)}</select></label><div className="academic-actions"><button className="academic-secondary" onClick={()=>void reload()} disabled={loading}><RefreshCw size={15}/> Refresh</button><button className="academic-primary" onClick={()=>setShowRelationshipForm(v=>!v)} disabled={!scope}><Plus size={15}/> Add guardian</button></div></div>
    <div className="academic-alert"><AlertTriangle size={16}/> A relationship is not consent, and consent is not an access grant. This register stores verification references only—not identity documents. Legal basis, notice wording, age/lawful-guardian verification and retention must be approved by the institution and its counsel.</div>
    {error&&<div className="academic-alert academic-error" role="alert">{error}</div>}{notice&&<div className="academic-alert" role="status">{notice}</div>}
    {!scope?<div className="academic-empty"><ClipboardList size={25}/><h2>No authorized branch</h2><p>An admin or admissions role in an active branch is required.</p></div>:loading?<div className="academic-empty"><LoaderCircle className="spin" size={24}/> Loading guardian records…</div>:<>
      <section className="stat-grid">
        {[[ "Learners",students.length ],[ "Guardian relationships",relationships.length ],[ "Verified relationships",verified.length ],[ "Active consents",activeConsents.length ]].map(([label,value])=><article className="stat-card" key={String(label)}><div className="stat-top"><span>{label}</span><i className="blue"><ShieldCheck size={17}/></i></div><strong className="stat-value">{value}</strong></article>)}
      </section>
      {showRelationshipForm&&<form className="academic-form" onSubmit={createRelationship}>
        <h2>Record guardian relationship</h2>
        <label>Learner<select required value={studentId} onChange={e=>setStudentId(e.target.value)}><option value="">Select learner</option>{students.filter(s=>s.status!=="withdrawn").map(s=><option key={s.id} value={s.id}>{s.display_name} · {s.id.slice(0,8)}</option>)}</select></label>
        <label>Relationship<select value={relationship} onChange={e=>setRelationship(e.target.value)}><option value="parent">Parent</option><option value="legal_guardian">Legal guardian</option><option value="court_appointed_guardian">Court-appointed guardian</option><option value="other">Other (review required)</option></select></label>
        <label>Guardian full name<input required maxLength={160} value={guardianName} onChange={e=>setGuardianName(e.target.value)}/></label>
        <label>Guardian email<input type="email" maxLength={254} value={guardianEmail} onChange={e=>setGuardianEmail(e.target.value)}/></label>
        <label>Guardian phone<input maxLength={24} value={guardianPhone} onChange={e=>setGuardianPhone(e.target.value)}/></label>
        <label>Verification method<select value={verificationMethod} onChange={e=>setVerificationMethod(e.target.value)}><option value="signed_form">Signed form</option><option value="in_person">In person</option><option value="verified_digital">Verified digital</option><option value="other">Other</option></select></label>
        <label>Evidence reference<input required maxLength={160} value={verificationReference} onChange={e=>setVerificationReference(e.target.value)} placeholder="Internal reference only; do not enter document contents"/></label>
        <div className="academic-actions"><button type="button" className="academic-secondary" onClick={()=>setShowRelationshipForm(false)}>Cancel</button><button className="academic-primary" disabled={saving||!students.length}>{saving?<LoaderCircle className="spin" size={15}/>:<Plus size={15}/>} Save pending relationship</button></div>
      </form>}
      <section className="academic-card"><div className="academic-card-head"><div><h2>Guardian relationships</h2><p>{relationships.length} records in this branch</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Learner</th><th>Guardian</th><th>Relationship</th><th>Verification</th><th>Evidence reference</th><th>Action</th></tr></thead><tbody>{relationships.map(r=><tr key={r.id}><td>{students.find(s=>s.id===r.student_profile_id)?.display_name??r.student_profile_id.slice(0,8)}</td><td><strong>{r.guardian_full_name}</strong><br/>{r.guardian_email??r.guardian_phone??"—"}</td><td>{r.relationship.replaceAll("_"," ")}</td><td><span className="academic-status">{r.verification_status}</span></td><td>{r.verification_reference??"—"}</td><td>{r.verification_status==="pending"?(r.created_by!==user.id?<button className="academic-secondary" disabled={saving} onClick={()=>void verifyRelationship(r.id)}>Verify relationship</button>:<span className="academic-help">Awaiting independent reviewer</span>):r.verification_status==="verified"?<button className="academic-secondary" disabled={saving} onClick={()=>void revokeRelationship(r.id)}>Revoke relationship</button>:"—"}</td></tr>)}</tbody></table>{!relationships.length&&<p className="academic-no-data">No guardian relationships recorded.</p>}</div></section>
      <section className="academic-card"><div className="academic-card-head"><div><h2>Record consent</h2><p>Only verified relationships can be used for a consent record.</p></div></div><form className="academic-form" onSubmit={recordConsent}>
        <label>Verified guardian<select required value={consentRelationshipId} onChange={e=>setConsentRelationshipId(e.target.value)}><option value="">Select verified guardian</option>{verified.map(r=><option key={r.id} value={r.id}>{r.guardian_full_name} · {students.find(s=>s.id===r.student_profile_id)?.display_name??"Learner"}</option>)}</select></label>
        <label>Purpose<select value={purpose} onChange={e=>setPurpose(e.target.value)}><option value="education_updates">Education updates</option><option value="attendance">Attendance</option><option value="assessment_results">Assessment results</option><option value="child_safety">Child safety</option><option value="billing">Billing</option></select></label>
        <label>Consent subject basis<select value={subjectBasis} onChange={e=>setSubjectBasis(e.target.value)}><option value="child">Child (under 18)</option><option value="adult_with_lawful_guardian">Adult with lawful guardian</option></select></label>
        <label>Notice version<input required maxLength={80} value={noticeVersion} onChange={e=>setNoticeVersion(e.target.value)}/></label>
        <label>Consent method<select value={consentMethod} onChange={e=>setConsentMethod(e.target.value)}><option value="signed_form">Signed form</option><option value="in_person">In person</option><option value="verified_digital">Verified digital</option></select></label>
        <label>Consent evidence reference<input required maxLength={160} value={evidenceReference} onChange={e=>setEvidenceReference(e.target.value)} placeholder="Reference to approved external evidence"/></label>
        <label>Optional expiry date<input type="date" value={expiresAt} onChange={e=>setExpiresAt(e.target.value)}/></label>
        <div className="academic-actions"><button className="academic-primary" disabled={saving||!verified.length}>{saving?<LoaderCircle className="spin" size={15}/>:<CheckCircle2 size={15}/>} Record consent</button></div>
      </form></section>
      <section className="academic-card"><div className="academic-card-head"><div><h2>Consent register</h2><p>Withdrawals and expiries remain in the audit history.</p></div></div><div className="academic-table-wrap"><table><thead><tr><th>Learner</th><th>Purpose</th><th>Basis</th><th>Notice</th><th>Status</th><th>Received / expiry</th><th>Action</th></tr></thead><tbody>{consents.map(c=><tr key={c.id}><td>{students.find(s=>s.id===c.student_profile_id)?.display_name??c.student_profile_id.slice(0,8)}</td><td>{c.purpose_code.replaceAll("_"," ")}</td><td>{c.subject_basis.replaceAll("_"," ")}</td><td>{c.notice_version}</td><td><span className="academic-status">{c.status==="granted"&&c.expires_at&&new Date(c.expires_at)<=new Date()?"expired":c.status}</span></td><td>{new Date(c.received_at).toLocaleDateString("en-IN")}{c.expires_at?<><br/>Expires {new Date(c.expires_at).toLocaleDateString("en-IN")}</>:""}</td><td>{c.status==="granted"&&(!c.expires_at||new Date(c.expires_at)>new Date())?<button className="academic-secondary" disabled={saving} onClick={()=>void withdrawConsent(c.id)}>Record withdrawal</button>:"—"}</td></tr>)}</tbody></table>{!consents.length&&<p className="academic-no-data">No consent records yet.</p>}</div></section>
    </>}
    <p className="academic-help">No guardian account, portal, learner-record permission, or notification access is created by this workflow. A separate, approved, time-bounded authorization process is required for any future guardian access.</p>
  </section>;
}
