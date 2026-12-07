// Sends events to the ingest endpoint. Never blocks an agent for long:
// failures go to a local spool that the next call flushes.

import { appendFileSync, existsSync, mkdirSync, readFileSync, renameSync, unlinkSync, writeFileSync } from "node:fs";
import { homedir, hostname } from "node:os";
import { join } from "node:path";

export function loadConfig(env = process.env) {
  const dir = env.AGENTOS_HOME ?? join(homedir(), ".agentos");
  let file = {};
  const path = join(dir, "config.json");
  if (existsSync(path)) {
    try {
      file = JSON.parse(readFileSync(path, "utf8"));
    } catch {
      /* ignore a broken config file; env vars still work */
    }
  }
  return {
    dir,
    url: env.AGENTOS_URL ?? file.url ?? "",
    token: env.AGENTOS_TOKEN ?? file.token ?? "",
    host: env.AGENTOS_HOST ?? file.host ?? hostname(),
    waitSeconds: Number(env.AGENTOS_WAIT_SECONDS ?? file.waitSeconds ?? 600),
    timeoutMs: Number(env.AGENTOS_TIMEOUT_MS ?? file.timeoutMs ?? 2500),
  };
}

/** A Supabase project ref ("abcd1234") or a full URL, as the ingest URL. */
export function ingestUrl(target) {
  if (/^https?:\/\//.test(target)) return target.replace(/\/+$/, "");
  return `https://${target}.supabase.co/functions/v1/ingest`;
}

/** Writes config.json, keeping any other settings already in it. */
export function saveConfig(dir, values) {
  mkdirSync(dir, { recursive: true });
  const path = join(dir, "config.json");
  let old = {};
  try {
    old = JSON.parse(readFileSync(path, "utf8"));
  } catch {
    /* new file */
  }
  writeFileSync(path, JSON.stringify({ ...old, ...values }, null, 2) + "\n", { mode: 0o600 });
  return path;
}

async function post(cfg, events) {
  const res = await fetch(cfg.url, {
    method: "POST",
    headers: { authorization: `Bearer ${cfg.token}`, "content-type": "application/json" },
    body: JSON.stringify(events),
    signal: AbortSignal.timeout(cfg.timeoutMs),
  });
  if (!res.ok) {
    const err = new Error(`ingest returned HTTP ${res.status}`);
    err.status = res.status;
    throw err;
  }
  return (await res.json()).results ?? [];
}

function spoolPath(cfg) {
  return join(cfg.dir, "spool.jsonl");
}

function spool(cfg, events) {
  mkdirSync(cfg.dir, { recursive: true });
  appendFileSync(spoolPath(cfg), events.map((e) => JSON.stringify(e)).join("\n") + "\n");
}

function takeSpool(cfg) {
  const p = spoolPath(cfg);
  if (!existsSync(p)) return [];
  const claimed = `${p}.${process.pid}`;
  try {
    renameSync(p, claimed);
  } catch {
    return []; // another hook got it first
  }
  const lines = readFileSync(claimed, "utf8").split("\n").filter(Boolean);
  unlinkSync(claimed);
  return lines.flatMap((l) => {
    try {
      return [JSON.parse(l)];
    } catch {
      return [];
    }
  });
}

/**
 * Sends events (plus anything spooled earlier). Returns the per-event
 * results, or null when the endpoint could not be reached.
 */
export async function send(cfg, events) {
  if (!cfg.url || !cfg.token) {
    spool(cfg, events);
    return null;
  }
  const backlog = takeSpool(cfg);
  const all = [...backlog, ...events];
  if (!all.length) return [];
  try {
    const results = await post(cfg, all);
    return results.slice(backlog.length);
  } catch (err) {
    cfg.lastError = describeError(err, cfg);
    spool(cfg, all);
    return null;
  }
}

/** Turns a failed POST into a sentence the owner can act on. */
export function describeError(err, cfg) {
  if (err?.status === 401) return "HTTP 401: the token doesn't match the INGEST_TOKEN secret in GitHub";
  if (err?.status === 404) return "HTTP 404: the ingest function isn't deployed yet (run Set up Supabase)";
  if (err?.status) return `HTTP ${err.status} from the ingest function`;
  if (err?.name === "TimeoutError" || err?.name === "AbortError") {
    return `no answer within ${Math.round(cfg.timeoutMs / 1000)}s`;
  }
  const code = err?.cause?.code ?? err?.cause?.message ?? err?.message;
  return `network error (${code ?? "unknown"})`;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/**
 * Waits for the owner's answer to an alert. Returns the answers array, or
 * null on timeout (the agent then falls back to asking in its own window).
 */
export async function waitForAnswer(cfg, alertId, { pollMs = 1000, now = Date.now } = {}) {
  const deadline = now() + cfg.waitSeconds * 1000;
  const url = `${cfg.url}${cfg.url.includes("?") ? "&" : "?"}answer=${encodeURIComponent(alertId)}`;
  while (now() < deadline) {
    try {
      const res = await fetch(url, {
        headers: { authorization: `Bearer ${cfg.token}` },
        signal: AbortSignal.timeout(cfg.timeoutMs),
      });
      if (res.ok) {
        const { answers } = await res.json();
        if (Array.isArray(answers)) return answers;
      }
    } catch {
      /* keep trying until the deadline */
    }
    await sleep(pollMs);
  }
  return null;
}
