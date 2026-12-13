#!/usr/bin/env bash
# agentos-supabase: deploy | check | supabase <args...> | <any command>
# The same steps as .github/workflows/deploy-supabase.yml. Prints no secrets.
set -euo pipefail
cd /work

need() {
  local missing=""
  for n in "$@"; do [ -n "${!n:-}" ] || missing="$missing $n"; done
  if [ -n "$missing" ]; then
    echo "Missing settings:$missing (put them in .env; see .env.example)" >&2
    exit 2
  fi
}

base_url() {
  if [ -n "${SUPABASE_FUNCTIONS_URL:-}" ]; then echo "${SUPABASE_FUNCTIONS_URL%/}"
  else echo "https://$SUPABASE_PROJECT_REF.supabase.co/functions/v1"; fi
}

check() {
  need INGEST_TOKEN
  [ -n "${SUPABASE_FUNCTIONS_URL:-}" ] || need SUPABASE_PROJECT_REF
  local url id body code
  url="$(base_url)/ingest"
  id="docker-setup-$(date +%s)-$RANDOM"
  body=$(jq -nc --arg id "$id" --arg ts "$(date -u +%FT%TZ)" \
    '[{event_id:$id, type:"session.started", agent:"relay", host:"docker", session_id:"setup-check",
       ts:$ts, project:"setup", summary:"Supabase setup check"}]')
  for i in 1 2 3 4 5 6; do
    code=$(curl -s -o /tmp/out.json -w '%{http_code}' -X POST "$url" \
      -H "authorization: Bearer $INGEST_TOKEN" -H 'content-type: application/json' -d "$body" || true)
    [ "$code" = 200 ] && break
    echo "Attempt $i: HTTP $code"; sleep 10
  done
  if [ "$code" != 200 ]; then
    echo "The ingest function answered HTTP $code"; jq -c '{error}' /tmp/out.json 2>/dev/null || true; exit 1
  fi
  if jq -e '.results[0].error' /tmp/out.json >/dev/null; then
    echo "The function is up but the database refused the event:"; jq -r '.results[0].error' /tmp/out.json; exit 1
  fi
  echo "Ingest function is live and wrote to the database."
  curl -s -o /dev/null -X POST "$url" -H "authorization: Bearer $INGEST_TOKEN" -H 'content-type: application/json' \
    -d "$(jq -nc --arg id "$id-done" '[{event_id:$id, type:"session.removed", agent:"relay", host:"docker", session_id:"setup-check"}]')" || true

  code=$(curl -s -o /tmp/mcp.json -w '%{http_code}' -X POST "$(base_url)/mcp?agent=setup-check" \
    -H "authorization: Bearer $INGEST_TOKEN" -H 'content-type: application/json' \
    -H 'accept: application/json, text/event-stream' \
    -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' || true)
  if [ "$code" != 200 ] || ! jq -e '.result.tools | length == 3' /tmp/mcp.json >/dev/null; then
    echo "The MCP endpoint answered HTTP $code"; exit 1
  fi
  echo "MCP endpoint is live with $(jq -r '[.result.tools[].name] | join(", ")' /tmp/mcp.json)."
}

deploy() {
  need SUPABASE_ACCESS_TOKEN SUPABASE_PROJECT_REF SUPABASE_DB_PASSWORD INGEST_TOKEN
  echo "==> Linking the project"
  supabase link --project-ref "$SUPABASE_PROJECT_REF"
  echo "==> Creating or updating the tables"
  supabase db push --remote --password "$SUPABASE_DB_PASSWORD" --yes
  echo "==> Giving the functions their token"
  supabase secrets set INGEST_TOKEN="$INGEST_TOKEN" --remote="$SUPABASE_PROJECT_REF" --yes
  echo "==> Deploying the functions"
  supabase functions deploy ingest --no-verify-jwt --use-api --remote="$SUPABASE_PROJECT_REF" --yes
  supabase functions deploy mcp --no-verify-jwt --use-api --remote="$SUPABASE_PROJECT_REF" --yes
  echo "==> Checking the functions answer"
  check
}

case "${1:-deploy}" in
  deploy) deploy ;;
  check) check ;;
  help|-h|--help) sed -n 2,3p "$0" ;;
  *) exec "$@" ;;
esac
