# Setting up Agent OS

This guide takes you from nothing to live agents on every device. You only need a browser, plus a terminal on the PC for the last part. It takes about 30 minutes.

**Contents**
1. [Install the apps](#1-install-the-apps)
2. [Create the Supabase project](#2-create-the-supabase-project)
3. [Add the secrets to GitHub](#3-add-the-secrets-to-github)
4. [Run "Set up Supabase"](#4-run-set-up-supabase)
5. [Install the relay on the PC](#5-install-the-relay-on-the-pc)
6. [Connect your agents](#6-connect-your-agents)
7. [Grok Bot and other cloud agents](#7-grok-bot-and-other-cloud-agents)
8. [Phone alerts](#8-phone-alerts)
9. [If something goes wrong](#9-if-something-goes-wrong)

---

## 1. Install the apps

All three apps come from the [latest release](https://github.com/drgitt/project-brady-bunch/releases/latest). Until step 4 is done they show demo data.

- **Pixel Fold:** open the release page on the phone and tap **AgentOS.apk**. When Android asks, allow your browser to install apps, then tap **Install**. Later builds install over the old one.
- **Windows PC:** download **AgentOS-windows.zip**, unzip it anywhere, and run `Agent OS\AgentOS.exe`. The app isn't code-signed yet, so if SmartScreen warns, click **More info**, then **Run anyway**.
- **iPad Pro:** open https://drgitt.github.io/project-brady-bunch/ in Safari, then tap **Share** and **Add to Home Screen**. It then opens full screen like an app.
  - This needs GitHub Pages turned on once: repository **Settings → Pages → Source: GitHub Actions**.

## 2. Create the Supabase project

Supabase is the database the apps and agents talk to. The free plan is enough.

1. Go to [supabase.com/dashboard](https://supabase.com/dashboard) and click **New project**.
   - Choose any name and region.
   - Choose a **database password** and save it in your password manager. You need it in step 3.
   - Leave **Data API** turned on.
2. Wait a minute or two for the project to finish setting up.
3. Note the **project ref**: the code in the page address after `/project/`. For `supabase.com/dashboard/project/abcdefghijklmnop`, the ref is `abcdefghijklmnop`.
4. **Create your login** for the apps:
   - Go to **Authentication → Users → Add user → Create new user**.
   - Enter your email and a password, tick **Auto Confirm User**, and click **Create user**.
5. **Close sign-ups** so nobody else can make an account:
   - Go to **Authentication → Configuration → Sign In / Providers**.
   - Turn off **Allow new users to sign up**, then click **Save**.
6. **Make an access token**, which lets GitHub set up the project for you:
   - Go to [supabase.com/dashboard/account/tokens](https://supabase.com/dashboard/account/tokens) and click **Generate new token**.
   - Give it any name (for example "GitHub Agent OS"). Choose the longest expiry offered, or no expiry.
   - Copy the token now. Supabase shows it only once.

## 3. Add the secrets to GitHub

Open the repository's **Settings → Secrets and variables → Actions** ([direct link](https://github.com/drgitt/project-brady-bunch/settings/secrets/actions)). For each row below, click **New repository secret**, then enter the name exactly as written and paste the value.

| Name | Value |
|---|---|
| `SUPABASE_ACCESS_TOKEN` | the token from step 2.6 |
| `SUPABASE_PROJECT_REF` | the project ref from step 2.3 |
| `SUPABASE_DB_PASSWORD` | the database password from step 2.1 |
| `INGEST_TOKEN` | a long random password you make up (use your password manager's generator, 40 or more characters, letters and numbers). Your agents use it to send updates, and you'll type it again in step 5, so save it. |

The repository is public, but secrets aren't: nobody can read them back, not even you. Save `INGEST_TOKEN` in your password manager too.

## 4. Run "Set up Supabase"

1. Open the [Actions tab](https://github.com/drgitt/project-brady-bunch/actions) and click **Set up Supabase** in the list on the left.
   - It appears only once [PR #4](https://github.com/drgitt/project-brady-bunch/pull/4) is merged, which it now is.
2. Click **Run workflow**, then the green **Run workflow** button.
3. Wait about 2 minutes. A green tick means it worked. In that time it:
   - creates the database tables
   - deploys the functions
   - sends a test event
   - starts a new build of the apps
4. That new build appears as **Build apps** in the same tab and takes about 10 minutes. When it finishes, install the new release on each device (step 1).
5. Open an app and sign in with the login from step 2.4. You should see a **relay** card called **Supabase setup check**. That means everything is connected.

If it goes red, open the run and the failed step. Section 8 lists the usual causes.

## 5. Install the relay on the PC

The relay is a small program that agents on the PC call to report what they're doing. It needs **Node.js 20 or newer** ([nodejs.org](https://nodejs.org), LTS version).

Install it wherever your agents run. On Windows that may be two places, and both use the same ref and token:

- **Windows (PowerShell)**, for the Claude Code and Codex desktop apps and anything else that runs on Windows itself. Open PowerShell and run:
  ```powershell
  npm install -g https://github.com/drgitt/project-brady-bunch/releases/latest/download/agentos-relay.tgz
  agentos setup <project ref> <INGEST_TOKEN>
  ```
- **WSL (Ubuntu)**, for agents you run inside WSL, such as Claude Code in a WSL terminal. Open your WSL terminal and run the same two commands there.

`agentos setup` saves your settings (in `~/.agentos/config.json`) and sends a test event. If it prints `OK`, that copy of the relay is connected.

PowerShell may refuse with "running scripts is disabled on this system". To fix that, run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` once, answer **Y**, and try again.

## 6. Connect your agents

`agentos install <agent>` adds Agent OS to that agent's settings file for you. It keeps your other settings, saves a backup next to the file (`….agentos-backup-<date>`) before changing it, and is safe to run again. Run it in the same place (PowerShell or WSL) where that agent runs, and in both if you use the agent in both. Restart the agent afterwards. To only see the settings, add `--print`.

| Agent | Command | Where the settings go |
|---|---|---|
| Claude Code | `agentos install claude-code` | `~/.claude/settings.json` |
| Codex | `agentos install codex` | `notify` in `~/.codex/config.toml` (uses `agentos.cmd` on Windows), plus `~/.codex/hooks.json`. If you already have a `notify` program, it's left alone and the command tells you |
| Cursor | `agentos install cursor` | `~/.cursor/hooks.json` |
| Grok Build (CLI) | `agentos install grok` | `~/.grok/hooks/agentos.json` |
| Antigravity CLI | `agentos install antigravity` | `~/.gemini/config/hooks.json` |
| Hermes | `agentos install hermes` | Copies the hook into `~/.hermes/hooks/agentos/` |

On Windows, `~` means your user folder, for example `C:\Users\you`.

Restart the agent after you add the settings. Its card appears in the apps the next time it starts a session.

Claude Code approvals then appear in the apps, and your answer goes back to the agent. If you don't answer within 10 minutes, Claude Code asks in the terminal as usual.

## 7. Grok Bot and other cloud agents

Cloud agents don't run on your PC, so the relay can't see them. Instead, they report into Agent OS themselves through its MCP server. You set this up once per Bot.

**Grok Bot**
1. Add Agent OS as a custom connector. In the Grok desktop app, open **Connect apps**, and at the bottom choose **Add a custom connector**. On the phone, tap your avatar (top left), then choose **Connect apps**. Fill in:
   - **Name:** `Agent OS`
   - **Type:** Remote HTTPS
   - **Server URL:** run `agentos connector-url` on the PC (where you ran `agentos setup`) and paste what it prints. It is `https://<project ref>.supabase.co/functions/v1/mcp?agent=grok-bot&key=<INGEST_TOKEN>`, with the token encoded for a URL.
   - Leave **HTTP headers**, **Client ID** and **Client secret** empty, then choose **Add plugin**.

   If Grok says "Couldn't start sign-in", the URL is missing `&key=…` or the key doesn't match `INGEST_TOKEN`: without a valid key, Grok tries an OAuth sign-in, which Agent OS doesn't use.

   You can also ask a Bot in chat to add an MCP server with that URL.
2. Add this to the Bot's instructions, and to each routine:
   > Use the agent-os tools: call report_progress with bot "&lt;Bot name&gt;" when a task starts, at each major step, and when it finishes or fails. When you need a decision from me, call ask_user instead of guessing.
3. The Bot's card appears the first time it reports. When the Bot asks a question with `ask_user`, it appears in **Needs you**, and your answer goes back to the Bot.

Limits:
- A Bot reports only when it follows those instructions. A run that crashes first just goes quiet on its card.
- Grok's own approval prompts stay in the Grok app.

**Meta Muse** can't be tracked properly yet. Meta offers no way to read Muse's status from outside and no setting for connecting it to tools like this. You can ask Muse to connect to the same URL with `?agent=muse`, but Meta doesn't document this and Muse asks your permission for every update. A third-party service could reach Muse, but it would need your Muse password, so Agent OS doesn't use it.

## 8. Phone alerts

Get a notification on the Fold and the iPad when an agent **finishes**, **fails**, or **needs you** (an approval or a question). Single actions don't notify; they show on the board.

Alerts come through the free **ntfy** app. Anyone who knows your topic name can read your alerts, so make it long and random.

1. Make up a topic name, such as `agentos-` followed by 20 or more random letters and numbers (use your password manager's generator).
2. Add it to GitHub as a secret named `NTFY_TOPIC`, the same way as in step 3.
3. Run **Set up Supabase** again (Actions → Set up Supabase → Run workflow). Its log says "Phone alerts: on (ntfy)".
4. On the Fold, install **ntfy** from the Play Store. On the iPad, install **ntfy** from the App Store.
5. In ntfy, tap **+** (Subscribe to topic), type the same topic name, and leave the server as `ntfy.sh`.

To check, start an agent and let it finish a reply; the alert reads like "Claude Code finished · project-brady-bunch". To turn alerts off, delete the `NTFY_TOPIC` secret and unsubscribe in ntfy.

Alerts pass through the public ntfy.sh service. If you'd rather not, ntfy can run on your own server: set `NTFY_SERVER` (and `NTFY_TOKEN` for a protected topic) as Supabase function secrets.

## 9. If something goes wrong

| What you see | What to do |
|---|---|
| "Set up Supabase" says a secret is missing | Check the names in step 3. They must match exactly, in capitals. |
| It fails at **Link the project** or **Create or update the tables** | Check `SUPABASE_PROJECT_REF` and `SUPABASE_DB_PASSWORD`. To change the password, go to Supabase **Project Settings → Database → Reset database password**, then update the secret. |
| It fails at **Check the function answers** with HTTP 401 | The function didn't get the token. Run the workflow again. |
| No phone alerts | Check the Set up Supabase log says "Phone alerts: on", the topic in ntfy matches the `NTFY_TOPIC` secret exactly, and ntfy may send notifications (Android: Settings → Apps → ntfy → Notifications). |
| The board has cards you don't want | Open the card and tap **Remove card** twice, or use **Settings → Clear all agent cards**. An agent that reports again gets a new card. |
| The apps still show demo data | Install the build that finished *after* "Set up Supabase", not an older one. |
| The app's sign-in says invalid login | Use the user from step 2.4, and make sure **Auto Confirm User** was ticked. |
| `agentos setup` says it couldn't reach the server | The message ends with the reason. **401**: the token you typed doesn't match the `INGEST_TOKEN` secret, so run `agentos setup` again with the same value. **404**: run "Set up Supabase" first. **No answer** or **network error**: check the PC is online, then run `agentos test`. Events wait in `~/.agentos/spool.jsonl` and go out on the next try. |
| `agentos install` says it left a file alone | That file isn't plain JSON (it has comments, for example). Run `agentos install <agent> --print` and paste the settings in by hand. |
| `agentos setup` says the database refused the event | Run "Set up Supabase" in Actions (it adds the database permissions), then `agentos test`. |
| An agent's card never appears | Restart the agent after running `agentos install`, and check you ran `agentos install` and `agentos setup` in the same place (PowerShell or WSL) the agent runs. |

Still stuck? Copy the failed step's red error text into the project chat.
