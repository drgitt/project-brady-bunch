// Agent OS MCP server: lets cloud agents that can add a remote MCP server
// (Grok Bot, and Muse if it builds its own MCP client) report their own
// progress and ask you questions in Agent OS.
//
// Minimal MCP over Streamable HTTP: JSON-RPC requests by POST, JSON replies,
// no server-sent events. Kept free of imports so it can be tested alone.

export type Rpc = (fn: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: { message: string } | null }>;

export interface Deps {
  rpc: Rpc;
  token: string;
  sleep?: (ms: number) => Promise<void>;
  now?: () => Date;
}

const PROTOCOL = "2025-06-18";
const SERVER = { name: "agent-os", version: "0.1.0" };

const INSTRUCTIONS =
  "Agent OS is your owner's live dashboard of every agent they run. " +
  "Call report_progress when you start a task, at each major step, and when you finish or fail. " +
  "Call ask_user instead of guessing when you need a decision from your owner; " +
  "if it says there is no answer yet, carry on with other work and call get_answer later. " +
  "Always pass the same `bot` name so your updates land on one card.";

const TOOLS = [
  {
    name: "report_progress",
    description:
      "Show what you are doing on your owner's Agent OS dashboard. Call it when a task starts, at each major step, and when it is done or failed.",
    inputSchema: {
      type: "object",
      properties: {
        bot: { type: "string", description: "Your name, the same on every call (for example the Bot's name)." },
        task: { type: "string", description: "The task you are working on, in a few words." },
        status: { type: "string", enum: ["started", "working", "done", "failed"] },
        summary: { type: "string", description: "One line on what just happened or what failed." },
        progress: { type: "integer", minimum: 0, maximum: 100, description: "Rough percent complete, if you know it." },
      },
      required: ["bot", "status", "summary"],
    },
  },
  {
    name: "ask_user",
    description:
      "Ask your owner a question on their Agent OS dashboard and wait briefly for the answer. Returns the answer, or a question_id to check later with get_answer.",
    inputSchema: {
      type: "object",
      properties: {
        bot: { type: "string", description: "Your name, the same as in report_progress." },
        question: { type: "string" },
        options: { type: "array", items: { type: "string" }, description: "Choices to offer, if any (at most 9)." },
        allow_text: { type: "boolean", description: "Let your owner type their own answer. Defaults to true when there are no options." },
        wait_seconds: { type: "integer", minimum: 0, maximum: 50, description: "How long to wait for an answer now. Default 45." },
      },
      required: ["bot", "question"],
    },
  },
  {
    name: "get_answer",
    description: "Check whether your owner has answered a question you asked with ask_user.",
    inputSchema: {
      type: "object",
      properties: {
        bot: { type: "string" },
        question_id: { type: "integer" },
      },
      required: ["bot", "question_id"],
    },
  },
];

function json(body: unknown, status = 200) {
  return new Response(body === null ? null : JSON.stringify(body), {
    status,
    headers: body === null ? {} : { "content-type": "application/json" },
  });
}

function same(got: string, want: string): boolean {
  if (!want || got.length !== want.length) return false;
  let diff = 0;
  for (let i = 0; i < got.length; i++) diff |= got.charCodeAt(i) ^ want.charCodeAt(i);
  return diff === 0;
}

/**
 * The token as a Bearer header, or as `?key=` in the URL for apps (like
 * Grok's custom connectors) that only take a URL and otherwise fall back to
 * an OAuth sign-in this server doesn't offer.
 */
function authorized(req: Request, token: string): boolean {
  if (!token) return false;
  const key = new URL(req.url).searchParams.get("key");
  // A "+" typed into a URL arrives as a space; accept either.
  if (key !== null) return same(key, token) || same(key.replaceAll(" ", "+"), token);
  return same(req.headers.get("authorization") ?? "", `Bearer ${token}`);
}

/** `?agent=grok-bot` in the server URL names the kind of agent on the card. */
function agentFrom(url: URL): string {
  const a = (url.searchParams.get("agent") ?? "cloud-agent").toLowerCase();
  return /^[a-z0-9-]{1,32}$/.test(a) ? a : "cloud-agent";
}

function sessionFor(bot: unknown): string {
  const s = String(bot ?? "").trim().slice(0, 80);
  return s || "default";
}

class ToolError extends Error {}

export function makeHandler(deps: Deps) {
  const sleep = deps.sleep ?? ((ms) => new Promise((r) => setTimeout(r, ms)));
  const now = deps.now ?? (() => new Date());

  async function ingest(agent: string, bot: unknown, e: Record<string, unknown>) {
    const envelope = {
      event_id: crypto.randomUUID(),
      agent,
      host: "cloud",
      session_id: sessionFor(bot),
      project: sessionFor(bot),
      ts: now().toISOString(),
      ...e,
    };
    const { data, error } = await deps.rpc("ingest_event", { e: envelope });
    if (error) throw new ToolError(`Agent OS could not record that: ${error.message}`);
    return (Array.isArray(data) ? data[0] : data) as { alert_id?: number } | undefined;
  }

  async function takeAnswer(id: number): Promise<string[] | null> {
    const { data, error } = await deps.rpc("take_answer", { p_alert_id: id });
    if (error) throw new ToolError(`Agent OS could not check the answer: ${error.message}`);
    const answers = (data as { answers?: unknown } | null)?.answers;
    return Array.isArray(answers) ? answers.map(String) : null;
  }

  function answered(answers: string[]) {
    return `Your owner answered: ${answers.join(" / ")}`;
  }

  async function call(agent: string, name: string, args: Record<string, unknown>): Promise<string> {
    switch (name) {
      case "report_progress": {
        const type = { started: "turn.started", working: "tool.started", done: "turn.finished", failed: "turn.failed" }[
          String(args.status)
        ];
        if (!type) throw new ToolError("status must be started, working, done or failed");
        const summary = String(args.summary ?? "").slice(0, 300);
        const progress = Number.isInteger(args.progress) ? Math.max(0, Math.min(100, args.progress as number)) : undefined;
        await ingest(agent, args.bot, {
          type,
          summary,
          message: type === "turn.failed" ? summary : undefined,
          task: args.task ? String(args.task).slice(0, 200) : undefined,
          progress: type === "turn.finished" ? 100 : progress,
        });
        return "Shown on Agent OS.";
      }
      case "ask_user": {
        const question = String(args.question ?? "").trim().slice(0, 500);
        if (!question) throw new ToolError("question is required");
        const options = Array.isArray(args.options) ? args.options.map(String).filter(Boolean).slice(0, 9) : [];
        const allowText = typeof args.allow_text === "boolean" ? args.allow_text : options.length === 0;
        const row = await ingest(agent, args.bot, {
          type: "attention.needed",
          alert_kind: "question",
          can_reply: true,
          message: question,
          summary: `asked: ${question}`.slice(0, 300),
          questions: [{ prompt: question, options, allow_text: allowText || options.length === 0 }],
        });
        const id = row?.alert_id;
        if (!id) throw new ToolError("Agent OS did not open the question");
        const wait = Math.max(0, Math.min(50, Number.isInteger(args.wait_seconds) ? (args.wait_seconds as number) : 45));
        for (let waited = 0; waited < wait; waited += 3) {
          await sleep(3000);
          const answers = await takeAnswer(id);
          if (answers) {
            await ingest(agent, args.bot, { type: "tool.started", summary: `got an answer: ${answers.join(" / ")}`.slice(0, 300) });
            return answered(answers);
          }
        }
        return `No answer yet (question_id ${id}). Carry on with anything that does not depend on it, and call get_answer with question_id ${id} later.`;
      }
      case "get_answer": {
        const id = Number(args.question_id);
        if (!Number.isInteger(id)) throw new ToolError("question_id must be a number");
        const answers = await takeAnswer(id);
        if (!answers) return `No answer yet for question ${id}. Check again later.`;
        await ingest(agent, args.bot, { type: "tool.started", summary: `got an answer: ${answers.join(" / ")}`.slice(0, 300) });
        return answered(answers);
      }
      default:
        throw new ToolError(`Unknown tool ${name}`);
    }
  }

  async function one(agent: string, msg: Record<string, unknown>): Promise<unknown | null> {
    const id = msg.id;
    const method = String(msg.method ?? "");
    const ok = (result: unknown) => ({ jsonrpc: "2.0", id, result });
    const fail = (code: number, message: string) => ({ jsonrpc: "2.0", id, error: { code, message } });
    if (id === undefined || id === null) return null; // notification: nothing to send back
    switch (method) {
      case "initialize": {
        const asked = (msg.params as { protocolVersion?: string } | undefined)?.protocolVersion;
        return ok({
          protocolVersion: asked ?? PROTOCOL,
          capabilities: { tools: { listChanged: false } },
          serverInfo: SERVER,
          instructions: INSTRUCTIONS,
        });
      }
      case "ping":
        return ok({});
      case "tools/list":
        return ok({ tools: TOOLS });
      case "tools/call": {
        const p = (msg.params ?? {}) as { name?: string; arguments?: Record<string, unknown> };
        try {
          const text = await call(agent, String(p.name ?? ""), p.arguments ?? {});
          return ok({ content: [{ type: "text", text }], isError: false });
        } catch (err) {
          if (err instanceof ToolError) return ok({ content: [{ type: "text", text: err.message }], isError: true });
          throw err;
        }
      }
      default:
        return fail(-32601, `Method not found: ${method}`);
    }
  }

  return async function handle(req: Request): Promise<Response> {
    // No OAuth here: answer discovery probes with 404 so clients don't try to sign in.
    if (new URL(req.url).pathname.includes("/.well-known/")) return json({ error: "not found" }, 404);
    if (!authorized(req, deps.token)) return json({ error: "unauthorized" }, 401);
    if (req.method === "DELETE") return json(null, 204);
    if (req.method !== "POST") return json({ error: "use POST" }, 405);
    let body: unknown;
    try {
      body = await req.json();
    } catch {
      return json({ jsonrpc: "2.0", id: null, error: { code: -32700, message: "Parse error" } }, 400);
    }
    const agent = agentFrom(new URL(req.url));
    if (Array.isArray(body)) {
      const out = (await Promise.all(body.map((m) => one(agent, m as Record<string, unknown>)))).filter((r) => r !== null);
      return out.length ? json(out) : json(null, 202);
    }
    const res = await one(agent, (body ?? {}) as Record<string, unknown>);
    return res === null ? json(null, 202) : json(res);
  };
}
