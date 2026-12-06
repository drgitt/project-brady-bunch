# project-brady-bunch (Agent OS)

- `scripts/setup.mjs` is the one-command laptop setup (Supabase backend, relay, Claude Code hooks). It reads function names, the relay's command and the hook list from the repo at run time. When you change a setup step (README "Connect it to your agents", `supabase/`, `relay/package.json`, `relay/src/install.js`), update `scripts/setup.mjs` and that README section in the same commit, and dry-run it.
