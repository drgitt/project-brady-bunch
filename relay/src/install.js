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
