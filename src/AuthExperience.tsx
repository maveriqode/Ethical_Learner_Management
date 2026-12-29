import { useCallback, useEffect, useState, type FormEvent, type ReactNode } from "react";
import { ArrowLeft, ArrowRight, Building2, ClipboardList, Eye, EyeOff, GraduationCap, KeyRound, LoaderCircle, LockKeyhole, Mail, ShieldCheck, WalletCards, BookOpenCheck } from "lucide-react";
import type { Session, User } from "@supabase/supabase-js";
import { getAccessContext, type AccessContext } from "./lib/tenant-security";
import { getSupabaseClient, isSupabaseConfigured } from "./lib/supabase";
import { validateEmail, validateLoginPassword, validatePasswordConfirmation } from "./lib/auth-validation";

type Page = "login" | "recover" | "reset-password" | "accept-invitation" | "activate-admin" | "access" | "bootstrap" | "app";

// Bound network waits so the login UI cannot remain in its loading state forever.
function withRequestTimeout<T>(request: Promise<T>, timeoutMs = 20000): Promise<T> {
  return new Promise((resolve, reject) => {
    const timer = window.setTimeout(() => reject(new Error("request_timeout")), timeoutMs);
    request.then(
      value => { window.clearTimeout(timer); resolve(value); },
      error => { window.clearTimeout(timer); reject(error); },
    );
  });
}

type AuthRenderState = { user: User; access: AccessContext | null; logout: () => Promise<void>; navigate: (path: string) => void; refreshAccess: () => Promise<void> };

function currentPage(): Page {
  const path = window.location.pathname;
  if (path === "/recover") return "recover";
  if (path === "/reset-password") return "reset-password";
  if (path === "/accept-invitation") { window.history.replaceState({}, "", "/login"); return "login"; }
  if (path === "/activate-admin") return "activate-admin";
  if (path === "/access") return "access";
  if (path === "/bootstrap") return "bootstrap";
  return "app";
}

function go(path: string) {
  window.history.pushState({}, "", path);
  window.dispatchEvent(new PopStateEvent("popstate"));
}

function AuthCard({ children }: { children: ReactNode }) {
  return <main className="auth-layout"><section className="auth-side"><div className="auth-brand"><span><GraduationCap size={23}/></span><div><b>ETHICAL LEARNER</b><small>MANAGEMENT OS</small></div></div><div className="auth-promise"><div className="auth-shield"><ShieldCheck size={24}/></div><p className="auth-kicker">A thoughtful workspace for education</p><h1>Learning grows when people feel supported.</h1><p>Secure access for your institution’s team and learners, with permissions managed by the system.</p><div className="auth-points"><span><LockKeyhole size={15}/> Verified onboarding</span><span><ShieldCheck size={15}/> Server-verified permissions</span></div></div><div className="auth-side-footer">Independent Education Management OS</div></section><section className="auth-main"><div className="auth-mobile-brand"><GraduationCap size={19}/> Ethical Learner</div>{children}<p className="auth-legal-note">Your access and data visibility depend on your institution’s approved permissions.</p></section></main>;
}

function AuthNotice({ children, error = false }: { children: ReactNode; error?: boolean }) {
  return <div role={error ? "alert" : "status"} className={`auth-notice ${error ? "auth-error" : ""}`}>{children}</div>;
}

const loginPortals = [
  { id: "super_admin", title: "Super Admin", description: "Platform control & institutions", icon: ShieldCheck },
  { id: "admin", title: "Institute Admin", description: "Institution operations & staff", icon: Building2 },
  { id: "student", title: "Student", description: "Classes, learning & progress", icon: GraduationCap },
  { id: "mentor", title: "Mentor / Teacher", description: "Teaching, attendance & grading", icon: BookOpenCheck },
  { id: "admissions", title: "Admissions", description: "Enquiries & applications", icon: ClipboardList },
  { id: "finance", title: "Finance", description: "Fees, invoices & receipts", icon: WalletCards },
] as const;

export function LoginScreen({ invitationId, unavailable }: { invitationId?: string; unavailable: boolean }) {
  const [loginId, setLoginId] = useState("");
  const [inviteEmail, setInviteEmail] = useState("");
  const [useInviteEmail, setUseInviteEmail] = useState(false);
  const [selectedRole, setSelectedRole] = useState<(typeof loginPortals)[number]["id"] | "">("");
  const [password, setPassword] = useState("");
  const [visible, setVisible] = useState(false);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const [formError, setFormError] = useState("");
  async function submit(event: FormEvent) {
    event.preventDefault(); setError(""); setFormError("");
    const passwordError = validateLoginPassword(password);
    const normalizedLoginId = loginId.trim().toUpperCase();
    const loginIdError = invitationId && useInviteEmail ? validateEmail(inviteEmail) : (!normalizedLoginId ? "Enter your Login ID." : !/^EL-[A-F0-9]{12}$/.test(normalizedLoginId) ? "Enter a valid Login ID." : null);
    if (!selectedRole && !(invitationId && useInviteEmail)) { setFormError("Choose the portal you want to sign in to."); return; }
    if (loginIdError || passwordError) { setFormError(loginIdError ?? passwordError ?? "Check the form and try again."); return; }
    if (unavailable) return;
    setBusy(true);
    try {
      if (invitationId && useInviteEmail) {
        const { error: inviteLoginError } = await getSupabaseClient().auth.signInWithPassword({ email: inviteEmail.trim().toLowerCase(), password });
        if (inviteLoginError) setError("We couldn’t verify that invited account. Check the invited email and password, then try again.");
      } else {
        const { data, error: loginError } = await withRequestTimeout(
          getSupabaseClient().functions.invoke<{session:{access_token:string;refresh_token:string}}>("admin-id-auth", { body: { loginId: normalizedLoginId, password } }),
        );
        if (loginError || !data?.session?.access_token || !data.session.refresh_token) {
          setError("We couldn’t sign you in with those details. Check your Login ID and password, then try again.");
        } else {
          const { data: sessionData, error: sessionError } = await withRequestTimeout(getSupabaseClient().auth.setSession(data.session));
          if (sessionError) {
            setError("Sign-in could not be completed. Please try again.");
          } else if (sessionData.session?.user.app_metadata?.must_change_password !== true) {
            let accessData: Awaited<ReturnType<typeof getAccessContext>>["data"];
            let accessError: Awaited<ReturnType<typeof getAccessContext>>["error"];
            try {
              const accessResult = await withRequestTimeout(getAccessContext());
              accessData = accessResult.data;
              accessError = accessResult.error;
            } catch (cause) {
              setError(cause instanceof Error && cause.message === "request_timeout"
                ? "Your account was verified, but institution permissions took too long to load. Please try again."
                : "We couldn’t verify your portal permissions right now. Please try again.");
              void getSupabaseClient().auth.signOut().catch(() => undefined);
              return;
            }
            const roleIsAssigned = selectedRole === "super_admin"
              ? Boolean(accessData?.platformRoles?.some(role => role.role === "super_admin" && role.status === "active"))
              : Boolean(accessData?.memberships?.some(membership =>
                  membership.membershipStatus === "active" &&
                  membership.roles.some(role => role.role === selectedRole && role.status === "active")
                ));
            if (accessError || !accessData) {
              setError("We couldn’t verify your portal permissions right now. Please try again.");
              void getSupabaseClient().auth.signOut().catch(() => undefined);
            } else if (!roleIsAssigned) {
              setError("This account is not assigned to the selected portal. Choose the portal matching your Login ID or contact your institution administrator.");
              void getSupabaseClient().auth.signOut().catch(() => undefined);
            } else {
              // UI routing preference only. Access is still verified from the trusted access context.
              sessionStorage.setItem("ethical_learner_portal", JSON.stringify({
                userId: accessData.userId ?? sessionData.session?.user.id,
                role: selectedRole
              }));
              window.dispatchEvent(new Event("ethical-learner-portal-change"));
            }
          }
        }
      }
    } catch (cause) {
      setError(cause instanceof Error && cause.message === "request_timeout"
        ? "Sign-in is taking longer than expected. Check your connection and try again."
        : "Sign-in is temporarily unavailable. Please try again later.");
    }
    finally { setBusy(false); }
  }
  const selectedPortal = loginPortals.find(portal => portal.id === selectedRole);
  return <AuthCard><div className="auth-form-wrap auth-login-wrap">
    <div className="auth-mark"><KeyRound size={20}/></div>
    <p className="auth-kicker">SECURE INSTITUTION ACCESS</p>
    <h2>Welcome back</h2>
    <p className="auth-subtitle">Choose your workspace to continue. Use the Login ID and password provided by your institution.</p>
    {!invitationId && <div className="portal-picker" role="group" aria-label="Choose your login portal">
      {loginPortals.map(portal => {
        const Icon = portal.icon;
        const active = selectedRole === portal.id;
        return <button key={portal.id} type="button" className={`portal-option ${active ? "portal-option-active" : ""}`} aria-pressed={active} onClick={() => { setSelectedRole(portal.id); setFormError(""); setError(""); }}>
          <span className="portal-option-icon"><Icon size={18}/></span>
          <span className="portal-option-copy"><strong>{portal.title}</strong><small>{portal.description}</small></span>
          <span className="portal-option-check" aria-hidden="true">{active ? "✓" : ""}</span>
        </button>;
      })}
    </div>}
    {selectedPortal && <div className="portal-selection-note"><ShieldCheck size={14}/> Signing in to <strong>{selectedPortal.title}</strong> portal</div>}
    <form onSubmit={submit} noValidate>
      {invitationId && useInviteEmail ? <>
        <label className="auth-label" htmlFor="invite-login-email">Invited email address</label>
        <div className="auth-input-wrap"><Mail size={17}/><input id="invite-login-email" type="email" autoComplete="email" value={inviteEmail} onChange={e=>setInviteEmail(e.target.value)} placeholder="name@institution.edu" disabled={unavailable}/></div>
      </> : <>
        <label className="auth-label" htmlFor="login-id">Login ID</label>
        <div className="auth-input-wrap"><KeyRound size={17}/><input id="login-id" type="text" autoComplete="username" value={loginId} onChange={e=>setLoginId(e.target.value.toUpperCase())} placeholder="EL-XXXXXXXXXXXX" maxLength={15} disabled={unavailable}/></div>
      </>}
      {invitationId && <button type="button" className="auth-back-link" onClick={()=>setUseInviteEmail(v=>!v)}>{useInviteEmail ? "Use Login ID instead" : "New account? Use invited email once"}</button>}
      <label className="auth-label" htmlFor="login-password">Password</label>
      <div className="auth-input-wrap"><LockKeyhole size={17}/><input id="login-password" type={visible ? "text" : "password"} autoComplete="current-password" value={password} onChange={e=>setPassword(e.target.value)} placeholder="Enter your password" disabled={unavailable}/><button className="password-toggle" type="button" aria-label={visible ? "Hide password" : "Show password"} onClick={()=>setVisible(v=>!v)} disabled={unavailable}>{visible ? <EyeOff size={17}/> : <Eye size={17}/>}</button></div>
      {formError && <AuthNotice error>{formError}</AuthNotice>}
      {error && <AuthNotice error>{error}</AuthNotice>}
      {unavailable && <AuthNotice>Preview only: authentication is not configured. Add the public Supabase URL and anon key in a local environment file to enable sign-in.</AuthNotice>}
      <div className="auth-form-meta"><span>Secure, institution-managed access</span><a href="/recover" onClick={e=>{e.preventDefault();go("/recover")}}>Forgot password?</a></div>
      <button className="auth-primary" disabled={busy || unavailable}>{busy ? <><LoaderCircle className="spin" size={17}/> Signing in…</> : <>Continue as {selectedPortal?.title ?? "user"} <ArrowRight size={17}/></>}</button>
    </form>
    <p className="auth-footnote">New to the workspace? Ask your institution administrator to create your account and share your Login ID and temporary password. First Institution Admins use a one-time activation code. Your selected portal is checked against your active role assignment. It never grants access; institution-approved permissions remain authoritative.</p>
  </div></AuthCard>;
}

export function RecoverScreen({ unavailable }: { unavailable: boolean }) {
  const [loginId,setLoginId]=useState(""); const [message,setMessage]=useState(""); const [error,setError]=useState(""); const [busy,setBusy]=useState(false);
  async function submit(e:FormEvent){e.preventDefault();setError("");setMessage("");const normalized=loginId.trim().toUpperCase();if(!/^EL-[A-F0-9]{12}$/.test(normalized)){setError("Enter a valid Admin ID.");return;}if(unavailable)return;setBusy(true);try{const {error:sendError}=await getSupabaseClient().functions.invoke("admin-id-recover",{body:{loginId:normalized}});if(sendError)throw sendError;setMessage("If the account has a verified recovery email, reset instructions will be sent. For accounts created without email, contact your institution administrator for a temporary password.");}catch{setError("The recovery request could not be completed. Please try again shortly.");}finally{setBusy(false);}}
  return <AuthCard><div className="auth-form-wrap"><div className="auth-mark"><KeyRound size={20}/></div><p className="auth-kicker">ACCOUNT RECOVERY</p><h2>Reset your password</h2><p className="auth-subtitle">Enter your Admin ID. If the account has a verified recovery email, we’ll send a secure reset link. Accounts created without an email address must ask their institution administrator to reset the password.</p>{unavailable&&<AuthNotice>Preview only: authentication is not configured.</AuthNotice>}{message&&<AuthNotice>{message}</AuthNotice>}<form onSubmit={submit} noValidate><label className="auth-label" htmlFor="recover-login-id">Admin ID</label><div className="auth-input-wrap"><KeyRound size={17}/><input id="recover-login-id" type="text" autoComplete="username" value={loginId} onChange={e=>setLoginId(e.target.value.toUpperCase())} placeholder="EL-XXXXXXXXXXXX" maxLength={15} disabled={unavailable}/></div>{error&&<AuthNotice error>{error}</AuthNotice>}<button className="auth-primary" disabled={busy||unavailable}>{busy?<><LoaderCircle className="spin" size={17}/> Sending…</>:<>Send recovery link <ArrowRight size={17}/></>}</button></form><a className="auth-back-link" href="/login" onClick={e=>{e.preventDefault();go("/login")}}><ArrowLeft size={15}/> Back to sign in</a></div></AuthCard>;
}

export function ResetPasswordScreen({ unavailable, hasSession }: { unavailable: boolean; hasSession: boolean }) {
  const [password,setPassword]=useState("");const [confirmation,setConfirmation]=useState("");const [visible,setVisible]=useState(false);const [busy,setBusy]=useState(false);const [error,setError]=useState("");const [done,setDone]=useState(false);
  const linkError = new URLSearchParams(window.location.hash.slice(1)).has("error") || new URLSearchParams(window.location.search).has("error");
  async function submit(e:FormEvent){e.preventDefault();setError("");const issue=validatePasswordConfirmation(password,confirmation);if(issue){setError(issue);return;}if(unavailable||!hasSession)return;setBusy(true);try{const {error:updateError}=await getSupabaseClient().auth.updateUser({password});if(updateError)throw updateError;setDone(true);}catch{setError("The reset link may have expired, or the password could not be updated. Request a new link and try again.");}finally{setBusy(false);}}
  return <AuthCard><div className="auth-form-wrap"><div className="auth-mark"><LockKeyhole size={20}/></div><p className="auth-kicker">SECURE YOUR ACCOUNT</p><h2>{linkError?"This reset link is invalid":"Choose a new password"}</h2><p className="auth-subtitle">{linkError?"Request another reset link to continue.":"Choose a password you have not used elsewhere."}</p>{unavailable&&<AuthNotice>Preview only: authentication is not configured.</AuthNotice>}{linkError&&<AuthNotice error>The reset link is expired or invalid. Request a new link to continue.</AuthNotice>}{done?<><AuthNotice>Your password has been updated. You can now sign in with it.</AuthNotice><button className="auth-primary" onClick={()=>{getSupabaseClient().auth.signOut();go("/login")}}>Continue to sign in <ArrowRight size={17}/></button></>:linkError?<a className="auth-primary auth-link-button" href="/recover" onClick={e=>{e.preventDefault();go("/recover")}}>Request a new link <ArrowRight size={17}/></a>:!hasSession?<><AuthNotice error>The reset link is expired or invalid. Request a new link to continue.</AuthNotice><a className="auth-primary auth-link-button" href="/recover" onClick={e=>{e.preventDefault();go("/recover")}}>Request a new link <ArrowRight size={17}/></a></>:<form onSubmit={submit} noValidate><label className="auth-label" htmlFor="new-password">New password</label><div className="auth-input-wrap"><LockKeyhole size={17}/><input id="new-password" type={visible?"text":"password"} autoComplete="new-password" value={password} onChange={e=>setPassword(e.target.value)}/><button className="password-toggle" type="button" aria-label={visible?"Hide password":"Show password"} onClick={()=>setVisible(v=>!v)}>{visible?<EyeOff size={17}/>:<Eye size={17}/>}</button></div><label className="auth-label" htmlFor="confirm-password">Confirm new password</label><div className="auth-input-wrap"><LockKeyhole size={17}/><input id="confirm-password" type="password" autoComplete="new-password" value={confirmation} onChange={e=>setConfirmation(e.target.value)}/></div>{error&&<AuthNotice error>{error}</AuthNotice>}<button className="auth-primary" disabled={busy||unavailable}>{busy?<><LoaderCircle className="spin" size={17}/> Updating…</>:<>Update password <ArrowRight size={17}/></>}</button></form>}</div></AuthCard>;
}

function FirstLoginPasswordScreen() {
  const [password,setPassword]=useState("");
  const [confirmation,setConfirmation]=useState("");
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState("");
  async function submit(event:FormEvent) {
    event.preventDefault();setError("");
    const validation=validatePasswordConfirmation(password,confirmation);
    if(validation){setError(validation);return;}
    if(password.length<12){setError("Use at least 12 characters for your new password.");return;}
    setBusy(true);
    try {
      const {error:invokeError}=await getSupabaseClient().functions.invoke("complete-first-login",{body:{password}});
      if(invokeError) throw invokeError;
      await getSupabaseClient().auth.signOut();
      go("/login");
    } catch {
      setError("Password could not be saved or account activation is still pending. Try again; your account remains protected.");
    } finally {setBusy(false);}
  }
  return <AuthCard><div className="auth-form-wrap"><div className="auth-mark"><LockKeyhole size={20}/></div><p className="auth-kicker">SECURE YOUR ACCOUNT</p><h2>Change your temporary password</h2><p className="auth-subtitle">Your administrator created this account with a temporary password. Choose your own password now. Workspace access stays locked until this step is complete.</p><AuthNotice>This is required before your first access to the institution workspace.</AuthNotice><form onSubmit={submit} noValidate><label className="auth-label" htmlFor="first-login-password">New password</label><div className="auth-input-wrap"><LockKeyhole size={17}/><input id="first-login-password" type="password" autoComplete="new-password" value={password} onChange={e=>setPassword(e.target.value)}/></div><label className="auth-label" htmlFor="first-login-confirm">Confirm new password</label><div className="auth-input-wrap"><LockKeyhole size={17}/><input id="first-login-confirm" type="password" autoComplete="new-password" value={confirmation} onChange={e=>setConfirmation(e.target.value)}/></div>{error&&<AuthNotice error>{error}</AuthNotice>}<button className="auth-primary" disabled={busy}>{busy?<><LoaderCircle className="spin" size={17}/> Securing account…</>:<>Save password and continue <ArrowRight size={17}/></>}</button></form><p className="auth-footnote">After saving, sign in again with your Login ID and new password.</p></div></AuthCard>;
}

function InvitationScreen() {
  return <AuthCard><div className="auth-form-wrap"><div className="auth-mark"><ShieldCheck size={20}/></div><p className="auth-kicker">DIRECT ACCOUNT ACCESS</p><h2>Invitation links are disabled</h2><p className="auth-subtitle">Your institution administrator creates accounts directly and shares a Login ID with a temporary password. Open the sign-in page and use those credentials.</p><button className="auth-primary" onClick={()=>go("/login")}>Go to sign in <ArrowRight size={17}/></button></div></AuthCard>;
}

export function AdminActivationScreen({ unavailable }: { unavailable: boolean }) {
  const activationId = new URLSearchParams(window.location.search).get("activation") ?? "";
  const validActivationId = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(activationId);
  const [phase,setPhase]=useState<"code"|"otp"|"password"|"activate"|"complete">("code");
  const [email,setEmail]=useState("");
  const [activationCode,setActivationCode]=useState("");
  const [otp,setOtp]=useState("");
  const [institutionName,setInstitutionName]=useState("");
  const [needsPasswordSetup,setNeedsPasswordSetup]=useState(true);
  const [newPassword,setNewPassword]=useState("");
  const [confirmPassword,setConfirmPassword]=useState("");
  const [loginId,setLoginId]=useState("");
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState("");
  const [notice,setNotice]=useState("");

  async function sendOtp(event:FormEvent){
    event.preventDefault();setError("");setNotice("");
    const emailError=validateEmail(email);
    if(emailError){setError(emailError);return;}
    if(!/^ELACT-[A-F0-9]{32}$/.test(activationCode.trim().toUpperCase())){setError("Enter the activation code provided by your Super Admin.");return;}
    if(!validActivationId){setError("This activation page is invalid. Ask your Super Admin for a fresh activation code.");return;}
    if(unavailable)return;
    setBusy(true);
    try{
      const {error:sendError}=await getSupabaseClient().functions.invoke("admin-activation-otp",{
        body:{activationId,email:email.trim().toLowerCase(),activationCode:activationCode.trim().toUpperCase()}
      });
      if(sendError)throw sendError;
      setPhase("otp");setNotice("A six-digit verification code has been sent to the registered email address.");
    }catch{setError("The activation details could not be verified, or the email code could not be sent. Check the details and try again.");}
    finally{setBusy(false);}
  }

  async function verifyEmail(event:FormEvent){
    event.preventDefault();setError("");setNotice("");
    if(!/^\d{6}$/.test(otp.trim())){setError("Enter the six-digit code from your email.");return;}
    setBusy(true);
    try{
      const {error:verifyError}=await getSupabaseClient().auth.verifyOtp({
        email:email.trim().toLowerCase(),token:otp.trim(),type:"email"
      });
      if(verifyError)throw verifyError;
      const {data,error:contextError}=await getSupabaseClient().functions.invoke("admin-activation",{
        body:{action:"context",activationId}
      });
      if(contextError||!data)throw contextError??new Error("Activation context unavailable");
      setInstitutionName(data.institutionName??"your institution");
      setNeedsPasswordSetup(Boolean(data.needsPasswordSetup));
      setPhase(data.needsPasswordSetup?"password":"activate");
      setNotice("Email verified. Your identity is confirmed; complete the remaining activation step.");
    }catch{setError("Email verification could not be completed. The code may be incorrect or expired. Request a new code and try again.");}
    finally{setBusy(false);}
  }

  async function savePassword(event:FormEvent){
    event.preventDefault();setError("");setNotice("");
    const validation=validatePasswordConfirmation(newPassword,confirmPassword);
    if(validation){setError(validation);return;}
    setBusy(true);
    try{
      const {error:passwordError}=await getSupabaseClient().auth.updateUser({password:newPassword});
      if(passwordError)throw passwordError;
      setPhase("activate");setNotice("Password saved. Activate your institution access to receive your Admin ID.");
    }catch{setError("The password could not be saved. Please try again.");}
    finally{setBusy(false);}
  }

  async function activate(){
    setError("");setNotice("");setBusy(true);
    try{
      const {data,error:activationError}=await getSupabaseClient().functions.invoke("admin-activation",{
        body:{action:"activate",activationId,activationCode:activationCode.trim().toUpperCase()}
      });
      if(activationError||!data||!["activated","already_used"].includes(data.status)||!/^EL-[A-F0-9]{12}$/.test(data.loginId??"")){
        const status=data?.status;
        if(status==="password_required"&&needsPasswordSetup){setPhase("password");throw new Error("Set your password before activating access.");}
        if(status==="institution_inactive")throw new Error("This institution is currently inactive. Contact the platform administrator.");
        if(status==="administrator_already_assigned")throw new Error("An Institution Admin has already been assigned. Contact the platform administrator.");
        if(status==="administrator_assignment_requires_review")throw new Error("Your previous administrator assignment needs a platform review before access can be restored. Contact the platform administrator.");
        throw activationError??new Error("Activation rejected");
      }
      setLoginId(data.loginId);setPhase("complete");
    }catch(cause){setError(cause instanceof Error&&cause.message!=="Activation rejected"?cause.message:"Activation could not be completed. The code may have expired or already been used.");}
    finally{setBusy(false);}
  }

  return <AuthCard><div className="auth-form-wrap">
    <div className="auth-mark"><ShieldCheck size={20}/></div>
    <p className="auth-kicker">SECURE ADMIN ACTIVATION</p>
    <h2>{phase==="complete"?"Your institution access is ready":phase==="code"?"Activate your institution account":phase==="otp"?"Verify your email address":phase==="password"?"Create your password":"Complete activation"}</h2>
    <p className="auth-subtitle">{phase==="complete"?"Your verified identity has been linked to the institution.": "Use the one-time code shared by your Super Admin. Email verification is required before any institution role is activated."}</p>
    {!validActivationId&&<AuthNotice error>This activation page is missing a valid activation reference. Ask your Super Admin to generate a new activation code.</AuthNotice>}
    {unavailable&&<AuthNotice>Authentication is not configured in this environment. Contact the platform administrator.</AuthNotice>}
    {notice&&<AuthNotice>{notice}</AuthNotice>}
    {error&&<AuthNotice error>{error}</AuthNotice>}
    {phase==="code"&&<form onSubmit={sendOtp} noValidate>
      <label className="auth-label" htmlFor="activation-email">Verified email address</label>
      <div className="auth-input-wrap"><Mail size={17}/><input id="activation-email" type="email" autoComplete="email" value={email} onChange={e=>setEmail(e.target.value)} placeholder="admin@institution.edu" disabled={unavailable}/></div>
      <label className="auth-label" htmlFor="activation-code">One-time activation code</label>
      <div className="auth-input-wrap"><KeyRound size={17}/><input id="activation-code" type="text" autoComplete="off" value={activationCode} onChange={e=>setActivationCode(e.target.value.toUpperCase())} placeholder="ELACT-..." maxLength={38} disabled={unavailable}/></div>
      <button className="auth-primary" disabled={busy||unavailable||!validActivationId}>{busy?<><LoaderCircle className="spin" size={17}/> Sending code…</>:<>Send email verification code <ArrowRight size={17}/></>}</button>
    </form>}
    {phase==="otp"&&<form onSubmit={verifyEmail} noValidate>
      <p className="auth-footnote">Enter the six-digit code sent to <strong>{email}</strong>.</p>
      <label className="auth-label" htmlFor="activation-otp">Email verification code</label>
      <div className="auth-input-wrap"><Mail size={17}/><input id="activation-otp" type="text" inputMode="numeric" autoComplete="one-time-code" value={otp} onChange={e=>setOtp(e.target.value.replace(/\D/g,"").slice(0,6))} placeholder="123456" maxLength={6} disabled={unavailable}/></div>
      <button className="auth-primary" disabled={busy||unavailable}>{busy?<><LoaderCircle className="spin" size={17}/> Verifying…</>:<>Verify email <ArrowRight size={17}/></>}</button>
    </form>}
    {phase==="password"&&<form onSubmit={savePassword} noValidate>
      <p className="auth-footnote">Verified for <strong>{institutionName}</strong>. Create a password for your new Admin ID.</p>
      <label className="auth-label" htmlFor="activation-new-password">Create password</label>
      <div className="auth-input-wrap"><LockKeyhole size={17}/><input id="activation-new-password" type="password" autoComplete="new-password" value={newPassword} onChange={e=>setNewPassword(e.target.value)} disabled={unavailable}/></div>
      <label className="auth-label" htmlFor="activation-confirm-password">Confirm password</label>
      <div className="auth-input-wrap"><LockKeyhole size={17}/><input id="activation-confirm-password" type="password" autoComplete="new-password" value={confirmPassword} onChange={e=>setConfirmPassword(e.target.value)} disabled={unavailable}/></div>
      <button className="auth-primary" disabled={busy||unavailable}>{busy?<><LoaderCircle className="spin" size={17}/> Saving…</>:<>Save password <ArrowRight size={17}/></>}</button>
    </form>}
    {phase==="activate"&&<div className="invite-context"><div><small>INSTITUTION</small><strong>{institutionName}</strong></div><div><small>EMAIL VERIFICATION</small><strong>Completed</strong></div><div><small>PASSWORD</small><strong>{needsPasswordSetup?"Created":"Existing password retained"}</strong></div><p>Access is granted only after this final server-verified activation step.</p><button className="auth-primary" onClick={()=>void activate()} disabled={busy||unavailable}>{busy?<><LoaderCircle className="spin" size={17}/> Activating…</>:<>Activate Institution Admin access <ArrowRight size={17}/></>}</button></div>}
    {phase==="complete"&&<><div className="invite-context"><div><small>INSTITUTION</small><strong>{institutionName}</strong></div><div><small>YOUR ADMIN ID</small><strong>{loginId}</strong></div><p>Save this Admin ID. Future sign-ins use this ID and your password. Your access is restricted to this institution.</p></div><button className="auth-primary" onClick={async()=>{await getSupabaseClient().auth.signOut();go("/login");}}>Continue to sign in <ArrowRight size={17}/></button></>}
    <p className="auth-footnote">Activation codes expire after 24 hours and are single-use. Never share your email verification code.</p>
  </div></AuthCard>;
}

function AccessPending({ user, logout }: { user: User; logout: () => Promise<void> }) {
  return <AuthCard><div className="auth-form-wrap"><div className="auth-mark"><ShieldCheck size={20}/></div><p className="auth-kicker">ACCESS NOT YET ASSIGNED</p><h2>Your account is secure</h2><p className="auth-subtitle">Signed in as {user.email}. An authenticated account does not grant institution access by itself. Ask your institution administrator to create a direct Login ID and temporary password for you.</p><button className="auth-primary" onClick={()=>void logout()}>Sign out <ArrowRight size={17}/></button></div></AuthCard>;
}

export function AuthExperience({ children }: { children: (state: AuthRenderState) => ReactNode }) {
  const [page,setPage]=useState<Page>(currentPage());
  const [session,setSession]=useState<Session|null>(null);
  const [authReady,setAuthReady]=useState(!isSupabaseConfigured);
  const [access,setAccess]=useState<AccessContext|null>(null);
  // The trusted invite sender adds setup=1 to the Auth redirect for a newly
  // created identity. This flag controls UX only; the database does not trust it.
  const [accessReady,setAccessReady]=useState(false);
  const refreshAccess=useCallback(async()=>{try{const {data,error}=await getAccessContext();if(error)throw error;setAccess(data??null);}catch{setAccess(null);}finally{setAccessReady(true);}},[]);
  const logout=useCallback(async()=>{sessionStorage.removeItem("ethical_learner_portal");if(isSupabaseConfigured)await getSupabaseClient().auth.signOut();setSession(null);setAccess(null);setPage("login");go("/login");},[]);
  useEffect(()=>{const pop=()=>setPage(currentPage());window.addEventListener("popstate",pop);return()=>window.removeEventListener("popstate",pop);},[]);
  useEffect(()=>{if(!isSupabaseConfigured)return;let active=true;const client=getSupabaseClient();client.auth.getSession().then(async({data})=>{if(!active)return;const current=data.session;if(current){const {data:userData,error}=await client.auth.getUser();if(!active)return;if(error||!userData.user){await client.auth.signOut();setSession(null);}else setSession(current);}setAuthReady(true);}).catch(()=>{if(active){setSession(null);setAuthReady(true);}});const {data:{subscription}}=client.auth.onAuthStateChange((_event,next)=>{if(!active)return;setSession(next);if(_event==="SIGNED_OUT"){sessionStorage.removeItem("ethical_learner_portal");setAccess(null);setAccessReady(false);}});return()=>{active=false;subscription.unsubscribe();};},[]);
  useEffect(()=>{if(session){setAccessReady(false);void refreshAccess();}else{setAccess(null);setAccessReady(false);}},[session,refreshAccess]);
  if(!authReady)return <AuthCard><div className="auth-form-wrap auth-loading"><LoaderCircle className="spin"/><p>Checking your secure session…</p></div></AuthCard>;
  if(page==="activate-admin")return <AdminActivationScreen unavailable={!isSupabaseConfigured}/>;
  if(page==="recover")return <RecoverScreen unavailable={!isSupabaseConfigured}/>;
  if(page==="reset-password")return <ResetPasswordScreen unavailable={!isSupabaseConfigured} hasSession={Boolean(session)}/>;
  if(page==="accept-invitation"){
    if(!session)return <LoginScreen invitationId={new URLSearchParams(window.location.search).get("invitation")??undefined} unavailable={!isSupabaseConfigured}/>;
    return <InvitationScreen/>;
  }
  if(!session)return <LoginScreen unavailable={!isSupabaseConfigured}/>;
  if(session.user.app_metadata?.must_change_password===true) return <FirstLoginPasswordScreen/>;
  if(!accessReady)return <AuthCard><div className="auth-form-wrap auth-loading"><LoaderCircle className="spin"/><p>Checking institution permissions…</p></div></AuthCard>;
  if(page==="bootstrap")return <>{children({user:session.user,access,logout,navigate:go,refreshAccess})}</>;
  const hasActiveAccess=Boolean(access?.platformRoles?.some(r=>r.role==="super_admin"&&r.status==="active")||access?.memberships.some(m=>m.membershipStatus==="active"&&m.roles.some(r=>r.status==="active")));
  if(!hasActiveAccess)return <AccessPending user={session.user} logout={logout}/>;
  if(page==="access")return <>{children({user:session.user,access,logout,navigate:go,refreshAccess})}</>;
  return <>{children({user:session.user,access,logout,navigate:go,refreshAccess})}</>;
}
