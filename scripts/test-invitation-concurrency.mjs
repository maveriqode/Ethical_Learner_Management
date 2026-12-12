import { execFileSync } from "node:child_process";
import { randomUUID } from "node:crypto";
import { fileURLToPath } from "node:url";
import pg from "pg";

const cliEntrypoint = fileURLToPath(new URL("../node_modules/supabase/dist/supabase.js", import.meta.url));
const statusText = execFileSync(process.execPath, [cliEntrypoint, "status", "--output", "json"], { encoding: "utf8" });
const dbUrl = JSON.parse(statusText).DB_URL;
if (!dbUrl || !new URL(dbUrl).hostname.match(/^(127\.0\.0\.1|localhost)$/)) {
  throw new Error("Refusing concurrency test unless Supabase CLI reports a local database URL");
}

const { Client } = pg;
const id = () => randomUUID();
const institutionId = id();
const requesterId = id();
const inviteeId = id();
const membershipId = id();
const invitationId = id();
const requestId = id();
const slug = `race-${institutionId.slice(0, 8)}`;
const requester = new Client({ connectionString: dbUrl, application_name: "tenant-security-race-requester" });
const contender = new Client({ connectionString: dbUrl, application_name: "tenant-security-race-contender" });

async function cleanup(client) {
  await client.query("BEGIN");
  await client.query("DELETE FROM public.audit_events WHERE request_id = $1", [requestId]);
  await client.query("DELETE FROM public.provisioning_events WHERE invitation_id = $1", [invitationId]);
  await client.query("DELETE FROM public.invitations WHERE id = $1", [invitationId]);
  await client.query("DELETE FROM public.role_assignments WHERE institution_id = $1", [institutionId]);
  await client.query("DELETE FROM public.institution_memberships WHERE institution_id = $1", [institutionId]);
  await client.query("DELETE FROM public.institutions WHERE id = $1", [institutionId]);
  await client.query("DELETE FROM auth.users WHERE id = ANY($1::uuid[])", [[requesterId, inviteeId]]);
  await client.query("COMMIT");
}

try {
  await requester.connect();
  await contender.connect();
  await requester.query("BEGIN");
  await requester.query("INSERT INTO auth.users (id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES ($1,'authenticated','authenticated',$2,'',now(),'{}','{}',now(),now()),($3,'authenticated','authenticated',$4,'',now(),'{}','{}',now(),now())", [requesterId, `admin-${slug}@example.test`, inviteeId, `learner-${slug}@example.test`]);
  await requester.query("INSERT INTO public.institutions (id,slug,display_name) VALUES ($1,$2,$3)", [institutionId, slug, "Race test tenant"]);
  await requester.query("INSERT INTO public.institution_memberships (id,institution_id,user_id,status,invited_at,activated_at) VALUES ($1,$2,$3,'active',NULL,now()),($4,$2,$5,'invited',now(),NULL)", [id(), institutionId, requesterId, membershipId, inviteeId]);
  await requester.query("INSERT INTO public.role_assignments (user_id,role,scope_type,institution_id,institution_membership_id) SELECT $1,'admin','institution',$2,id FROM public.institution_memberships WHERE institution_id=$2 AND user_id=$1", [requesterId, institutionId]);
  await requester.query("INSERT INTO public.invitations (id,request_id,institution_id,scope_type,target_email,requested_role,requested_by,target_user_id,membership_id,status,sent_at,expires_at) VALUES ($1,$2,$3,'institution',$4,'admissions',$5,$6,$7,'sent',now(),now()+interval '1 hour')", [invitationId, requestId, institutionId, `learner-${slug}@example.test`, requesterId, inviteeId, membershipId]);
  await requester.query("COMMIT");

  await requester.query("BEGIN");
  await requester.query("SELECT id FROM public.invitations WHERE id=$1 FOR UPDATE", [invitationId]);
  await requester.query("SELECT set_config('request.jwt.claims',$1,true)", [JSON.stringify({ sub: inviteeId, role: "authenticated" })]);

  await contender.query("BEGIN");
  await contender.query("SELECT set_config('request.jwt.claims',$1,true)", [JSON.stringify({ sub: inviteeId, role: "authenticated" })]);
  const secondAttempt = contender.query("SELECT public.accept_invitation_by_identity($1) AS result", [invitationId]);
  let waiting = false;
  const deadline = Date.now() + 5000;
  while (Date.now() < deadline) {
    const probe = await requester.query("SELECT wait_event_type FROM pg_stat_activity WHERE application_name='tenant-security-race-contender' AND wait_event_type='Lock'");
    if (probe.rowCount) { waiting = true; break; }
    await new Promise((resolve) => setTimeout(resolve, 20));
  }
  if (!waiting) throw new Error("Second acceptance did not block on the invitation row lock");

  const first = await requester.query("SELECT public.accept_invitation_by_identity($1) AS result", [invitationId]);
  await requester.query("COMMIT");
  const second = await secondAttempt;
  await contender.query("COMMIT");
  const outcomes = [first.rows[0].result.status, second.rows[0].result.status].sort();
  if (outcomes[0] !== "accepted" || outcomes[1] !== "already_used") {
    throw new Error(`Unexpected concurrent identity-verified acceptance results: ${outcomes.join(",")}`);
  }
  console.log("PASS: concurrent identity-verified acceptance serialized; one accepted, one already_used");
} finally {
  for (const client of [requester, contender]) {
    try { await client.query("ROLLBACK"); } catch {}
  }
  try { await cleanup(requester); } catch {}
  await Promise.all([requester.end().catch(() => {}), contender.end().catch(() => {})]);
}
