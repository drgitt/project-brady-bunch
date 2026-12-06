// Agent OS MCP endpoint (Supabase Edge Function, Deno).
//
//   POST /functions/v1/mcp?agent=grok-bot
//
// Add it to a cloud agent as a remote MCP server (Streamable HTTP) with the
// header `Authorization: Bearer <INGEST_TOKEN>`. Deploy with --no-verify-jwt.
// See server.ts for the tools.

import { createClient } from "npm:@supabase/supabase-js@2.49.4";
import { makeHandler } from "./server.ts";

const db = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);

Deno.serve(
  makeHandler({
    token: Deno.env.get("INGEST_TOKEN") ?? "",
    rpc: (fn, args) => db.rpc(fn, args) as unknown as ReturnType<Parameters<typeof makeHandler>[0]["rpc"]>,
  }),
);
