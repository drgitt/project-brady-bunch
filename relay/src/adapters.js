// Turns each agent's own hook payload into Agent OS event envelopes.
//
// Envelope: { event_id, type, agent, host, session_id, ts, project?, task?,
//   summary?, message?, tokens?, cost_usd?, alert_kind?, questions?,
//   can_reply?, payload? }
//
// Event types and the status they lead to follow the status doc:
// session.started, turn.started, tool.started, tool.finished,
// attention.needed, turn.finished, turn.failed, session.ended,
// usage.reported.

import { randomUUID } from "node:crypto";
import { basename } from "node:path";

const clip = (s, n = 140) => {
  if (s == null) return undefined;
  const t = String(s).replace(/\s+/g, " ").trim();
  return t.length > n ? t.slice(0, n - 1) + "…" : t;
};

/** One-line description of a tool call, e.g. "Bash: npm test". */
export function describeTool(name, input) {
  if (!name) return "tool";
  const i = input ?? {};
  const detail =
    i.command ?? i.cmd ?? i.file_path ?? i.path ?? i.pattern ?? i.url ?? i.query ?? i.description ?? "";
  return clip(detail ? `${name}: ${Array.isArray(detail) ? detail.join(" ") : detail}` : name, 120);
}

function base(agent, host, sessionId, cwd) {
  return {
    event_id: randomUUID(),
    agent,
    host,
    session_id: String(sessionId ?? "default"),
    ts: new Date().toISOString(),
    ...(cwd ? { project: basename(cwd) } : {}),
  };
}

/**
 * Hooks shaped like Claude Code's (PascalCase hook_event_name, JSON on
 * stdin). Claude Code, Codex hooks, Grok Build and the Antigravity CLI all
 * use this shape or a close variant.
 *
 * Returns { events, wait } where `wait` describes a decision the hook must
 * print back once the owner answers in the app.
 */
export function fromClaudeStyle(agent, host, p) {
  const name = p.hook_event_name ?? p.hookEventName ?? p.event ?? p.eventName;
  const sid = p.session_id ?? p.sessionId ?? p.conversation_id ?? p.conversationId;
  const b = base(agent, host, sid, p.cwd);
  const tool = p.tool_name ?? p.toolName;
  const input = p.tool_input ?? p.toolInput;
  switch (name) {
    case "SessionStart":
      return { events: [{ ...b, type: "session.started", summary: clip(`session started${p.source ? ` (${p.source})` : ""}`) }] };
    case "UserPromptSubmit":
      return { events: [{ ...b, type: "turn.started", task: clip(p.prompt, 120), summary: "new prompt" }] };
    case "PreToolUse":
      if (tool === "AskUserQuestion" && input?.questions) {
        // Claude asking you something. Shown in the app; answered in the
        // terminal until replies through hooks are confirmed for this tool.
        return {
          events: [{
            ...b,
            type: "attention.needed",
            alert_kind: "question",
            can_reply: false,
            message: clip(input.questions.map((q) => q.question).join(" / "), 200),
            questions: input.questions.map((q) => ({
              prompt: q.question,
              header: q.header,
              options: (q.options ?? []).map((o) => (typeof o === "string" ? o : o.label)),
              allow_text: true,
            })),
          }],
        };
      }
      return { events: [{ ...b, type: "tool.started", summary: describeTool(tool, input) }] };
    case "PostToolUse":
      return { events: [{ ...b, type: "tool.finished", summary: `done · ${describeTool(tool, input)}` }] };
    case "PostToolUseFailure":
      return { events: [{ ...b, type: "tool.finished", summary: `failed · ${describeTool(tool, input)}` }] };
    case "PermissionRequest": {
      const ask = `Allow ${describeTool(tool, input)}?`;
      return {
        events: [{
          ...b,
          type: "attention.needed",
          alert_kind: "approval",
          can_reply: true,
          message: ask,
          questions: [{ prompt: ask, header: tool, options: ["Approve", "Deny"] }],
        }],
        wait: { kind: "permission", agent },
      };
    }
    case "PermissionDenied":
      return { events: [{ ...b, type: "tool.finished", summary: `denied · ${describeTool(tool, input)}` }] };
    case "Notification":
      // "Claude needs your permission" duplicates PermissionRequest; idle
      // reminders mean the turn is over and it waits for a new prompt.
      if (/permission/i.test(p.message ?? "")) return { events: [] };
      return {
        events: [{ ...b, type: "attention.needed", alert_kind: "question", can_reply: false, message: clip(p.message, 200) ?? "Waiting for your input" }],
      };
    case "Stop":
      return { events: [{ ...b, type: "turn.finished", summary: "turn finished" }] };
    case "StopFailure":
      return { events: [{ ...b, type: "turn.failed", summary: clip(p.error ?? p.message ?? "stopped with an error") }] };
    case "SubagentStart":
      return { events: [{ ...b, type: "subagent.started", summary: clip(`subagent started${p.agent_type ? `: ${p.agent_type}` : ""}`) }] };
    case "SubagentStop":
      return { events: [{ ...b, type: "subagent.finished", summary: "subagent finished" }] };
    case "PreCompact":
      return { events: [{ ...b, type: "context.compacting", summary: "compacting context" }] };
    case "SessionEnd":
      return { events: [{ ...b, type: "session.ended", summary: clip(`session ended${p.reason ? ` (${p.reason})` : ""}`) }] };
    // Antigravity CLI invocation events (names differ between sources).
    case "PreInvocation":
    case "PostInvocation":
      return { events: [{ ...b, type: name === "PreInvocation" ? "turn.started" : "turn.finished", summary: name === "PreInvocation" ? "working" : "turn finished" }] };
    default:
      return { events: name ? [{ ...b, type: "activity", summary: clip(name) }] : [] };
  }
}

/** Cursor IDE/CLI hooks (camelCase event names, conversation_id). */
export function fromCursor(host, p) {
  const name = p.hook_event_name ?? p.hookEventName;
  const b = base("cursor", host, p.conversation_id ?? p.session_id, p.workspace_roots?.[0]);
  switch (name) {
    case "sessionStart":
      return { events: [{ ...b, type: "session.started", summary: "session started" }] };
    case "beforeSubmitPrompt":
      return { events: [{ ...b, type: "turn.started", task: clip(p.prompt, 120), summary: "new prompt" }] };
    case "preToolUse":
      return { events: [{ ...b, type: "tool.started", summary: describeTool(p.tool_name, p.tool_input) }] };
    case "beforeShellExecution":
      return { events: [{ ...b, type: "tool.started", summary: describeTool("Shell", { command: p.command }) }] };
    case "beforeMCPExecution":
      return { events: [{ ...b, type: "tool.started", summary: describeTool(`MCP ${p.server ?? ""}`.trim(), { description: p.tool_name }) }] };
    case "postToolUse":
    case "afterShellExecution":
    case "afterMCPExecution":
      return { events: [{ ...b, type: "tool.finished", summary: describeTool(p.tool_name ?? "Shell", p.tool_input ?? { command: p.command }) }] };
    case "afterFileEdit":
      return { events: [{ ...b, type: "tool.finished", summary: clip(`edited ${p.file_path ?? "a file"}`) }] };
    case "postToolUseFailure":
      return { events: [{ ...b, type: "tool.finished", summary: `failed · ${describeTool(p.tool_name, p.tool_input)}` }] };
    case "subagentStart":
      return { events: [{ ...b, type: "subagent.started", summary: "subagent started" }] };
    case "subagentStop":
      return { events: [{ ...b, type: "subagent.finished", summary: "subagent finished" }] };
    case "stop":
      return {
        events: [{ ...b, type: p.status === "error" ? "turn.failed" : "turn.finished", summary: p.status === "error" ? "stopped with an error" : "turn finished" }],
      };
    case "sessionEnd":
      return { events: [{ ...b, type: "session.ended", summary: "session ended" }] };
    default:
      return { events: [] };
  }
}

/** Codex `notify` program: one JSON argument per completed turn. */
export function fromCodexNotify(host, p) {
  if (p.type !== "agent-turn-complete") return { events: [] };
  const b = base("codex", host, p["thread-id"] ?? p.thread_id, p.cwd);
  const lastPrompt = Array.isArray(p["input-messages"]) ? p["input-messages"].at(-1) : undefined;
  return {
    events: [{
      ...b,
      type: "turn.finished",
      ...(lastPrompt ? { task: clip(lastPrompt, 120) } : {}),
      summary: clip(p["last-assistant-message"] ?? "turn finished"),
    }],
  };
}

/** Hermes gateway hook handler payloads ({ event, context }). */
export function fromHermes(host, p) {
  const ev = p.event ?? p.type;
  const ctx = p.context ?? p;
  const b = base("hermes", host, ctx.session_id ?? ctx.session ?? "default", ctx.cwd);
  switch (ev) {
    case "session:start":
      return { events: [{ ...b, type: "session.started", summary: "session started" }] };
    case "agent:start":
      return { events: [{ ...b, type: "turn.started", task: clip(ctx.message ?? ctx.prompt, 120), summary: "working" }] };
    case "agent:step":
      return { events: [{ ...b, type: "tool.started", summary: clip(`step ${ctx.iteration ?? ""}${ctx.tool_names?.length ? `: ${ctx.tool_names.join(", ")}` : ""}`) }] };
    case "agent:end":
      return { events: [{ ...b, type: ctx.error ? "turn.failed" : "turn.finished", summary: clip(ctx.error ?? ctx.response ?? "turn finished") }] };
    case "session:end":
      return { events: [{ ...b, type: "session.ended", summary: "session ended" }] };
    default:
      return { events: ev ? [{ ...b, type: "activity", summary: clip(ev) }] : [] };
  }
}

export const AGENTS = ["claude-code", "codex", "cursor", "grok", "antigravity", "hermes"];

/** Dispatch by agent id. */
export function adapt(agent, host, payload) {
  switch (agent) {
    case "cursor":
      return fromCursor(host, payload);
    case "hermes":
      return fromHermes(host, payload);
    case "codex":
      if (payload.type === "agent-turn-complete") return fromCodexNotify(host, payload);
      return fromClaudeStyle("codex", host, payload);
    case "claude-code":
    case "grok":
    case "antigravity":
      return fromClaudeStyle(agent, host, payload);
    default:
      return fromClaudeStyle(agent, host, payload);
  }
}

/**
 * What the hook prints back to the agent after the owner answers a
 * permission request. Claude Code's PermissionRequest hook format; Grok
 * Build reads Claude Code hook files, so it gets the same shape.
 */
export function permissionDecision(agent, answer) {
  const allow = /^(approve|allow|yes)$/i.test(answer ?? "");
  return {
    hookSpecificOutput: {
      hookEventName: "PermissionRequest",
      decision: allow
        ? { behavior: "allow" }
        : { behavior: "deny", message: "Denied from Agent OS" },
    },
  };
}
