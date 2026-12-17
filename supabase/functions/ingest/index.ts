// Agent OS ingest endpoint (Supabase Edge Function, Deno).
//
//   POST /functions/v1/ingest            body: one event envelope or an array
//   GET  /functions/v1/ingest?answer=ID  -> {"answers": [...]} once answered, else {"answers": null}
//
// Both require `Authorization: Bearer <INGEST_TOKEN>`, a long random secret
// shared with the relay on each machine. Deploy with --no-verify-jwt because
// the relay authenticates with that token, not a Supabase user.
//
// Secrets: INGEST_TOKEN (required), FCM_SERVICE_ACCOUNT (optional, the JSON
// of a Firebase service account; enables push to the iPad and the Pixel).

import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const db = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);
const INGEST_TOKEN = Deno.env.get("INGEST_TOKEN") ?? "";

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

function authorized(req: Request): boolean {
  const got = req.headers.get("authorization") ?? "";
  const want = `Bearer ${INGEST_TOKEN}`;
  if (!INGEST_TOKEN || got.length !== want.length) return false;
  let diff = 0;
  for (let i = 0; i < got.length; i++) diff |= got.charCodeAt(i) ^ want.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (req) => {
  if (!authorized(req)) return json({ error: "unauthorized" }, 401);
  const url = new URL(req.url);

  if (req.method === "GET" && url.searchParams.has("answer")) {
    const id = Number(url.searchParams.get("answer"));
    const { data, error } = await db.rpc("take_answer", { p_alert_id: id });
    if (error) return json({ error: error.message }, 500);
    return json({ answers: data?.answers ?? null });
  }

  if (req.method !== "POST") return json({ error: "method not allowed" }, 405);

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return json({ error: "body must be JSON" }, 400);
  }
  const events = Array.isArray(body) ? body : [body];
  if (events.length > 500) return json({ error: "at most 500 events per request" }, 413);

  const results = [];
  for (const e of events) {
    const ev = e as { event_id?: string; type?: string; agent?: string; host?: string; session_id?: string };
    if (ev?.type === "session.removed") {
      // Takes a card off the board, e.g. after a setup check.
      const id = `${ev.agent ?? "unknown"}:${ev.host ?? ""}:${ev.session_id ?? "default"}`;
      const { error } = await db.from("sessions").delete().eq("id", id);
      results.push({ event_id: ev.event_id, ...(error ? { error: error.message } : { removed: id }) });
      continue;
    }
    const { data, error } = await db.rpc("ingest_event", { e });
    if (error) {
      results.push({ event_id: (e as { event_id?: string })?.event_id, error: error.message });
      continue;
    }
    const row = data?.[0] ?? {};
    results.push({ event_id: (e as { event_id?: string }).event_id, ...row });
    if (row.alert_id && row.alert_kind !== null) {
      // Push only for things that need you; finished work respects each
      // device's own setting.
      await notify(row.alert_kind, row.alert_text ?? "", ev.agent ?? "agent", (e as { project?: string }).project ?? "")
        .catch((err) => console.error("push failed", err));
    }
  }
  return json({ results });
});

// ---------------------------------------------------------------- push (FCM)

const NAMES: Record<string, string> = {
  "claude-code": "Claude Code", codex: "Codex", cursor: "Cursor", gemini: "Gemini",
  perplexity: "Perplexity", grok: "Grok", antigravity: "Antigravity", hermes: "Hermes", openclaw: "OpenClaw",
};

async function notify(kind: string, text: string, agent: string, project = "") {
  await notifyNtfy(kind, text, agent, project).catch((err) => console.error("ntfy failed", err));
  const sa = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!sa) return;
  const account = JSON.parse(sa);
  let query = db.from("devices").select("token, platform").in("platform", ["ios", "android"]);
  if (kind === "finished") query = query.eq("notify_finished", true);
  const { data: devices } = await query;
  if (!devices?.length) return;

  const token = await googleAccessToken(account);
  const title = `${NAMES[agent] ?? agent} ${kind === "error" ? "hit an error" : kind === "finished" ? "finished" : "needs you"}`;
  for (const d of devices) {
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
      method: "POST",
      headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
      body: JSON.stringify({
        message: {
          token: d.token,
          notification: { title, body: text.slice(0, 180) },
          android: { priority: "high" },
          apns: { payload: { aps: { sound: "default" } } },
        },
      }),
    });
    if (res.status === 404 || res.status === 400) {
      // Token no longer valid: forget the device.
      await db.from("devices").delete().eq("token", d.token);
    }
  }
}

// ---------------------------------------------------------------- push (ntfy)
// Secrets: NTFY_TOPIC (a long random name: anyone who knows it can read the
// alerts), and optionally NTFY_SERVER (default https://ntfy.sh) and
// NTFY_TOKEN (for a protected topic or your own server).

export function ntfyMessage(kind: string, text: string, agent: string, project: string) {
  const who = NAMES[agent] ?? agent;
  const what = kind === "error" ? "failed" : kind === "finished" ? "finished" : kind === "question" ? "has a question" : "needs your OK";
  return {
    title: `${who} ${what}${project ? ` · ${project}` : ""}`,
    message: text.slice(0, 300) || what,
    priority: kind === "finished" ? 3 : 4,
    tags: [kind === "error" ? "x" : kind === "finished" ? "white_check_mark" : "raising_hand"],
  };
}

async function notifyNtfy(kind: string, text: string, agent: string, project: string) {
  const topic = Deno.env.get("NTFY_TOPIC");
  if (!topic) return;
  const server = (Deno.env.get("NTFY_SERVER") || "https://ntfy.sh").replace(/\/+$/, "");
  const token = Deno.env.get("NTFY_TOKEN");
  const res = await fetch(server, {
    method: "POST",
    headers: { "content-type": "application/json", ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: JSON.stringify({ topic, ...ntfyMessage(kind, text, agent, project) }),
    signal: AbortSignal.timeout(5000),
  });
  if (!res.ok) console.error("ntfy answered", res.status);
}

let cached: { token: string; exp: number } | null = null;

async function googleAccessToken(sa: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.exp - 60 > now) return cached.token;
  const enc = (o: unknown) =>
    btoa(JSON.stringify(o)).replace(/=+$/, "").replace(/\+/g, "-").replace(/\//g, "_");
  const unsigned = `${enc({ alg: "RS256", typ: "JWT" })}.${enc({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  })}`;
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const key = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned)));
  const jwt = `${unsigned}.${btoa(String.fromCharCode(...sig)).replace(/=+$/, "").replace(/\+/g, "-").replace(/\//g, "_")}`;
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: jwt }),
  });
  const out = await res.json();
  cached = { token: out.access_token, exp: now + (out.expires_in ?? 3600) };
  return cached.token;
}
