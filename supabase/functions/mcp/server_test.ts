import { makeHandler } from "./server.ts";

function assert(c: unknown, m = "assertion failed"): asserts c {
  if (!c) throw new Error(m);
}

function setup(answerAfter = 2) {
  const events: Record<string, unknown>[] = [];
  let polls = 0;
  const handle = makeHandler({
    token: "t",
    sleep: () => Promise.resolve(),
    rpc: (fn, args) => {
      if (fn === "ingest_event") {
        events.push(args.e as Record<string, unknown>);
        const e = args.e as { type: string };
        return Promise.resolve({ data: [{ alert_id: e.type === "attention.needed" ? 7 : null }], error: null });
      }
      polls++;
      return Promise.resolve({ data: polls >= answerAfter ? { answers: ["Ship it"] } : null, error: null });
    },
  });
  const post = (body: unknown, token = "t") =>
    handle(new Request("https://x/functions/v1/mcp?agent=grok-bot", {
      method: "POST",
      headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
      body: JSON.stringify(body),
    }));
  return { events, post, handle };
}

Deno.test("needs the token", async () => {
  const { post } = setup();
  assert((await post({ jsonrpc: "2.0", id: 1, method: "ping" }, "wrong")).status === 401);
});

Deno.test("initialize, initialized notification and tools/list", async () => {
  const { post } = setup();
  const init = await (await post({ jsonrpc: "2.0", id: 1, method: "initialize", params: { protocolVersion: "2025-03-26" } })).json();
  assert(init.result.protocolVersion === "2025-03-26");
  assert(init.result.capabilities.tools);
  assert((await post({ jsonrpc: "2.0", method: "notifications/initialized" })).status === 202);
  const list = await (await post({ jsonrpc: "2.0", id: 2, method: "tools/list" })).json();
  assert(list.result.tools.map((t: { name: string }) => t.name).join() === "report_progress,ask_user,get_answer");
});

Deno.test("report_progress becomes an event on the bot's card", async () => {
  const { post, events } = setup();
  const r = await (await post({
    jsonrpc: "2.0", id: 3, method: "tools/call",
    params: { name: "report_progress", arguments: { bot: "Inbox Bot", task: "Triage email", status: "done", summary: "Sorted 40 emails" } },
  })).json();
  assert(r.result.isError === false);
  const e = events[0];
  assert(e.type === "turn.finished" && e.agent === "grok-bot" && e.session_id === "Inbox Bot" && e.host === "cloud");
  assert(e.progress === 100 && e.task === "Triage email");
});

Deno.test("ask_user waits for the answer from the app", async () => {
  const { post, events } = setup(2);
  const r = await (await post({
    jsonrpc: "2.0", id: 4, method: "tools/call",
    params: { name: "ask_user", arguments: { bot: "Inbox Bot", question: "Send the replies?", options: ["Ship it", "Hold"] } },
  })).json();
  assert(r.result.content[0].text.includes("Ship it"), r.result.content[0].text);
  const q = events[0] as { type: string; alert_kind: string; can_reply: boolean; questions: { options: string[] }[] };
  assert(q.type === "attention.needed" && q.alert_kind === "question" && q.can_reply === true);
  assert(q.questions[0].options.length === 2);
  assert(events[1].type === "tool.started"); // back to running
});

Deno.test("ask_user without an answer returns an id for get_answer", async () => {
  const { post } = setup(999);
  const r = await (await post({
    jsonrpc: "2.0", id: 5, method: "tools/call",
    params: { name: "ask_user", arguments: { bot: "B", question: "Which plan?", wait_seconds: 6 } },
  })).json();
  assert(r.result.content[0].text.includes("question_id 7"));
  const g = await (await post({ jsonrpc: "2.0", id: 6, method: "tools/call", params: { name: "get_answer", arguments: { bot: "B", question_id: 7 } } })).json();
  assert(g.result.content[0].text.startsWith("No answer yet"));
});

Deno.test("bad arguments are tool errors, not crashes", async () => {
  const { post } = setup();
  const r = await (await post({ jsonrpc: "2.0", id: 7, method: "tools/call", params: { name: "report_progress", arguments: { bot: "B", status: "nope", summary: "x" } } })).json();
  assert(r.result.isError === true);
  const m = await (await post({ jsonrpc: "2.0", id: 8, method: "bogus" })).json();
  assert(m.error.code === -32601);
});

Deno.test("accepts the token as ?key= and answers OAuth discovery with 404", async () => {
  const { handle } = setup();
  const req = (url: string, init: RequestInit = {}) => handle(new Request(url, init));
  const body = JSON.stringify({ jsonrpc: "2.0", id: 1, method: "ping" });
  const ok = await req("https://x/functions/v1/mcp?agent=grok-bot&key=t", { method: "POST", body });
  assert(ok.status === 200, `status ${ok.status}`);
  const bad = await req("https://x/functions/v1/mcp?agent=grok-bot&key=nope", { method: "POST", body });
  assert(bad.status === 401);
  const wk = await req("https://x/functions/v1/mcp/.well-known/oauth-protected-resource");
  assert(wk.status === 404);
});

Deno.test("a + in the key that arrived as a space still matches", async () => {
  const handle = makeHandler({ token: "a+b", sleep: () => Promise.resolve(), rpc: () => Promise.resolve({ data: null, error: null }) });
  const res = await handle(new Request("https://x/functions/v1/mcp?key=a+b", { method: "POST", body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "ping" }) }));
  assert(res.status === 200, `status ${res.status}`);
});
