import { useCallback, useEffect, useState } from "react";
import { getSupabaseClient } from "./lib/supabase";

const PRIMARY_ID = "4b04643b-0592-4a31-b722-3a86bfbe88d1";
const APPROVER_ID = "1b53c66d-1fe2-4c33-8008-bf27b2974d8c";

type BootstrapState = {
  status: "not_started" | "pending" | "completed" | "already_initialized";
  request_id?: string;
};

export default function SuperAdminBootstrap({ user, logout }: { user: { id: string; email?: string }; logout: () => Promise<void> }) {
  const [state, setState] = useState<BootstrapState | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  const invoke = useCallback(async (action: "request" | "approve" | "status") => {
    setBusy(true);
    setError("");
    try {
      const { data, error: invokeError } = await getSupabaseClient().functions.invoke("super-admin-bootstrap", { body: { action } });
      if (invokeError) throw invokeError;
      if (!data?.status) throw new Error("Bootstrap service returned an invalid response.");
      setState(data as BootstrapState);
    } catch (e) {
      setError(e instanceof Error ? e.message : "Bootstrap request failed. Please retry.");
    } finally {
      setBusy(false);
    }
  }, []);

  useEffect(() => { void invoke("status"); }, [invoke]);

  const isRequester = user.id === PRIMARY_ID;
  const isApprover = user.id === APPROVER_ID;
  const canAct = isRequester || isApprover;
  const title = state?.status === "completed" || state?.status === "already_initialized"
    ? "Super Admin bootstrap complete"
    : state?.status === "pending" ? "Approval required"
    : "Secure platform setup";

  return <main style={{ minHeight: "100vh", background: "#f5f7fb", display: "grid", placeItems: "center", padding: 24, color: "#172033" }}>
    <section style={{ width: "min(100%, 560px)", background: "#fff", border: "1px solid #e5e9f1", borderRadius: 20, padding: 32, boxShadow: "0 18px 60px #17203312" }}>
      <div style={{ color: "#5367d9", fontSize: 12, fontWeight: 800, letterSpacing: 1.5 }}>ETHICAL LEARNER · SECURITY SETUP</div>
      <h1 style={{ fontSize: 28, margin: "12px 0 8px" }}>{title}</h1>
      <p style={{ color: "#647087", lineHeight: 1.6 }}>A one-time two-person approval assigns the platform Super Admin role to devanshshukla3004@gmail.com. The requester cannot approve their own request.</p>
      <div style={{ background: "#f7f8fc", borderRadius: 12, padding: 16, margin: "20px 0", lineHeight: 1.8 }}>
        <div><strong>Signed in:</strong> {user.email ?? "Verified account"}</div>
        <div><strong>Current step:</strong> {state?.status ?? "Checking..."}</div>
        <div><strong>Request:</strong> {state?.request_id ?? "Not created"}</div>
      </div>
      {!canAct && <p role="alert" style={{ color: "#b42318" }}>This account is not one of the two designated bootstrap identities.</p>}
      {canAct && state?.status === "not_started" && isRequester && <button disabled={busy} onClick={() => void invoke("request")} style={buttonStyle}>{busy ? "Submitting..." : "Request Super Admin setup"}</button>}
      {canAct && state?.status === "pending" && isApprover && <button disabled={busy} onClick={() => void invoke("approve")} style={buttonStyle}>{busy ? "Approving..." : "Approve and assign Devansh as Super Admin"}</button>}
      {canAct && state?.status === "pending" && isRequester && <p style={{ color: "#8a5a00" }}>Request submitted. MAVERIQODE must sign in with its own account and approve this request.</p>}
      {(state?.status === "completed" || state?.status === "already_initialized") && <p style={{ color: "#137547", fontWeight: 700 }}>The platform role is initialized. Sign out and sign back in to refresh access.</p>}
      {error && <p role="alert" style={{ color: "#b42318", marginTop: 16 }}>{error}</p>}
      <div style={{ display: "flex", gap: 12, marginTop: 24 }}>
        <button disabled={busy || !canAct} onClick={() => void invoke("status")} style={secondaryStyle}>Refresh status</button>
        <button onClick={() => void logout()} style={secondaryStyle}>Sign out</button>
      </div>
    </section>
  </main>;
}

const buttonStyle = { background: "#293cbb", color: "#fff", border: 0, borderRadius: 10, padding: "13px 18px", fontWeight: 700, cursor: "pointer" };
const secondaryStyle = { background: "#fff", color: "#344054", border: "1px solid #d0d5dd", borderRadius: 10, padding: "11px 15px", fontWeight: 600, cursor: "pointer" };
