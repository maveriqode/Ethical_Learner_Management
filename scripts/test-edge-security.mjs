import assert from "node:assert/strict";
import { readdir, readFile } from "node:fs/promises";
import { resolve } from "node:path";

const root = process.cwd();
const config = await readFile(resolve(root, "supabase/config.toml"), "utf8");
assert.match(config, /\[auth\][\s\S]*?enable_signup\s*=\s*false/, "public signup must remain disabled");
const functionDirectories = await readdir(resolve(root, "supabase/functions"), { withFileTypes: true });
const handlers = functionDirectories.filter((entry) => entry.isDirectory());
assert.ok(handlers.length > 0, "at least one authenticated Edge Function is expected");
for (const handler of handlers) {
  const source = await readFile(resolve(root, "supabase/functions", handler.name, "index.ts"), "utf8");
  assert.match(source, /withSupabase\(\{\s*auth:\s*["']user["']\s*\}/, `${handler.name} must require a verified user JWT`);
  assert.match(source, /ctx\.supabase\.rpc|ctx\.supabase\.from/, `${handler.name} must use the caller-context client for database authorization`);
}
const frontendFiles = await readdir(resolve(root, "src"), { recursive: true });
for (const relative of frontendFiles.filter((name) => typeof name === "string" && /\.(ts|tsx|js|jsx)$/.test(name))) {
  const source = await readFile(resolve(root, "src", relative), "utf8");
  assert.doesNotMatch(source, /SUPABASE_SERVICE_ROLE|sb_secret_[A-Za-z0-9_-]+|service_role[_-]?key/i, `privileged credential reference found in ${relative}`);
}
console.log(`PASS: ${handlers.length} Edge handlers require user JWT and database checks; frontend contains no privileged key reference.`);
