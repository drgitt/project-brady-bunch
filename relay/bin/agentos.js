#!/usr/bin/env node
// agentos: the Agent OS relay.
//
//   agentos hook <agent>        called by an agent's hook; JSON payload on stdin
//   agentos notify codex <json> Codex `notify` program (JSON as the last argument)
//   agentos install <agent>     add the hooks to that agent's settings (--print to only show them)
//   agentos test                send a test event and print the result
//   agentos setup <ref|url> <token>  save ~/.agentos/config.json, then test
//
// Exits 0 and quickly in every case except a permission request, where it
// waits (up to AGENTOS_WAIT_SECONDS) for your answer from the app.

import { adapt, AGENTS, permissionDecision } from "../src/adapters.js";
import { ingestUrl, loadConfig, saveConfig, send, waitForAnswer } from "../src/client.js";
import { install, snippet } from "../src/install.js";

async function readStdin() {
  if (process.stdin.isTTY) return "";
  const chunks = [];
  for await (const c of process.stdin) chunks.push(c);
  return Buffer.concat(chunks).toString("utf8");
}

function parse(text) {
  try {
    return text.trim() ? JSON.parse(text) : {};
  } catch {
    return {};
  }
}

async function main(argv) {
  const [cmd, agent, ...rest] = argv;
  const cfg = loadConfig();

  if (cmd === "hook" || cmd === "notify") {
    const payload = cmd === "notify" ? parse(rest.at(-1) ?? "") : parse(await readStdin());
    const { events, wait } = adapt(agent, cfg.host, payload);
    if (!events.length) return;
    const results = await send(cfg, events);
    if (!wait) return;
    const alertId = results?.find((r) => r.alert_id)?.alert_id;
    if (!alertId) return; // offline: let the agent ask in its own window
    const answers = await waitForAnswer(cfg, alertId);
    if (answers) process.stdout.write(JSON.stringify(permissionDecision(agent, answers[0])));
    return;
  }

  if (cmd === "install") {
    if (!AGENTS.includes(agent)) {
      console.error(`Usage: agentos install <${AGENTS.join("|")}>`);
      process.exitCode = 2;
      return;
    }
    if (rest.includes("--print")) {
      console.log(snippet(agent));
      return;
    }
    const { ok, log } = install(agent);
    for (const line of log) console.log(line);
    if (!ok) process.exitCode = 1;
    return;
  }

  if (cmd === "setup") {
    const [target, token] = [agent, rest[0]];
    if (!target || !token) {
      console.error("Usage: agentos setup <project-ref or ingest URL> <INGEST_TOKEN>");
      process.exitCode = 2;
      return;
    }
    const path = saveConfig(cfg.dir, { url: ingestUrl(target), token });
    console.log(`Saved ${path}`);
    return main(["test"]);
  }

  if (cmd === "connector-url") {
    // The URL to paste into a cloud agent's custom connector (e.g. Grok Bot),
    // built from the saved ingest URL and token so they always match.
    if (!cfg.url || !cfg.token) {
      console.error("Run `agentos setup <project-ref> <token>` first.");
      process.exitCode = 1;
      return;
    }
    const name = /^[a-z0-9-]{1,32}$/.test(agent ?? "") ? agent : "grok-bot";
    const base = cfg.url.replace(/\/ingest\/?$/, "/mcp");
    console.log(`${base}?agent=${name}&key=${encodeURIComponent(cfg.token)}`);
    return;
  }

  if (cmd === "test") {
    // A function that hasn't run for a while takes a few seconds to wake.
    cfg.timeoutMs = Math.max(cfg.timeoutMs, 20000);
    const testEvent = {
      event_id: crypto.randomUUID(),
      type: "session.started",
      agent: "relay",
      host: cfg.host,
      session_id: "test",
      ts: new Date().toISOString(),
      summary: "relay test event",
    };
    const results = await send(cfg, [testEvent]);
    if (results) {
      const failed = results.find((r) => r?.error);
      if (failed) {
        console.log(`Reached ${cfg.url}, but the database refused the event: ${failed.error}`);
        console.log("Run Set up Supabase in GitHub Actions, then try `agentos test` again.");
        process.exitCode = 1;
      } else {
        console.log(`OK: ${JSON.stringify(results)}`);
        // Don't leave a test card on the board.
        await send(cfg, [{ ...testEvent, event_id: crypto.randomUUID(), type: "session.removed" }]);
      }
    } else {
      console.log(`Could not reach ${cfg.url || "(AGENTOS_URL not set)"}: ${cfg.lastError ?? "no URL or token saved"}. Event spooled.`);
      process.exitCode = 1;
    }
    return;
  }

  console.log(`agentos: Agent OS relay

  agentos hook <agent>         ${AGENTS.join(", ")}
  agentos notify codex <json>
  agentos install <agent>      [--print]
  agentos test
  agentos connector-url [grok-bot]   URL for a cloud agent's custom connector
  agentos setup <project-ref> <token>

Config: AGENTOS_URL and AGENTOS_TOKEN, or ~/.agentos/config.json {"url","token"}.`);
}

main(process.argv.slice(2)).catch(() => {
  // A relay problem must never break the agent.
  process.exitCode = 0;
});
