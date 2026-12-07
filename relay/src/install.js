// Hook config to paste into each agent. Event lists follow the status doc;
// formats marked "check" were not confirmed on the vendor's docs.

const claudeStyle = (agent, events, waitEvents = []) => {
  const hooks = {};
  for (const e of events) {
    const entry = { type: "command", command: `agentos hook ${agent}` };
    if (waitEvents.includes(e)) entry.timeout = 600;
    hooks[e] = [{ matcher: "*", hooks: [entry] }];
  }
  return JSON.stringify({ hooks }, null, 2);
};

const CLAUDE_EVENTS = [
  "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest",
  "Notification", "Stop", "SubagentStop", "SessionEnd",
];

export function snippet(agent) {
  switch (agent) {
    case "claude-code":
      return `Merge into ~/.claude/settings.json (or run /hooks in Claude Code):

${claudeStyle("claude-code", CLAUDE_EVENTS, ["PermissionRequest"])}

PermissionRequest waits up to 10 minutes for your answer in Agent OS, then
falls back to the normal prompt in the terminal.`;

    case "codex":
      return `1) In ~/.codex/config.toml (turn-complete events, confirmed):

notify = ["agentos", "notify", "codex"]

2) Optional, for live tool activity (check the Codex hooks page for the
   exact event list): ~/.codex/hooks.json

${claudeStyle("codex", ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop"])}`;

    case "cursor":
      return `Save as ~/.cursor/hooks.json:

${JSON.stringify({
  version: 1,
  hooks: Object.fromEntries(
    ["sessionStart", "beforeSubmitPrompt", "preToolUse", "postToolUse", "postToolUseFailure",
      "afterFileEdit", "subagentStart", "subagentStop", "stop", "sessionEnd"]
      .map((e) => [e, [{ command: "agentos hook cursor" }]]),
  ),
}, null, 2)}`;

    case "grok":
      return `Save as ~/.grok/hooks/agentos.json (Grok Build also reads Claude Code
hook files; check the Grok Build hooks page for the file shape):

${claudeStyle("grok", ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest",
  "Notification", "Stop", "StopFailure", "SessionEnd"], ["PermissionRequest"])}`;

    case "antigravity":
      return `Add to ~/.gemini/config/hooks.json (event names come from third-party
docs; check them against your agy version):

${claudeStyle("antigravity", ["PreToolUse", "PostToolUse", "Stop", "PreInvocation", "PostInvocation"])}`;

    case "hermes":
      return `Copy relay/hermes/agentos into ~/.hermes/hooks/agentos/ (HOOK.yaml and
handler.py). It forwards session and agent events to "agentos hook hermes".`;

    default:
      return "";
  }
}

// ---------------------------------------------------------------------------
// `agentos install <agent>` writes the settings itself. It keeps everything
// already in the file, backs the file up before changing it, and is safe to
// run again (an existing Agent OS entry is updated, not duplicated).

import { copyFileSync, cpSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const GROK_EVENTS = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest",
  "Notification", "Stop", "StopFailure", "SessionEnd"];
const CODEX_EVENTS = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop"];
const ANTIGRAVITY_EVENTS = ["PreToolUse", "PostToolUse", "Stop", "PreInvocation", "PostInvocation"];
const CURSOR_EVENTS = ["sessionStart", "beforeSubmitPrompt", "preToolUse", "postToolUse", "postToolUseFailure",
  "afterFileEdit", "subagentStart", "subagentStop", "stop", "sessionEnd"];

const ours = (command, agent) =>
  typeof command === "string" && new RegExp(`\\bagentos(\\.cmd)?\\s+hook\\s+${agent}\\b`).test(command);

/** Adds "agentos hook <agent>" to each event of a Claude-style hooks object. */
export function mergeClaudeStyle(obj, agent, events, waitEvents = []) {
  const out = structuredClone(obj ?? {});
  if (typeof out.hooks !== "object" || out.hooks === null || Array.isArray(out.hooks)) out.hooks = {};
  for (const e of events) {
    const groups = Array.isArray(out.hooks[e]) ? out.hooks[e] : [];
    const want = { type: "command", command: `agentos hook ${agent}` };
    if (waitEvents.includes(e)) want.timeout = 600;
    let found = false;
    for (const g of groups) {
      if (!Array.isArray(g?.hooks)) continue;
      g.hooks = g.hooks.map((h) => {
        if (!ours(h?.command, agent)) return h;
        found = true;
        return { ...h, ...want };
      });
    }
    if (!found) groups.push({ matcher: "*", hooks: [want] });
    out.hooks[e] = groups;
  }
  return out;
}

/** Cursor's hooks.json: { version: 1, hooks: { event: [{ command }] } }. */
export function mergeCursor(obj) {
  const out = structuredClone(obj ?? {});
  out.version ??= 1;
  if (typeof out.hooks !== "object" || out.hooks === null || Array.isArray(out.hooks)) out.hooks = {};
  for (const e of CURSOR_EVENTS) {
    const list = Array.isArray(out.hooks[e]) ? out.hooks[e] : [];
    if (!list.some((h) => ours(h?.command, "cursor"))) list.push({ command: "agentos hook cursor" });
    out.hooks[e] = list;
  }
  return out;
}

/** Sets Codex's top-level `notify`, unless it already runs another program. */
export function mergeCodexToml(text, program) {
  const want = `notify = ["${program}", "notify", "codex"]`;
  const lines = text.split(/\r?\n/);
  const firstTable = lines.findIndex((l) => /^\s*\[/.test(l));
  const top = firstTable === -1 ? lines.length : firstTable;
  const i = lines.slice(0, top).findIndex((l) => /^\s*notify\s*=/.test(l));
  if (i === -1) {
    const rest = text.length ? (text.startsWith("\n") ? text : `\n${text}`) : "\n";
    return { text: `${want}\n${rest}`, conflict: null };
  }
  if (/agentos(\.cmd)?"/.test(lines[i])) {
    lines[i] = want;
    return { text: lines.join("\n"), conflict: null };
  }
  return { text, conflict: lines[i].trim() };
}

function stamp(now) {
  return now.toISOString().replace(/[-:]/g, "").replace(/\..*/, "");
}

/** Writes `next` to `path` if it differs, backing up the old file first. */
function writeIfChanged(path, next, now, log) {
  const old = existsSync(path) ? readFileSync(path, "utf8") : null;
  if (old === next) {
    log.push(`Already set up: ${path}`);
    return;
  }
  mkdirSync(dirname(path), { recursive: true });
  if (old !== null) {
    const backup = `${path}.agentos-backup-${stamp(now)}`;
    copyFileSync(path, backup);
    log.push(`Backed up ${path} to ${backup}`);
  }
  writeFileSync(path, next);
  log.push(`${old === null ? "Created" : "Updated"} ${path}`);
}

function editJson(path, merge, now, log) {
  let obj = {};
  if (existsSync(path)) {
    const raw = readFileSync(path, "utf8");
    if (raw.trim()) {
      try {
        obj = JSON.parse(raw);
      } catch {
        log.push(`Left ${path} alone: it isn't valid JSON (comments?). Paste the settings from \`agentos install <agent> --print\` by hand.`);
        return false;
      }
    }
  }
  writeIfChanged(path, JSON.stringify(merge(obj), null, 2) + "\n", now, log);
  return true;
}

/**
 * Installs the hooks for one agent. Returns lines to print and ok=false when
 * something needs doing by hand.
 */
export function install(agent, { env = process.env, home = homedir(), platform = process.platform, now = new Date() } = {}) {
  const log = [];
  let ok = true;
  const claudeDir = env.CLAUDE_CONFIG_DIR || join(home, ".claude");
  const codexDir = env.CODEX_HOME || join(home, ".codex");
  switch (agent) {
    case "claude-code":
      ok = editJson(join(claudeDir, "settings.json"),
        (o) => mergeClaudeStyle(o, "claude-code", CLAUDE_EVENTS, ["PermissionRequest"]), now, log);
      break;
    case "codex": {
      const path = join(codexDir, "config.toml");
      const old = existsSync(path) ? readFileSync(path, "utf8") : "";
      // Codex runs `notify` directly, without a shell, so Windows needs the .cmd shim.
      const { text, conflict } = mergeCodexToml(old, platform === "win32" ? "agentos.cmd" : "agentos");
      if (conflict) {
        ok = false;
        log.push(`Left ${path} alone: it already has \`${conflict}\`. Codex allows one notify program; replace it with notify = ["agentos", "notify", "codex"] if you want Agent OS instead.`);
      } else {
        writeIfChanged(path, text, now, log);
      }
      ok = editJson(join(codexDir, "hooks.json"), (o) => mergeClaudeStyle(o, "codex", CODEX_EVENTS), now, log) && ok;
      break;
    }
    case "cursor":
      ok = editJson(join(home, ".cursor", "hooks.json"), mergeCursor, now, log);
      break;
    case "grok":
      ok = editJson(join(home, ".grok", "hooks", "agentos.json"),
        (o) => mergeClaudeStyle(o, "grok", GROK_EVENTS, ["PermissionRequest"]), now, log);
      break;
    case "antigravity":
      ok = editJson(join(home, ".gemini", "config", "hooks.json"),
        (o) => mergeClaudeStyle(o, "antigravity", ANTIGRAVITY_EVENTS), now, log);
      break;
    case "hermes": {
      const src = fileURLToPath(new URL("../hermes/agentos", import.meta.url));
      const dest = join(home, ".hermes", "hooks", "agentos");
      mkdirSync(dest, { recursive: true });
      cpSync(src, dest, { recursive: true, force: true });
      log.push(`Copied the Hermes hook to ${dest}`);
      break;
    }
    default:
      return { ok: false, log: [`Unknown agent: ${agent}`] };
  }
  if (ok) log.push(`Done. Restart ${agent} so it picks up the change.`);
  return { ok, log };
}
