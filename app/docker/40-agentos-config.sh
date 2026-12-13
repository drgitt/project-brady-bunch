#!/bin/sh
# Writes config.js from SUPABASE_URL / SUPABASE_ANON_KEY when the container starts,
# so one image works with any Supabase project (or demo data when both are empty).
set -eu
out=/usr/share/nginx/html/config.js
esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
url=$(esc "${SUPABASE_URL:-}")
key=$(esc "${SUPABASE_ANON_KEY:-}")
printf 'window.AGENTOS_CONFIG = { supabaseUrl: "%s", supabaseAnonKey: "%s" };\n' "$url" "$key" > "$out"
if [ -n "$url" ] && [ -n "$key" ]; then
  echo "agentos: web app will use Supabase at ${SUPABASE_URL}"
else
  echo "agentos: SUPABASE_URL / SUPABASE_ANON_KEY not set; web app runs on demo data"
fi
