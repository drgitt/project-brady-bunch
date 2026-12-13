# project-brady-bunch · Agent OS

Interface for coordinating and tracking agent behavior across multiple tasks, harnesses, and platforms.

> **Setting it up?** Follow the step-by-step **[Setup guide](docs/SETUP.md)**: install the apps, create the Supabase project, connect your agents.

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
| [`compose.yaml`](compose.yaml) | Docker: the web app, the relay and the Supabase setup as containers ([guide](docs/DOCKER.md)). |

## Run the app on demo data

```sh
cd app
flutter run -d windows        # or: -d chrome, an iPad, or the Pixel
```

On the web you can force a look or layout: `?look=neon&layout=foldOpen` (looks: `base terminal swiss glass brutal cockpit calm tonal fluent neon`; layouts: `pc ipadLandscape ipadPortrait foldClosed foldOpen`).

## Run it in Docker

```sh
cp .env.example .env    # empty = demo data
docker compose up -d    # web app on http://localhost:8080
```

The web app, the relay and the Supabase setup each have an image; the [Docker guide](docs/DOCKER.md) covers connecting them to Supabase.

## Install the apps (no build tools needed)

GitHub builds the apps. Every change merged to `main` updates the web app and publishes a release ([latest](https://github.com/drgitt/project-brady-bunch/releases/latest)) with:

- **AgentOS.apk** for the Pixel: open the release on the phone, tap it, allow your browser to install apps, then **Install**. Later builds install over the old one.
- **iPad Pro**: the web app at https://drgitt.github.io/project-brady-bunch/. Open it in Safari, tap **Share → Add to Home Screen**, and it opens full screen like an app. (One-time setup: Settings → Pages → Source: **GitHub Actions**.)
- **AgentOS-windows.zip** for the PC: unzip anywhere and run `Agent OS\AgentOS.exe`. The app isn't code-signed, so SmartScreen may warn: **More info → Run anyway**.

The apps run on demo data until Supabase is set up (next section); after that, every build connects to it automatically.

Optional repository secrets (Settings → Secrets and variables → Actions):
- `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`: your own Android signing key. Without them the build keeps its own key in the Actions cache, which GitHub drops after 7 days with no builds; then uninstall once and install the new APK.

## Connect it to your agents

The [Setup guide](docs/SETUP.md) has the same steps in more detail, with Windows and WSL notes and fixes for common problems.

No command line needed except the last step on the PC. GitHub sets up Supabase for you.

1. **Create a Supabase project** at [supabase.com/dashboard](https://supabase.com/dashboard) (the free plan is enough). Choose a database password and keep it. Leave the Data API on.
2. **Create your user.** Authentication → Users → **Add user → Create new user**, with your email and a password, and tick **Auto Confirm User**. Then, under Authentication → Sign In / Providers, turn off **Allow new users to sign up**.
3. **Make an access token.** Account (top right) → **Access Tokens → Generate new token**.
4. **Add four repository secrets** (GitHub: Settings → Secrets and variables → Actions → New repository secret):
   | Name | Value |
   |---|---|
   | `SUPABASE_ACCESS_TOKEN` | the token from step 3 |
   | `SUPABASE_PROJECT_REF` | the id in your project's address: `supabase.com/dashboard/project/<this part>` |
   | `SUPABASE_DB_PASSWORD` | the database password from step 1 |
   | `INGEST_TOKEN` | a long random password you make up (a password manager's generator is ideal). The relay uses it too. |
5. **Run the setup.** Actions → **Set up Supabase** → **Run workflow**. It creates the tables, deploys the ingest function, sends a test event, and starts a new build of the apps. When that build finishes (about 10 minutes), install the new release; the apps ask you to sign in with the user from step 2 and show a "relay · Supabase setup check" card.
6. **Relay on the PC** (needs [Node.js 20+](https://nodejs.org)). In a terminal:
   ```sh
   npm install -g https://github.com/drgitt/project-brady-bunch/releases/latest/download/agentos-relay.tgz
   agentos setup <SUPABASE_PROJECT_REF> <INGEST_TOKEN>
   agentos install claude-code   # adds the hooks to its settings; also codex, cursor, grok, antigravity, hermes
   ```
   `agentos setup` saves `~/.agentos/config.json` and sends a test event.

Changes to `supabase/` on `main` redeploy by themselves. Prefer your own CLI? `supabase link`, `supabase db push`, `supabase secrets set INGEST_TOKEN=…` and `supabase functions deploy ingest --no-verify-jwt` do the same, and for local runs pass `--dart-define=SUPABASE_URL=… --dart-define=SUPABASE_ANON_KEY=…` to `flutter run`.

## Cloud agents (Grok Bot, Muse)

Agents that run in someone else's cloud don't touch your PC, so the relay can't see them, and neither Grok Bot nor Meta Muse offers an API for reading a run's status. Instead, Agent OS gives them an MCP server to report into: `https://<ref>.supabase.co/functions/v1/mcp`. It has three tools: `report_progress`, `ask_user` (your answer from the app goes back to the agent) and `get_answer`.

**Grok Bot** (supports custom MCP servers by URL):
1. Ask your Bot to add an MCP server. URL: `https://<ref>.supabase.co/functions/v1/mcp?agent=grok-bot`, transport Streamable HTTP, header `Authorization: Bearer <INGEST_TOKEN>`.
2. Add to the Bot's instructions (and to each routine): *"Use the agent-os tools: call report_progress with bot "<Bot name>" when a task starts, at each major step, and when it finishes or fails. When you need a decision from me, call ask_user instead of guessing."*
3. Its card shows up in Agent OS the first time it reports.

Limits: the Bot reports only what it's told to, so a run that crashes before reporting just goes quiet. Grok Bot's own approval prompts stay in the Grok app.

**Meta Muse**: no official way in yet. Muse has no settings screen for adding an MCP server. You can ask it to connect to the URL above with `?agent=muse` (it can write its own MCP client on its computer), but Meta doesn't document this, and each outside request needs your approval in Muse. The third-party useapi.net Muse API would need your Muse password and is not used here.

## What each agent can do today

| Agent | Live status | Cost | Answer from the app |
|---|---|---|---|
| Claude Code | Hooks | Not yet (OpenTelemetry next) | Approvals, through the `PermissionRequest` hook. Questions are shown; answer them in the terminal for now. |
| Codex | `notify` (turn done) + hooks | Not yet | Not yet |
| Cursor (IDE/CLI) | Hooks | Not yet | Not yet |
| Grok Build | Hooks | Not yet | Approvals, same hook shape as Claude Code (check) |
| Antigravity CLI | Hooks (third-party event names) | Not yet | Not yet |
| Hermes | Gateway hook (`relay/hermes`) | Not yet | Not yet |
| Grok Bot | Reports itself through the Agent OS MCP server | Not yet | Questions it asks with `ask_user` |
| Meta Muse | Not officially possible yet (see Cloud agents) | | |
| Gemini CLI, Perplexity Agent API, Cursor Cloud Agents, Antigravity managed agent, OpenClaw | Planned: OTLP receiver and cloud pollers | | Cloud agents can take replies through their APIs |

When an agent can't take an answer from the app, its question still appears and the sheet says to answer in the agent itself. A waiting hook gives up after 10 minutes (`AGENTOS_WAIT_SECONDS`) and the agent falls back to its own prompt. If the relay is offline, events queue in `~/.agentos/spool.jsonl` and nothing blocks the agent.

## Tests

```sh
cd app && flutter test        # 65 tests: every look × every layout, settings, answering, Answer all
cd relay && npm test          # 10 tests: adapters, waiting for an answer, offline spool
```

The SQL in `supabase/migrations` was exercised against Postgres 16; the edge function type-checks with `deno check`.
