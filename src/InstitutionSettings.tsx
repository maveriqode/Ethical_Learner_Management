import { useCallback, useEffect, useMemo, useState, type FormEvent } from "react";
import { Building2, CheckCircle2, Clock3, LoaderCircle, RefreshCw, Save, ShieldCheck } from "lucide-react";
import type { AccessContext } from "./lib/tenant-security";
import { getSupabaseClient } from "./lib/supabase";

type Institution = { id: string; display_name: string; slug: string; timezone: string; status: string };
type Props = { access: AccessContext | null; onBack: () => void };

export default function InstitutionSettings({ access, onBack }: Props) {
  const institutionIds = useMemo(
    () => Array.from(new Set((access?.memberships ?? []).filter(m => m.membershipStatus === "active").map(m => m.institutionId))),
    [access]
  );
  const [institutions, setInstitutions] = useState<Institution[]>([]);
  const [selectedId, setSelectedId] = useState("");
  const [displayName, setDisplayName] = useState("");
  const [timezone, setTimezone] = useState("Asia/Kolkata");
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  const selected = institutions.find(row => row.id === selectedId) ?? null;
  const canEdit = Boolean(selected && access?.memberships.some(m =>
    m.institutionId === selected.id &&
    m.membershipStatus === "active" &&
    m.roles.some(r => r.role === "admin" && r.status === "active" && r.scope === "institution")
  ));

  const load = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      if (!institutionIds.length) {
        setInstitutions([]);
        setSelectedId("");
        return;
      }
      const { data, error: queryError } = await getSupabaseClient()
        .from("institutions")
        .select("id,display_name,slug,timezone,status")
        .in("id", institutionIds)
        .order("display_name");
      if (queryError) throw queryError;
      const rows = (data ?? []) as Institution[];
      setInstitutions(rows);
      setSelectedId(current => rows.some(row => row.id === current) ? current : rows[0]?.id ?? "");
    } catch {
      setError("Institution settings could not be loaded for your verified workspace.");
    } finally {
      setLoading(false);
    }
  }, [institutionIds]);

  useEffect(() => { void load(); }, [load]);

  useEffect(() => {
    if (!selected) return;
    setDisplayName(selected.display_name);
    setTimezone(selected.timezone);
    setNotice("");
  }, [selectedId, selected?.display_name, selected?.timezone]);

  async function save(event: FormEvent) {
    event.preventDefault();
    if (!selected || !canEdit) return;
    setSaving(true);
    setError("");
    setNotice("");
    try {
      const { error: rpcError } = await getSupabaseClient().rpc("update_institution_workspace_settings", {
        p_institution_id: selected.id,
        p_display_name: displayName.trim(),
        p_timezone: timezone.trim()
      });
      if (rpcError) throw rpcError;
      setInstitutions(rows => rows.map(row => row.id === selected.id
        ? { ...row, display_name: displayName.trim(), timezone: timezone.trim() }
        : row
      ));
      setNotice("Institution settings saved. The change was recorded in the audit history.");
    } catch (cause) {
      const message = cause instanceof Error ? cause.message : "";
      setError(message.includes("invalid_timezone")
        ? "Enter a valid IANA timezone, for example Asia/Kolkata."
        : message.includes("institution_admin_required")
          ? "Only an Institution Admin with institution-wide scope can change these settings."
          : "Settings could not be saved. Refresh the workspace and try again.");
    } finally {
      setSaving(false);
    }
  }

  return <section className="academic-page">
    <button className="academic-back" onClick={onBack}>← Back to overview</button>
    <div className="academic-heading">
      <div className="academic-icon"><Building2 size={22}/></div>
      <div><p className="eyebrow">WORKSPACE CONFIGURATION</p><h1>Institution settings</h1><p>Manage the institution identity and regional timezone under your verified tenant permissions.</p></div>
    </div>
    <div className="academic-toolbar">
      <label>Institution workspace
        <select value={selectedId} onChange={event => setSelectedId(event.target.value)} disabled={loading || !institutions.length}>
          {!institutions.length && <option value="">No active institution access</option>}
          {institutions.map(row => <option key={row.id} value={row.id}>{row.display_name} · {row.slug}</option>)}
        </select>
      </label>
      <button className="academic-secondary" onClick={() => void load()} disabled={loading}><RefreshCw size={15}/> Refresh</button>
    </div>
    {error && <div className="academic-alert academic-error" role="alert">{error}</div>}
    {notice && <div className="academic-alert" role="status"><CheckCircle2 size={16}/>{notice}</div>}
    {loading ? <div className="academic-empty"><LoaderCircle className="spin" size={24}/> Loading institution settings…</div>
      : !selected ? <div className="academic-empty"><Building2 size={26}/><h2>No institution workspace available</h2><p>An active institution membership is required to view workspace settings.</p></div>
      : <>
        <div className="academic-card">
          <div className="academic-card-head"><div><h2>Institution identity</h2><p>Changes apply to the selected institution and are audit logged.</p></div><span className="academic-status">{selected.status}</span></div>
          {canEdit && selected.status === "active" ? <form className="academic-form" onSubmit={save}>
            <label>Institution display name<input required minLength={1} maxLength={160} value={displayName} onChange={event => setDisplayName(event.target.value)} /></label>
            <label>Institution slug<input value={selected.slug} readOnly /></label>
            <label>Timezone<input required maxLength={80} value={timezone} onChange={event => setTimezone(event.target.value)} placeholder="Asia/Kolkata" /></label>
            <p className="academic-help">Use an IANA timezone such as Asia/Kolkata, Asia/Dubai or Europe/London. The server validates the timezone before saving.</p>
            <div className="academic-actions"><button className="academic-primary" disabled={saving || !displayName.trim() || !timezone.trim()}>{saving ? <LoaderCircle className="spin" size={15}/> : <Save size={15}/>} Save settings</button></div>
          </form> : <div className="academic-form">
            <label>Institution display name<input value={selected.display_name} readOnly /></label>
            <label>Institution slug<input value={selected.slug} readOnly /></label>
            <label>Timezone<input value={selected.timezone} readOnly /></label>
            <p className="academic-help"><ShieldCheck size={14}/> {selected.status !== "active" ? "This institution is not active. Settings are read-only." : "Editing requires an active Institution Admin role with institution-wide scope."}</p>
          </div>}
        </div>
        <div className="academic-card">
          <div className="academic-card-head"><div><h2>Security and governance</h2><p>Workspace settings never override server-side authorization.</p></div><ShieldCheck size={19}/></div>
          <div className="platform-governance-list">
            <div><CheckCircle2/><span><strong>Tenant isolation</strong><small>Institution and branch access remains enforced by PostgreSQL RLS.</small></span><b>Enforced</b></div>
            <div><CheckCircle2/><span><strong>Audited configuration</strong><small>Institution identity changes are written to the append-only audit event stream.</small></span><b>Enabled</b></div>
            <div><Clock3/><span><strong>Branch lifecycle</strong><small>Branch creation and suspension remain controlled by the platform Super Admin.</small></span><b>Restricted</b></div>
          </div>
        </div>
      </>}
  </section>;
}
