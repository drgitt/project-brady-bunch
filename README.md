# project-brady-bunch · Agent OS

Interface for coordinating and tracking agent behavior across multiple tasks, harnesses, and platforms.

One Flutter app shows every AI agent you run, live, on the Windows PC, the iPad Pro and the Pixel Fold (folded and unfolded). When an agent is waiting on you, its card glows; tap it, answer, and the answer goes back to that agent. **Answer all** (the button by Needs you, or tap the Needs you tile) steps through every waiting question one at a time, oldest first. On the PC: 1–9 picks an option, Enter sends, → skips, ← goes back, Esc closes.

![Windows, Calm look](docs/screenshots/windows-calm.png)

| Fold closed | Fold open | Answering a question | Answer all on the phone |
|---|---|---|---|
| ![](docs/screenshots/fold-closed.png) | ![](docs/screenshots/fold-open.png) | ![](docs/screenshots/answer-sheet.png) | ![](docs/screenshots/answer-all-fold.png) |

![Answer all on Windows](docs/screenshots/answer-all.png)

More in [docs/screenshots](docs/screenshots): iPad landscape and portrait, Settings, and the Neon look.

## How it fits together

```
agent hooks ──► relay (agentos, on each machine) ──► Supabase: ingest function ──► Postgres
                     ▲                                                   │ Realtime
                     └──── your answer (relay polls while the hook waits) ◄─ Flutter app
```

| Folder | What it is |
|---|---|
| [`app/`](app) | Flutter app: 5 layouts, 10 looks (Calm is the default), Settings, tap-to-answer. Runs on demo data when no backend is configured. |
| [`supabase/`](supabase) | Database schema, the `ingest_event` logic, and the `ingest` edge function (auth, answers, push). |
| [`relay/`](relay) | `agentos` command line tool that agents' hooks call. Zero dependencies, Node 20+. |

## Run the app on demo data

```sh
cd app
flutter run -d windows        # or: -d chrome, an iPad, or the Pixel
```

On the web you can force a look or layout: `?look=neon&layout=foldOpen` (looks: `base terminal swiss glass brutal cockpit calm tonal fluent neon`; layouts: `pc ipadLandscape ipadPortrait foldClosed foldOpen`).

## Install the apps (no build tools needed)

GitHub builds the apps. Every change merged to `main` updates the web app and publishes a release ([latest](https://github.com/drgitt/project-brady-bunch/releases/latest)) with:

- **AgentOS.apk** for the Pixel: open the release on the phone, tap it, allow your browser to install apps, then **Install**. Later builds install over the old one.
- **iPad Pro**: the web app at https://drgitt.github.io/project-brady-bunch/. Open it in Safari, tap **Share → Add to Home Screen**, and it opens full screen like an app. (One-time setup: Settings → Pages → Source: **GitHub Actions**.)
- **AgentOS-windows.zip** for the PC: unzip anywhere and run `Agent OS\AgentOS.exe`. The app isn't code-signed, so SmartScreen may warn: **More info → Run anyway**.

Optional repository secrets (Settings → Secrets and variables → Actions):
- `SUPABASE_URL`, `SUPABASE_ANON_KEY`: live data instead of the demo.
- `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`: your own Android signing key. Without them the build keeps its own key in the Actions cache, which GitHub drops after 7 days with no builds; then uninstall once and install the new APK.

## Connect it to your agents

**Shortcut:** after creating the Supabase project, `node scripts/setup.mjs --project-ref <ref>` does steps 1 and 3 below (backend, relay, Claude Code hooks) and prints what's left for step 2. Safe to re-run; `--relay-only` sets up another machine against the same backend.

1. **Supabase.** Create a project, then from this folder:
   ```sh
   supabase link --project-ref <ref>
   supabase db push
   supabase secrets set INGEST_TOKEN=$(openssl rand -hex 32)
   supabase functions deploy ingest --no-verify-jwt
   ```
   In Auth, keep sign-ups off and create your one user.
2. **App.** Build with your project's URL and publishable (anon) key:
   ```sh
   flutter run --dart-define=SUPABASE_URL=https://<ref>.supabase.co --dart-define=SUPABASE_ANON_KEY=<key>
   ```
3. **Relay**, on each machine where agents run (the Windows PC):
   ```sh
   cd relay && npm install -g .
   # ~/.agentos/config.json
   { "url": "https://<ref>.supabase.co/functions/v1/ingest", "token": "<INGEST_TOKEN>" }
   agentos test
   agentos install claude-code   # prints the hook config to paste; also codex, cursor, grok, antigravity, hermes
   ```

## What each agent can do today

| Agent | Live status | Cost | Answer from the app |
|---|---|---|---|
| Claude Code | Hooks | Not yet (OpenTelemetry next) | Approvals, through the `PermissionRequest` hook. Questions are shown; answer them in the terminal for now. |
| Codex | `notify` (turn done) + hooks | Not yet | Not yet |
| Cursor (IDE/CLI) | Hooks | Not yet | Not yet |
| Grok Build | Hooks | Not yet | Approvals, same hook shape as Claude Code (check) |
| Antigravity CLI | Hooks (third-party event names) | Not yet | Not yet |
| Hermes | Gateway hook (`relay/hermes`) | Not yet | Not yet |
| Gemini CLI, Perplexity Agent API, Cursor Cloud Agents, Antigravity managed agent, OpenClaw | Planned: OTLP receiver and cloud pollers | | Cloud agents can take replies through their APIs |

When an agent can't take an answer from the app, its question still appears and the sheet says to answer in the agent itself. A waiting hook gives up after 10 minutes (`AGENTOS_WAIT_SECONDS`) and the agent falls back to its own prompt. If the relay is offline, events queue in `~/.agentos/spool.jsonl` and nothing blocks the agent.

## Tests

```sh
cd app && flutter test        # 65 tests: every look × every layout, settings, answering, Answer all
cd relay && npm test          # 9 tests: adapters, waiting for an answer, offline spool
```

The SQL in `supabase/migrations` was exercised against Postgres 16; the edge function type-checks with `deno check`.
