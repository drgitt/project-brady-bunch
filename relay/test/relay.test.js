import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { mkdtempSync, readFileSync, existsSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { adapt, describeTool, permissionDecision } from "../src/adapters.js";

const BIN = fileURLToPath(new URL("../bin/agentos.js", import.meta.url));

test("Claude Code hook events map to the status model", () => {
  const p = { session_id: "s1", cwd: "/home/me/agent-os" };
  const ev = (name, extra = {}) => adapt("claude-code", "pc", { ...p, hook_event_name: name, ...extra }).events[0];
  assert.equal(ev("SessionStart").type, "session.started");
  assert.equal(ev("SessionStart").project, "agent-os");
  const turn = ev("UserPromptSubmit", { prompt: "Write the websocket bus" });
  assert.equal(turn.type, "turn.started");
  assert.equal(turn.task, "Write the websocket bus");
  assert.equal(ev("PreToolUse", { tool_name: "Bash", tool_input: { command: "npm test" } }).summary, "Bash: npm test");
  assert.equal(ev("Stop").type, "turn.finished");
  assert.equal(ev("SessionEnd").type, "session.ended");
  assert.equal(ev("PreToolUse").session_id, "s1");
});

test("a permission request becomes an approval the hook waits on", () => {
  const out = adapt("claude-code", "pc", {
    hook_event_name: "PermissionRequest",
    session_id: "s1",
    tool_name: "Bash",
    tool_input: { command: "git push" },
  });
  assert.equal(out.events[0].type, "attention.needed");
  assert.equal(out.events[0].alert_kind, "approval");
  assert.equal(out.events[0].can_reply, true);
  assert.deepEqual(out.events[0].questions[0].options, ["Approve", "Deny"]);
  assert.equal(out.events[0].message, "Allow Bash: git push?");
  assert.ok(out.wait);
});

test("AskUserQuestion is shown in the app but answered in the terminal", () => {
  const out = adapt("claude-code", "pc", {
    hook_event_name: "PreToolUse",
    session_id: "s1",
    tool_name: "AskUserQuestion",
    tool_input: { questions: [{ question: "Which database?", header: "DB", options: [{ label: "Postgres" }, { label: "SQLite" }] }] },
  });
  const e = out.events[0];
  assert.equal(e.alert_kind, "question");
  assert.equal(e.can_reply, false);
  assert.deepEqual(e.questions[0].options, ["Postgres", "SQLite"]);
  assert.equal(out.wait, undefined);
});

test("permission notifications are not duplicated", () => {
  const out = adapt("claude-code", "pc", { hook_event_name: "Notification", message: "Claude needs your permission to use Bash" });
  assert.equal(out.events.length, 0);
});

test("Cursor, Codex notify and Hermes payloads", () => {
  const c = adapt("cursor", "pc", { hook_event_name: "beforeShellExecution", conversation_id: "c1", command: "pnpm build" }).events[0];
  assert.equal(c.session_id, "c1");
  assert.equal(c.summary, "Shell: pnpm build");
  assert.equal(adapt("cursor", "pc", { hook_event_name: "stop", status: "error" }).events[0].type, "turn.failed");

  const x = adapt("codex", "pc", {
    type: "agent-turn-complete",
    "thread-id": "t1",
    "input-messages": ["migrate invoices"],
    "last-assistant-message": "Migration written",
  }).events[0];
  assert.equal(x.type, "turn.finished");
  assert.equal(x.session_id, "t1");
  assert.equal(x.task, "migrate invoices");

  const h = adapt("hermes", "pc", { event: "agent:step", context: { session_id: "h1", iteration: 3, tool_names: ["web_search"] } }).events[0];
  assert.equal(h.type, "tool.started");
  assert.equal(h.summary, "step 3: web_search");
});

test("decisions printed back to the agent", () => {
  assert.equal(permissionDecision("claude-code", "Approve").hookSpecificOutput.decision.behavior, "allow");
  assert.equal(permissionDecision("claude-code", "Deny").hookSpecificOutput.decision.behavior, "deny");
  assert.equal(describeTool("Read", { file_path: "/a/b.ts" }), "Read: /a/b.ts");
});

function run(args, stdin, env) {
  return new Promise((resolve) => {
    const child = spawn(process.execPath, [BIN, ...args], { env: { ...process.env, ...env } });
    let out = "";
    child.stdout.on("data", (d) => (out += d));
    child.on("close", (code) => resolve({ code, out }));
    child.stdin.end(stdin);
  });
}

test("end to end: hook waits for the answer from the app and returns the decision", async () => {
  const received = [];
  let polls = 0;
  const server = createServer(async (req, res) => {
    assert.equal(req.headers.authorization, "Bearer secret");
    if (req.method === "POST") {
      let body = "";
      for await (const c of req) body += c;
      received.push(...JSON.parse(body));
      res.end(JSON.stringify({ results: [{ alert_id: 42, alert_kind: "approval" }] }));
    } else {
      assert.match(req.url, /answer=42/);
      polls++;
      // Answer arrives on the third poll.
      res.end(JSON.stringify({ answers: polls >= 3 ? ["Approve"] : null }));
    }
  });
  await new Promise((r) => server.listen(0, r));
  const url = `http://127.0.0.1:${server.address().port}/ingest`;
  const home = mkdtempSync(join(tmpdir(), "agentos-"));
  const { code, out } = await run(
    ["hook", "claude-code"],
    JSON.stringify({ hook_event_name: "PermissionRequest", session_id: "s1", tool_name: "Bash", tool_input: { command: "git push" } }),
    { AGENTOS_URL: url, AGENTOS_TOKEN: "secret", AGENTOS_HOME: home, AGENTOS_WAIT_SECONDS: "10" },
  );
  server.close();
  assert.equal(code, 0);
  assert.equal(received[0].type, "attention.needed");
  assert.equal(JSON.parse(out).hookSpecificOutput.decision.behavior, "allow");
  assert.ok(polls >= 3);
});

test("offline: events are spooled, nothing is printed, and the agent is not blocked", async () => {
  const home = mkdtempSync(join(tmpdir(), "agentos-"));
  const started = Date.now();
  const { code, out } = await run(
    ["hook", "claude-code"],
    JSON.stringify({ hook_event_name: "PermissionRequest", session_id: "s1", tool_name: "Bash" }),
    { AGENTOS_URL: "http://127.0.0.1:9/ingest", AGENTOS_TOKEN: "secret", AGENTOS_HOME: home, AGENTOS_TIMEOUT_MS: "500" },
  );
  assert.equal(code, 0);
  assert.equal(out, "");
  assert.ok(Date.now() - started < 5000);
  const spool = join(home, "spool.jsonl");
  assert.ok(existsSync(spool));
  assert.equal(JSON.parse(readFileSync(spool, "utf8").trim()).type, "attention.needed");
});

test("garbage on stdin never fails the hook", async () => {
  const home = mkdtempSync(join(tmpdir(), "agentos-"));
  const { code, out } = await run(["hook", "claude-code"], "not json", { AGENTOS_HOME: home, AGENTOS_URL: "", AGENTOS_TOKEN: "" });
  assert.equal(code, 0);
  assert.equal(out, "");
});

test("setup saves the config from a project ref and runs the test", async () => {
  const home = mkdtempSync(join(tmpdir(), "agentos-"));
  const { code, out } = await run(["setup", "abcd1234", "tok"], "", { AGENTOS_HOME: home, AGENTOS_TIMEOUT_MS: "300", AGENTOS_URL: "http://127.0.0.1:9/ingest" });
  assert.equal(code, 1);
  const cfg = JSON.parse(readFileSync(join(home, "config.json"), "utf8"));
  assert.equal(cfg.url, "https://abcd1234.supabase.co/functions/v1/ingest");
  assert.equal(cfg.token, "tok");
  assert.match(out, /Saved/);
  assert.match(out, /Could not reach .*: network error/);
});

async function withServer(handler, fn) {
  const server = createServer(handler);
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  try {
    return await fn(`http://127.0.0.1:${server.address().port}/ingest`);
  } finally {
    server.close();
  }
}

test("test explains a wrong token", async () => {
  await withServer((req, res) => { res.statusCode = 401; res.end("{}"); }, async (url) => {
    const home = mkdtempSync(join(tmpdir(), "agentos-"));
    const { code, out } = await run(["test"], "", { AGENTOS_HOME: home, AGENTOS_URL: url, AGENTOS_TOKEN: "bad" });
    assert.equal(code, 1);
    assert.match(out, /token doesn't match the INGEST_TOKEN/);
  });
});

test("test reports a database refusal", async () => {
  await withServer((req, res) => res.end(JSON.stringify({ results: [{ error: "permission denied for function ingest_event" }] })), async (url) => {
    const home = mkdtempSync(join(tmpdir(), "agentos-"));
    const { code, out } = await run(["test"], "", { AGENTOS_HOME: home, AGENTOS_URL: url, AGENTOS_TOKEN: "t" });
    assert.equal(code, 1);
    assert.match(out, /database refused the event: permission denied/);
  });
});


test("install merges Claude Code hooks, keeps settings, backs up, and is idempotent", async () => {
  const { install } = await import("../src/install.js");
  const { writeFileSync, mkdirSync, readdirSync } = await import("node:fs");
  const home = mkdtempSync(join(tmpdir(), "agentos-home-"));
  mkdirSync(join(home, ".claude"));
  const path = join(home, ".claude", "settings.json");
  writeFileSync(path, JSON.stringify({
    model: "opus",
    hooks: { Stop: [{ matcher: "*", hooks: [{ type: "command", command: "say done" }] }] },
  }));
  const env = {};
  const first = install("claude-code", { home, env, now: new Date("2026-12-07T06:30:00Z") });
  assert.equal(first.ok, true);
  const cfg = JSON.parse(readFileSync(path, "utf8"));
  assert.equal(cfg.model, "opus");
  assert.equal(cfg.hooks.Stop.length, 2);
  assert.equal(cfg.hooks.Stop[0].hooks[0].command, "say done");
  assert.equal(cfg.hooks.PermissionRequest[0].hooks[0].timeout, 600);
  assert.ok(readdirSync(join(home, ".claude")).some((f) => f.startsWith("settings.json.agentos-backup-")));
  const second = install("claude-code", { home, env });
  assert.match(second.log.join("\n"), /Already set up/);
  assert.equal(JSON.parse(readFileSync(path, "utf8")).hooks.Stop.length, 2);
});

test("install leaves invalid JSON alone", async () => {
  const { install } = await import("../src/install.js");
  const { writeFileSync, mkdirSync } = await import("node:fs");
  const home = mkdtempSync(join(tmpdir(), "agentos-home-"));
  mkdirSync(join(home, ".cursor"));
  writeFileSync(join(home, ".cursor", "hooks.json"), "{ // comment\n}");
  const r = install("cursor", { home, env: {} });
  assert.equal(r.ok, false);
  assert.equal(readFileSync(join(home, ".cursor", "hooks.json"), "utf8"), "{ // comment\n}");
});

test("install sets Codex notify, uses agentos.cmd on Windows, and keeps another notify", async () => {
  const { install, mergeCodexToml } = await import("../src/install.js");
  const { writeFileSync, mkdirSync } = await import("node:fs");
  const home = mkdtempSync(join(tmpdir(), "agentos-home-"));
  mkdirSync(join(home, ".codex"));
  writeFileSync(join(home, ".codex", "config.toml"), 'model = "gpt-5"\n\n[mcp_servers.x]\ncommand = "x"\n');
  assert.equal(install("codex", { home, env: {}, platform: "win32" }).ok, true);
  const toml = readFileSync(join(home, ".codex", "config.toml"), "utf8");
  assert.match(toml, /^notify = \["agentos.cmd", "notify", "codex"\]\n/);
  assert.match(toml, /model = "gpt-5"/);
  assert.ok(existsSync(join(home, ".codex", "hooks.json")));
  assert.equal(install("codex", { home, env: {}, platform: "win32" }).log.filter((l) => /Already/.test(l)).length, 2);
  const other = mergeCodexToml('notify = ["terminal-notifier"]\n', "agentos");
  assert.match(other.conflict, /terminal-notifier/);
});

test("install copies the Hermes hook and merges Cursor", async () => {
  const { install } = await import("../src/install.js");
  const home = mkdtempSync(join(tmpdir(), "agentos-home-"));
  assert.equal(install("hermes", { home, env: {} }).ok, true);
  assert.ok(existsSync(join(home, ".hermes", "hooks", "agentos", "HOOK.yaml")));
  install("cursor", { home, env: {} });
  install("cursor", { home, env: {} });
  const c = JSON.parse(readFileSync(join(home, ".cursor", "hooks.json"), "utf8"));
  assert.equal(c.version, 1);
  assert.equal(c.hooks.stop.length, 1);
});

test("install --print still prints the snippet", async () => {
  const { code, out } = await run(["install", "grok", "--print"], "", {});
  assert.equal(code, 0);
  assert.match(out, /agentos hook grok/);
});

test("connector-url builds the MCP URL with an encoded key", async () => {
  const home = mkdtempSync(join(tmpdir(), "agentos-"));
  const { code, out } = await run(["connector-url"], "", {
    AGENTOS_HOME: home, AGENTOS_URL: "https://abcd1234.supabase.co/functions/v1/ingest", AGENTOS_TOKEN: "a+b/c=",
  });
  assert.equal(code, 0);
  assert.equal(out.trim(), "https://abcd1234.supabase.co/functions/v1/mcp?agent=grok-bot&key=a%2Bb%2Fc%3D");
});
