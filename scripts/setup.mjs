#!/usr/bin/env node
// One-command laptop setup for Agent OS: Supabase backend (README "Connect it
// to your agents" step 1) and the relay plus Claude Code hooks (step 3).
//
//   node scripts/setup.mjs --project-ref <ref>       backend + relay + hooks
//   node scripts/setup.mjs --relay-only              relay + hooks, backend already up
//   node scripts/setup.mjs --project-ref <ref> --no-hooks
//
// Safe to re-run: the ingest token is reused from ~/.agentos/config.json, and
// hooks already pointing at the relay are left alone. Everything it needs to
// know (function names, the relay's command name, the hook list) is read from
// the repo at run time, so it follows the code instead of copying it. If you
// change a setup step, change this file in the same commit (see CLAUDE.md).

import { spawnSync } from "node:child_process";
import { randomBytes } from "node:crypto";
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const repo = join(dirname(fileURLToPath(import.meta.url)), "..");
const args = process.argv.slice(2);
const flag = (name) => args.includes(name);
const opt = (name) => {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : undefined;
};

// npx and npm are .cmd shims on Windows and only resolve through a shell.
function run(cmd, cmdArgs, { capture = false, allowFail = false } = {}) {
  console.log(`\n> ${cmd} ${cmdArgs.join(" ").replace(/INGEST_TOKEN=\S+/, "INGEST_TOKEN=***")}`);
  const r = spawnSync(cmd, cmdArgs, {
    cwd: repo,
    stdio: capture ? ["inherit", "pipe", "inherit"] : "inherit",
    shell: process.platform === "win32",
    encoding: "utf8",
  });
  if (r.status !== 0 && !allowFail) {
    console.error(`\nStopped: "${cmd} ${cmdArgs[0] ?? ""}" failed. Fix that and re-run; finished steps are skipped or repeated harmlessly.`);
    process.exit(r.status ?? 1);
  }
  return r.stdout ?? "";
}

// --yes skips npx's "install supabase?" prompt on first use.
const sb = (...a) => run("npx", ["--yes", "supabase", ...a]);

const agentosHome = process.env.AGENTOS_HOME ?? join(homedir(), ".agentos");
const configPath = join(agentosHome, "config.json");
const config = existsSync(configPath) ? JSON.parse(readFileSync(configPath, "utf8")) : {};

const [major] = process.versions.node.split(".").map(Number);
const relayPkg = JSON.parse(readFileSync(join(repo, "relay", "package.json"), "utf8"));
const minNode = Number((relayPkg.engines?.node ?? ">=20").replace(/\D+/g, " ").trim().split(" ")[0]);
if (major < minNode) {
  console.error(`Node ${minNode}+ is needed (this is ${process.versions.node}).`);
  process.exit(1);
}

// ---------------------------------------------------------------- backend
const ref = opt("--project-ref");
if (!flag("--relay-only")) {
  if (!ref) {
    console.error("Pass --project-ref <ref> (from your Supabase project's URL), or --relay-only.");
    process.exit(2);
  }
  config.token ??= randomBytes(32).toString("hex");

  // Log in only when the CLI can't already see your projects.
  const probe = spawnSync("npx", ["--yes", "supabase", "projects", "list"], {
    cwd: repo, stdio: "ignore", shell: process.platform === "win32",
  });
  if (probe.status !== 0) sb("login");
  sb("link", "--project-ref", ref);
  sb("db", "push");
  sb("secrets", "set", `INGEST_TOKEN=${config.token}`, "--project-ref", ref);

  // Every folder in supabase/functions; per-function settings such as
  // verify_jwt come from supabase/config.toml.
  const fnDir = join(repo, "supabase", "functions");
  const functions = readdirSync(fnDir, { withFileTypes: true })
    .filter((d) => d.isDirectory() && !d.name.startsWith("_"))
    .map((d) => d.name);
  for (const fn of functions) sb("functions", "deploy", fn, "--project-ref", ref);

  const endpoint = functions.includes("ingest") ? "ingest" : functions[0];
  config.url = `https://${ref}.supabase.co/functions/v1/${endpoint}`;
}

// ---------------------------------------------------------------- relay
if (!config.url || !config.token) {
  console.error(`No endpoint in ${configPath}. Run once with --project-ref <ref> first.`);
  process.exit(2);
}
mkdirSync(agentosHome, { recursive: true });
writeFileSync(configPath, JSON.stringify(config, null, 2) + "\n");
console.log(`\nWrote ${configPath}`);

const bin = Object.keys(relayPkg.bin ?? {})[0] ?? "agentos";
run("npm", ["install", "-g", "./relay"]); // relative: a repo path with spaces breaks the Windows shell
run(bin, ["test"]);

// ---------------------------------------------------------------- hooks
if (!flag("--no-hooks")) {
  // The relay prints the hook block it expects; take the JSON out of it.
  const printed = run(bin, ["install", "claude-code"], { capture: true });
  const wanted = JSON.parse(printed.slice(printed.indexOf("{"), printed.lastIndexOf("}") + 1)).hooks;

  const settingsPath = join(homedir(), ".claude", "settings.json");
  const settings = existsSync(settingsPath) ? JSON.parse(readFileSync(settingsPath, "utf8")) : {};
  settings.hooks ??= {};
  let added = 0;
  for (const [event, entries] of Object.entries(wanted)) {
    const current = (settings.hooks[event] ??= []);
    const already = JSON.stringify(current).includes(`${bin} hook`);
    if (!already) {
      current.push(...entries);
      added++;
    }
  }
  if (added) {
    mkdirSync(dirname(settingsPath), { recursive: true });
    if (existsSync(settingsPath)) copyFileSync(settingsPath, `${settingsPath}.bak`);
    writeFileSync(settingsPath, JSON.stringify(settings, null, 2) + "\n");
    console.log(`\nAdded Agent OS hooks for ${added} event(s) to ${settingsPath} (backup: settings.json.bak).`);
  } else {
    console.log("\nClaude Code hooks already in place.");
  }
  console.log("Restart your Claude Code sessions so they pick up the hooks.");
}

// ---------------------------------------------------------------- next
if (ref) {
  console.log(`
Last steps for the phone and PC apps:
  1. GitHub repo > Settings > Secrets and variables > Actions:
       SUPABASE_URL      = https://${ref}.supabase.co
       SUPABASE_ANON_KEY = the anon/publishable key below
  2. Actions > Build apps > Run workflow, then install the new AgentOS.apk.
  3. Supabase dashboard > Authentication: create your one user to sign in with.`);
  run("npx", ["--yes", "supabase", "projects", "api-keys", "--project-ref", ref], { allowFail: true });
}
