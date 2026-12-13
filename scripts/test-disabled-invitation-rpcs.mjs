import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import pg from "pg";

const cliEntrypoint = fileURLToPath(new URL("../node_modules/supabase/dist/supabase.js", import.meta.url));
const statusText = execFileSync(process.execPath, [cliEntrypoint, "status", "--output", "json"], { encoding: "utf8" });
const dbUrl = JSON.parse(statusText).DB_URL;
if (!dbUrl || !new URL(dbUrl).hostname.match(/^(127\\.0\\.0\\.1|localhost)$/)) {
  throw new Error("Refusing invitation-RPC policy check unless Supabase CLI reports a local database URL");
}

const { Client } = pg;
const client = new Client({ connectionString: dbUrl, application_name: "legacy-invitation-rpc-policy-check" });

try {
  await client.connect();
  const { rows } = await client.query(`
    SELECT
      NOT has_function_privilege('anon', 'public.request_invitation(uuid,uuid,uuid,text,public.app_role)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('authenticated', 'public.request_invitation(uuid,uuid,uuid,text,public.app_role)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('service_role', 'public.request_invitation(uuid,uuid,uuid,text,public.app_role)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.record_invitation_delivery(uuid,uuid,text)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('authenticated', 'public.record_invitation_delivery(uuid,uuid,text)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('service_role', 'public.record_invitation_delivery(uuid,uuid,text)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.accept_invitation(uuid)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('authenticated', 'public.accept_invitation(uuid)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('service_role', 'public.accept_invitation(uuid)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.accept_invitation_by_identity(uuid)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('authenticated', 'public.accept_invitation_by_identity(uuid)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('service_role', 'public.accept_invitation_by_identity(uuid)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.get_invitation_context(uuid)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('authenticated', 'public.get_invitation_context(uuid)'::regprocedure, 'EXECUTE')
      AND NOT has_function_privilege('service_role', 'public.get_invitation_context(uuid)'::regprocedure, 'EXECUTE')
      AS legacy_invitation_rpcs_disabled
  `);
  if (rows[0]?.legacy_invitation_rpcs_disabled !== true) {
    throw new Error("Legacy invitation RPCs remain executable; direct-credential-only onboarding is not enforced");
  }
  console.log("PASS: legacy invitation provisioning and acceptance RPCs are disabled for all API roles");
} finally {
  await client.end().catch(() => {});
}
