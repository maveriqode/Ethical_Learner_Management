import { useCallback, useEffect, useState, type FormEvent, type ReactNode } from "react";
import { ArrowLeft, ArrowRight, Eye, EyeOff, GraduationCap, KeyRound, LoaderCircle, LockKeyhole, Mail, ShieldCheck } from "lucide-react";
import type { Session, User } from "@supabase/supabase-js";
import { acceptStaffInvitation, getAccessContext, getStaffInvitationStatus, type AccessContext } from "./lib/tenant-security";
import { getSupabaseClient, isSupabaseConfigured } from "./lib/supabase";
import { validateEmail, validateLoginPassword, validatePasswordConfirmation } from "./lib/auth-validation";

type Page = "login" | "recover" | "reset-password" | "accept-invitation" | "access" | "bootstrap" | "app";
type AuthRenderState = { user: User; access: AccessContext | null; logout: () => Promise<void>; navigate: (path: string) => void; refreshAccess: () => Promise<void> };

function currentPage(): Page {
  const path = window.location.pathname;
  if (path === "/recover") return "recover";
  if (path === "/reset-password") return "reset-password";
  if (path === "/accept-invitation") return "accept-invitation";
  if (path === "/access") return "access";
  if (path === "/bootstrap") return "bootstrap";
  return "app";
}

function go(path: string) {
  window.history.pushState({}, "", path);
  window.dispatchEvent(new PopStateEvent("popstate"));
}

function AuthCard({ children }: { children: ReactNode }) {
  return <main className="auth-layout"><section className="auth-side"><div className="auth-brand"><span><GraduationCap size={23}/></span><div><b>ETHICAL LEARNER</b><small>MANAGEMENT OS</small></div></div><div className="auth-promise"><div className="auth-shield"><ShieldCheck size={24}/></div><p className="auth-kicker">A thoughtful workspace for education</p><h1>Learning grows when people feel supported.</h1><p>Secure access for your institution’s team and learners, with permissions managed by the system.</p><div className="auth-points"><span><LockKeyhole size={15}/> Invitation-only access</span><span><ShieldCheck size={15}/> Server-verified permissions</span></div></div><div className="auth-side-footer">Independent Education Management OS</div></section><section className="auth-main"><div className="auth-mobile-brand"><GraduationCap size={19}/> Ethical Learner</div>{children}<p className="auth-legal-note">Your access and data visibility depend on your institution’s approved permissions.</p></section></main>;
}

function AuthNotice({ children, error = false }: { children: ReactNode; error?: boolean }) {
  return <div role={error ? "alert" : "status"} className={`auth-notice ${error ? "auth-error" : ""}`}>{children}</div>;
}

export function LoginScreen({ invitationId, unavailable }: { invitationId?: string; unavailable: boolean }) {
  const [loginId, setLoginId] = useState("");
  const [inviteEmail, setInviteEmail] = useState("");
  const [useInviteEmail, setUseInviteEmail] = useState(false);
  const [password, setPassword] = useState("");
  const [visible, setVisible] = useState(false);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const [formError, setFormError] = useState("");
  async function submit(event: FormEvent) {
    event.preventDefault(); setError(""); setFormError("");
    const passwordError = validateLoginPassword(password);
    const normalizedLoginId = loginId.trim().toUpperCase();
    const loginIdError = invitationId && useInviteEmail ? validateEmail(inviteEmail) : (!normalizedLoginId ? "Enter your Admin ID." : !/^EL-[A-F0-9]{12}$/.test(normalizedLoginId) ? "Enter a valid Admin ID." : null);
    if (loginIdError || passwordError) { setFormError(loginIdError ?? passwordError ?? "Check the form and try again."); return; }
    if (unavailable) return;
    setBusy(true);
    try {
      if (invitationId && useInviteEmail) {
        const { error: inviteLoginError } = await getSupabaseClient().auth.signInWithPassword({ email: inviteEmail.trim().toLowerCase(), password });
        if (inviteLoginError) setError("We couldn’t verify that invited account. Check the invited email and password, then try again.");
      } else {
        const { data, error: loginError } = await getSupabaseClient().functions.invoke<{session:{access_token:string;refresh_token:string}}>("admin-id-auth", { body: { loginId: normalizedLoginId, password } });
        if (loginError || !data?.session?.access_token || !data.session.refresh_token) {
          setError("We couldn’t sign you in with those details. Check your Admin ID and password, then try again.");
        } else {
          const { error: sessionError } = await getSupabaseClient().auth.setSession(data.session);
          if (sessionError) setError("Sign-in could not be completed. Please try again.");
        }
      }
    } catch { setError("Sign-in is temporarily unavailable. Please try again later."); }
    finally { setBusy(false); }
  }
  return <AuthCard><div className="auth-form-wrap"><div className="auth-mark"><KeyRound size={20}/></div><p className="auth-kicker">WELCOME BACK</p><h2>Sign in to your workspace</h2><p className="auth-subtitle">{invitationId && useInviteEmail ? "Use the invited email once to verify and activate a new account. Future sign-ins use the generated Admin ID." : invitationId ? "Sign in with your Admin ID to accept this invitation. New accounts can use the invited email once." : "Sign in using the Admin ID issued by your institution."}</p>{invitationId && <AuthNotice>After sign-in, review and accept this invitation. New accounts can use the invited email once if they do not have an Admin ID yet.</AuthNotice>}{unavailable && <AuthNotice>Preview only: authentication is not configured. Add the public Supabase URL and anon key in a local environment file to enable sign-in.</AuthNotice>}<form onSubmit={submit} noValidate>{invitationId && useInviteEmail ? <><label className="auth-label" htmlFor="invite-login-email">Invited email address</label><div className="auth-input-wrap"><Mail size={17}/><input id="invite-login-email" type="email" autoComplete="email" value={inviteEmail} onChange={e=>setInviteEmail(e.target.value)} placeholder="name@institution.edu" disabled={unavailable}/></div></> : <><label className="auth-label" htmlFor="login-id">Admin ID</label><div className="auth-input-wrap"><KeyRound size={17}/><input id="login-id" type="text" autoComplete="username" value={loginId} onChange={e=>setLoginId(e.target.value.toUpperCase())} placeholder="EL-XXXXXXXXXXXX" maxLength={15} disabled={unavailable}/></div></>}{invitationId&&<button type="button" className="auth-back-link" onClick={()=>setUseInviteEmail(v=>!v)}>{useInviteEmail?"Use Admin ID instead":"New account? Use invited email once"}</button>}<label className="auth-label" htmlFor="login-password">Password</label><div className="auth-input-wrap"><LockKeyhole size={17}/><input id="login-password" type={visible?"text":"password"} autoComplete="current-password" value={password} onChange={e=>setPassword(e.target.value)} placeholder="Enter your password" disabled={unavailable}/><button className="password-toggle" type="button" aria-label={visible?"Hide password":"Show password"} onClick={()=>setVisible(v=>!v)} disabled={unavailable}>{visible?<EyeOff size={17}/>:<Eye size={17}/>}</button></div>{formError && <AuthNotice error>{formError}</AuthNotice>}{error && <AuthNotice error>{error}</AuthNotice>}<div className="auth-form-meta"><span>Secure, institution-managed access</span><a href="/recover" onClick={e=>{e.preventDefault();go("/recover")}}>Forgot password?</a></div><button className="auth-primary" disabled={busy||unavailable}>{busy?<><LoaderCircle className="spin" size={17}/> Signing in…</>:<>Sign in <ArrowRight size={17}/></>}</button></form><p className="auth-footnote">New to the workspace? Access is provided through an invitation from your institution.</p></div></AuthCard>;
}

export function RecoverScreen({ unavailable }: { unavailable: boolean }) {
  const [loginId,setLoginId]=useState(""); const [message,setMessage]=useState(""); const [error,setError]=useState(""); const [busy,setBusy]=useState(false);
  async function submit(e:FormEvent){e.preventDefault();setError("");setMessage("");const normalized=loginId.trim().toUpperCase();if(!/^EL-[A-F0-9]{12}$/.test(normalized)){setError("Enter a valid Admin ID.");return;}if(unavailable)return;setBusy(true);try{const {error:sendError}=await getSupabaseClient().functions.invoke("admin-id-recover",{body:{loginId:normalized}});if(sendError)throw sendError;setMessage("If the account is eligible, password reset instructions will be sent to its registered recovery contact.");}catch{setError("The recovery request could not be completed. Please try again shortly.");}finally{setBusy(false);}}
  return <AuthCard><div className="auth-form-wrap"><div className="auth-mark"><KeyRound size={20}/></div><p className="auth-kicker">ACCOUNT RECOVERY</p><h2>Reset your password</h2><p className="auth-subtitle">Enter your Admin ID. We’ll send a secure reset link to the verified recovery contact on the account.</p>{unavailable&&<AuthNotice>Preview only: authentication is not configured.</AuthNotice>}{message&&<AuthNotice>{message}</AuthNotice>}<form onSubmit={submit} noValidate><label className="auth-label" htmlFor="recover-login-id">Admin ID</label><div className="auth-input-wrap"><KeyRound size={17}/><input id="recover-login-id" type="text" autoComplete="username" value={loginId} onChange={e=>setLoginId(e.target.value.toUpperCase())} placeholder="EL-XXXXXXXXXXXX" maxLength={15} disabled={unavailable}/></div>{error&&<AuthNotice error>{error}</AuthNotice>}<button className="auth-primary" disabled={busy||unavailable}>{busy?<><LoaderCircle className="spin" size={17}/> Sending…</>:<>Send recovery link <ArrowRight size={17}/></>}</button></form><a className="auth-back-link" href="/login" onClick={e=>{e.preventDefault();go("/login")}}><ArrowLeft size={15}/> Back to sign in</a></div></AuthCard>;
}

export function ResetPasswordScreen({ unavailable, hasSession }: { unavailable: boolean; hasSession: boolean }) {
  const [password,setPassword]=useState("");const [confirmation,setConfirmation]=useState("");const [visible,setVisible]=useState(false);const [busy,setBusy]=useState(false);const [error,setError]=useState("");const [done,setDone]=useState(false);
  const linkError = new URLSearchParams(window.location.hash.slice(1)).has("error") || new URLSearchParams(window.location.search).has("error");
  async function submit(e:FormEvent){e.preventDefault();setError("");const issue=validatePasswordConfirmation(password,confirmation);if(issue){setError(issue);return;}if(unavailable||!hasSession)return;setBusy(true);try{const {error:updateError}=await getSupabaseClient().auth.updateUser({password});if(updateError)throw updateError;setDone(true);}catch{setError("The reset link may have expired, or the password could not be updated. Request a new link and try again.");}finally{setBusy(false);}}
  return <AuthCard><div className="auth-form-wrap"><div className="auth-mark"><LockKeyhole size={20}/></div><p className="auth-kicker">SECURE YOUR ACCOUNT</p><h2>{linkError?"This reset link is invalid":"Choose a new password"}</h2><p className="auth-subtitle">{linkError?"Request another reset link to continue.":"Choose a password you have not used elsewhere."}</p>{unavailable&&<AuthNotice>Preview only: authentication is not configured.</AuthNotice>}{linkError&&<AuthNotice error>The reset link is expired or invalid. Request a new link to continue.</AuthNotice>}{done?<><AuthNotice>Your password has been updated. You can now sign in with it.</AuthNotice><button className="auth-primary" onClick={()=>{getSupabaseClient().auth.signOut();go("/login")}}>Continue to sign in <ArrowRight size={17}/></button></>:linkError?<a className="auth-primary auth-link-button" href="/recover" onClick={e=>{e.preventDefault();go("/recover")}}>Request a new link <ArrowRight size={17}/></a>:!hasSession?<><AuthNotice error>The reset link is expired or invalid. Request a new link to continue.</AuthNotice><a className="auth-primary auth-link-button" href="/recover" onClick={e=>{e.preventDefault();go("/recover")}}>Request a new link <ArrowRight size={17}/></a></>:<form onSubmit={submit} noValidate><label className="auth-label" htmlFor="new-password">New password</label><div className="auth-input-wrap"><LockKeyhole size={17}/><input id="new-password" type={visible?"text":"password"} autoComplete="new-password" value={password} onChange={e=>setPassword(e.target.value)}/><button className="password-toggle" type="button" aria-label={visible?"Hide password":"Show password"} onClick={()=>setVisible(v=>!v)}>{visible?<EyeOff size={17}/>:<Eye size={17}/>}</button></div><label className="auth-label" htmlFor="confirm-password">Confirm new password</label><div className="auth-input-wrap"><LockKeyhole size={17}/><input id="confirm-password" type="password" autoComplete="new-password" value={confirmation} onChange={e=>setConfirmation(e.target.value)}/></div>{error&&<AuthNotice error>{error}</AuthNotice>}<button className="auth-primary" disabled={busy||unavailable}>{busy?<><LoaderCircle className="spin" size={17}/> Updating…</>:<>Update password <ArrowRight size={17}/></>}</button></form>}</div></AuthCard>;
}

function InvitationScreen({ user, refreshAccess, needsPasswordSetup }: { user: User; refreshAccess: () => Promise<void>; needsPasswordSetup: boolean }) {
  const invitationId = new URLSearchParams(window.location.search).get("invitation") ?? "";
  const [context,setContext]=useState<{status:string;expiresAt:string;institutionName:string;role:string;scope:string;branchName:string|null}|null>(null);
  const [error,setError]=useState("");const [busy,setBusy]=useState(false);const [accepted,setAccepted]=useState(false);
  const [newPassword,setNewPassword]=useState("");const [confirmPassword,setConfirmPassword]=useState("");const [passwordReady,setPasswordReady]=useState(!needsPasswordSetup);
  useEffect(()=>{let live=true;if(!/^[0-9a-f-]{36}$/i.test(invitationId)){setError("This invitation link is missing or invalid.");return;}getStaffInvitationStatus(invitationId).then(({data,error:resultError})=>{if(!live)return;if(resultError||!data)setError("This invitation is unavailable for the signed-in account. Check the email address or ask your administrator for help.");else{setContext(data);setAccepted(data.status==="accepted");}}).catch(()=>live&&setError("Invitation details could not be verified."));return()=>{live=false;}},[invitationId]);
  async function accept(){setBusy(true);setError("");try{const {data,error:acceptError}=await acceptStaffInvitation(invitationId);if(acceptError||!data){setError("The invitation could not be accepted. It may have expired, been revoked, or already been used.");return;}if(data.status==="accepted"||data.status==="already_used"){setAccepted(true);await refreshAccess();}else{setError(data.status==="expired"?"This invitation has expired. Ask your administrator to send a new one.":data.status==="revoked"?"This invitation has been revoked.":data.status==="already_member"?"You already have access to this institution. Ask an administrator to review your access.":"This invitation could not be matched to the signed-in account.");}}catch{setError("Invitation acceptance is temporarily unavailable.");}finally{setBusy(false);}}
  async function setInvitedPassword(e:FormEvent){e.preventDefault();setError("");const validation=validatePasswordConfirmation(newPassword,confirmPassword);if(validation){setError(validation);return;}setBusy(true);try{const {error:passwordError}=await getSupabaseClient().auth.updateUser({password:newPassword});if(passwordError)throw passwordError;setPasswordReady(true);}catch{setError("The password could not be saved. Please try again.");}finally{setBusy(false);}}
  return <AuthCard><div className="auth-form-wrap"><div className="auth-mark"><ShieldCheck size={20}/></div><p className="auth-kicker">INSTITUTION INVITATION</p><h2>{accepted?"Your access is ready":"Review your invitation"}</h2><p className="auth-subtitle">Signed in as <strong>{user.email}</strong></p>{error&&<AuthNotice error>{error}</AuthNotice>}{context&&<div className="invite-context"><div><small>INSTITUTION</small><strong>{context.institutionName}</strong></div><div><small>ASSIGNED ACCESS</small><strong>{context.role.replaceAll("_"," ")}{context.scope==="branch"&&context.branchName?` · ${context.branchName}`:""}</strong></div><div><small>INVITATION STATUS</small><strong>{accepted?"Accepted":context.status.replaceAll("_"," ")}</strong></div><p>Access is applied by the institution’s authorization system after you accept. This page cannot change your role.</p></div>}{context?.status==="expired"&&<AuthNotice error>This invitation has expired. Ask your administrator to send a new one.</AuthNotice>}{context?.status==="revoked"&&<AuthNotice error>This invitation has been revoked.</AuthNotice>}{context?.status==="delivery_failed"&&<AuthNotice error>The invitation delivery did not complete. Contact your institution administrator.</AuthNotice>}{needsPasswordSetup&&!passwordReady&&!accepted?<form onSubmit={setInvitedPassword}><p className="auth-footnote">Create a password for this new account before accepting your institution access.</p><label className="auth-label" htmlFor="invite-new-password">Create password</label><div className="auth-input-wrap"><LockKeyhole size={17}/><input id="invite-new-password" type="password" autoComplete="new-password" value={newPassword} onChange={e=>setNewPassword(e.target.value)}/></div><label className="auth-label" htmlFor="invite-confirm-password">Confirm password</label><div className="auth-input-wrap"><LockKeyhole size={17}/><input id="invite-confirm-password" type="password" autoComplete="new-password" value={confirmPassword} onChange={e=>setConfirmPassword(e.target.value)}/></div><button className="auth-primary" disabled={busy||!context}>{busy?<><LoaderCircle className="spin" size={17}/> Saving…</>:<>Save password <ArrowRight size={17}/></>}</button></form>:accepted?<button className="auth-primary" onClick={()=>go("/")}>Open workspace <ArrowRight size={17}/></button>:<button className="auth-primary" onClick={accept} disabled={busy||!context||context.status==="revoked"||context.status==="expired"||context.status==="delivery_failed"||context.status==="accepted"}>{busy?<><LoaderCircle className="spin" size={17}/> Verifying…</>:<>Accept invitation <ArrowRight size={17}/></>}</button>}</div></AuthCard>;
}

function AccessPending({ user, logout }: { user: User; logout: () => Promise<void> }) {
  return <AuthCard><div className="auth-form-wrap"><div className="auth-mark"><ShieldCheck size={20}/></div><p className="auth-kicker">ACCESS NOT YET ASSIGNED</p><h2>Your account is secure</h2><p className="auth-subtitle">Signed in as {user.email}. An authenticated account does not grant institution access by itself. Ask an institution administrator to invite this address.</p><button className="auth-primary" onClick={()=>void logout()}>Sign out <ArrowRight size={17}/></button></div></AuthCard>;
}

export function AuthExperience({ children }: { children: (state: AuthRenderState) => ReactNode }) {
  const [page,setPage]=useState<Page>(currentPage());
  const [session,setSession]=useState<Session|null>(null);
  const [authReady,setAuthReady]=useState(!isSupabaseConfigured);
  const [access,setAccess]=useState<AccessContext|null>(null);
  // The trusted invite sender adds setup=1 to the Auth redirect for a newly
  // created identity. This flag controls UX only; the database does not trust it.
  const [needsPasswordSetup]=useState(()=>new URLSearchParams(window.location.search).get("setup")==="1"||new URLSearchParams(window.location.hash.slice(1)).get("type")==="invite");
  const [accessReady,setAccessReady]=useState(false);
  const refreshAccess=useCallback(async()=>{try{const {data,error}=await getAccessContext();if(error)throw error;setAccess(data??null);}catch{setAccess(null);}finally{setAccessReady(true);}},[]);
  const logout=useCallback(async()=>{if(isSupabaseConfigured)await getSupabaseClient().auth.signOut();setSession(null);setAccess(null);setPage("login");go("/login");},[]);
  useEffect(()=>{const pop=()=>setPage(currentPage());window.addEventListener("popstate",pop);return()=>window.removeEventListener("popstate",pop);},[]);
  useEffect(()=>{if(!isSupabaseConfigured)return;let active=true;const client=getSupabaseClient();client.auth.getSession().then(async({data})=>{if(!active)return;const current=data.session;if(current){const {data:userData,error}=await client.auth.getUser();if(!active)return;if(error||!userData.user){await client.auth.signOut();setSession(null);}else setSession(current);}setAuthReady(true);}).catch(()=>{if(active){setSession(null);setAuthReady(true);}});const {data:{subscription}}=client.auth.onAuthStateChange((_event,next)=>{if(!active)return;setSession(next);if(_event==="SIGNED_OUT"){setAccess(null);setAccessReady(false);}});return()=>{active=false;subscription.unsubscribe();};},[]);
  useEffect(()=>{if(session){setAccessReady(false);void refreshAccess();}else{setAccess(null);setAccessReady(false);}},[session,refreshAccess]);
  if(!authReady)return <AuthCard><div className="auth-form-wrap auth-loading"><LoaderCircle className="spin"/><p>Checking your secure session…</p></div></AuthCard>;
  if(page==="recover")return <RecoverScreen unavailable={!isSupabaseConfigured}/>;
  if(page==="reset-password")return <ResetPasswordScreen unavailable={!isSupabaseConfigured} hasSession={Boolean(session)}/>;
  if(page==="accept-invitation"){
    if(!session)return <LoginScreen invitationId={new URLSearchParams(window.location.search).get("invitation")??undefined} unavailable={!isSupabaseConfigured}/>;
    return <InvitationScreen user={session.user} refreshAccess={refreshAccess} needsPasswordSetup={needsPasswordSetup}/>;
  }
  if(!session)return <LoginScreen unavailable={!isSupabaseConfigured}/>;
  if(!accessReady)return <AuthCard><div className="auth-form-wrap auth-loading"><LoaderCircle className="spin"/><p>Checking institution permissions…</p></div></AuthCard>;
  if(page==="bootstrap")return <>{children({user:session.user,access,logout,navigate:go,refreshAccess})}</>;
  const hasActiveAccess=Boolean(access?.platformRoles?.some(r=>r.role==="super_admin"&&r.status==="active")||access?.memberships.some(m=>m.membershipStatus==="active"&&m.roles.some(r=>r.status==="active")));
  if(!hasActiveAccess)return <AccessPending user={session.user} logout={logout}/>;
  if(page==="access")return <>{children({user:session.user,access,logout,navigate:go,refreshAccess})}</>;
  return <>{children({user:session.user,access,logout,navigate:go,refreshAccess})}</>;
}
