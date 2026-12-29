import { useCallback, useEffect, useMemo, useState } from "react";
import { Building2, CalendarCheck, CreditCard, FileText, GraduationCap, LoaderCircle, RefreshCw, ShieldCheck } from "lucide-react";
import type { AccessContext } from "./lib/tenant-security";
import { getSupabaseClient } from "./lib/supabase";

type Props = { access: AccessContext | null };
type Counts = { learners: number; applications: number; attendance: number; fees: number };
type InstitutionScope = { institutionId: string; branchIds: string[] | null };
type Institution = { id: string; display_name: string; slug: string };

const emptyCounts: Counts = { learners: 0, applications: 0, attendance: 0, fees: 0 };

export default function WorkspaceOverview({ access }: Props) {
  const scopes = useMemo<InstitutionScope[]>(() => {
    const byInstitution = new Map<string, string[] | null>();
    for (const membership of access?.memberships ?? []) {
      if (membership.membershipStatus !== "active") continue;
      const activeRoles = membership.roles.filter(role => role.status === "active");
      if (!activeRoles.length) continue;
      if (activeRoles.some(role => role.scope === "institution")) {
        byInstitution.set(membership.institutionId, null);
        continue;
      }
      const branchIds = membership.branches
        .filter(branch => branch.status === "active" && activeRoles.some(role => role.scope === "branch" && role.branchId === branch.branchId))
        .map(branch => branch.branchId);
      if (!byInstitution.has(membership.institutionId) && branchIds.length) byInstitution.set(membership.institutionId, branchIds);
      else if (branchIds.length && byInstitution.get(membership.institutionId) !== null) {
        byInstitution.set(membership.institutionId, Array.from(new Set([...(byInstitution.get(membership.institutionId) ?? []), ...branchIds])));
      }
    }
    return Array.from(byInstitution, ([institutionId, branchIds]) => ({ institutionId, branchIds }));
  }, [access]);

  const [counts, setCounts] = useState<Counts>(emptyCounts);
  const [institutions, setInstitutions] = useState<Institution[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [reloadKey, setReloadKey] = useState(0);

  const load = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      if (!scopes.length) {
        setCounts(emptyCounts);
        setInstitutions([]);
        setLoading(false);
        return;
      }
      const db = getSupabaseClient();
      const ids = scopes.map(scope => scope.institutionId);
      const { data: institutionRows, error: institutionError } = await db
        .from("institutions")
        .select("id,display_name,slug")
        .in("id", ids)
        .order("display_name");
      if (institutionError) throw institutionError;

      const totals: Counts = { ...emptyCounts };
      for (const scope of scopes) {
        const query = (table: "student_profiles" | "admission_applications" | "attendance_sessions" | "fee_invoices") => {
          let request = db.from(table).select("id", { count: "exact", head: true }).eq("institution_id", scope.institutionId);
          if (scope.branchIds) request = request.in("branch_id", scope.branchIds);
          return request;
        };
        const [learners, applications, attendance, fees] = await Promise.all([
          query("student_profiles"), query("admission_applications"), query("attendance_sessions"), query("fee_invoices")
        ]);
        const failed = [learners, applications, attendance, fees].find(result => result.error);
        if (failed?.error) throw failed.error;
        totals.learners += learners.count ?? 0;
        totals.applications += applications.count ?? 0;
        totals.attendance += attendance.count ?? 0;
        totals.fees += fees.count ?? 0;
      }
      setCounts(totals);
      setInstitutions((institutionRows ?? []) as Institution[]);
    } catch {
      setError("Some institution information could not be loaded. Your access is still protected. Refresh to try again.");
    } finally {
      setLoading(false);
    }
  }, [scopes, reloadKey]);

  useEffect(() => { void load(); }, [load]);

  const items = [
    { label: "Active learners", value: counts.learners, Icon: GraduationCap, note: "Learner profiles in your scope", tone: "violet" },
    { label: "Admission applications", value: counts.applications, Icon: FileText, note: "Applications across your scope", tone: "blue" },
    { label: "Attendance sessions", value: counts.attendance, Icon: CalendarCheck, note: "Scheduled learning sessions", tone: "green" },
    { label: "Fee invoices", value: counts.fees, Icon: CreditCard, note: "Invoices in your scope", tone: "amber" },
  ];

  return <section className="institution-overview" aria-label="Institution overview">
    <div className="institution-overview-heading">
      <div><p className="eyebrow">AT A GLANCE</p><h2>Institute overview</h2><p>Live records visible to your verified institution access.</p></div>
      <button className="institution-refresh-button" onClick={() => setReloadKey(key => key + 1)} disabled={loading}><RefreshCw size={15} className={loading ? "spin" : ""}/> Refresh data</button>
    </div>
    <div className="institution-scope-strip">
      <span className="institution-scope-icon"><Building2 size={17}/></span>
      <div><strong>{institutions.length ? institutions.map(row => row.display_name).join(" · ") : scopes.length ? "Institution access verified" : "No active institution scope"}</strong><small>{scopes.length} {scopes.length === 1 ? "institution" : "institutions"} · {scopes.some(scope => scope.branchIds === null) ? "Institution-wide access" : `${scopes.reduce((total, scope) => total + (scope.branchIds?.length ?? 0), 0)} active branch scopes`}</small></div>
      <span className="institution-scope-verified"><ShieldCheck size={14}/> Verified</span>
    </div>
    {error && <div className="institution-load-error" role="alert">{error}</div>}
    {!scopes.length && !loading && <div className="institution-load-error" role="status">Your account is signed in, but no active institution or branch scope was returned. Ask the platform administrator to review your membership assignment.</div>}
    <div className="institution-metric-grid">{items.map(({ label, value, Icon, note, tone }) => <article className="institution-metric-card" key={label}><div className="institution-metric-top"><span>{label}</span><i className={tone}><Icon size={19}/></i></div><strong>{loading ? <LoaderCircle size={22} className="spin"/> : value.toLocaleString("en-IN")}</strong><small>{note}</small></article>)}</div>
  </section>;
}
