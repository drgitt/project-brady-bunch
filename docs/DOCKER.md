# Agent OS in Docker

Everything except the native Windows and Android apps runs in containers:

| Image | What it is | Built from |
|---|---|---|
| `ghcr.io/drgitt/agentos-web` | The Flutter web app (the same one the iPad uses), served by nginx on port 8080 | [`app/Dockerfile`](../app/Dockerfile) |
| `ghcr.io/drgitt/agentos-relay` | The `agentos` relay command | [`relay/Dockerfile`](../relay/Dockerfile) |
| `ghcr.io/drgitt/agentos-supabase` | Supabase CLI with the database schema and functions; deploys them to your project | [`supabase/Dockerfile`](../supabase/Dockerfile) |

The [Containers workflow](../.github/workflows/containers.yml) builds and tests all three on every pull request and publishes them (amd64 and arm64) on every merge to `main`, tagged `latest` and with the commit sha. You only need Docker (Docker Desktop on Windows) to run them.

## Quick start

```sh
git clone https://github.com/drgitt/project-brady-bunch && cd project-brady-bunch
cp .env.example .env        # Windows: copy .env.example .env
docker compose up -d
```

Open http://localhost:8080. With an empty `.env` the app runs on demo data.

`docker compose up` pulls the published images. To build them yourself instead (about 3 minutes the first time): `docker compose build`, or `docker compose up -d --build`.

## Connect it to Supabase

Fill in `.env` (the comments in [`.env.example`](../.env.example) say where each value comes from), then:

```sh
docker compose run --rm supabase          # tables, INGEST_TOKEN secret, both functions, then a live check
docker compose up -d                      # restart the web app with the new settings
docker compose run --rm relay test        # send a test event through the relay
```

The `supabase` container does the same steps as the **Set up Supabase** GitHub workflow, so use either one. Other commands:

- `docker compose run --rm supabase check` only checks that the ingest and MCP functions answer.
- `docker compose run --rm supabase supabase <anything>` runs any Supabase CLI command (pinned to 3.5.0, like the workflow).

The web app reads `SUPABASE_URL` and `SUPABASE_ANON_KEY` each time the container starts (it writes them to `config.js`), so one image works with any project; there is no rebuild when they change. Sign in with the user you created in Supabase.

## The relay in a container

The relay reads `AGENTOS_URL`, `AGENTOS_TOKEN` and `AGENTOS_HOST` from `.env` (`AGENTOS_URL` defaults to your `SUPABASE_URL` plus `/functions/v1/ingest`):

```sh
docker compose run --rm relay test
docker compose run --rm relay install claude-code --print   # the hook settings to add
```

An agent's hook can call the container through Compose, which fills in the settings from `.env`. For example in `~/.claude/settings.json`:

```json
"command": "docker compose -f /path/to/project-brady-bunch/compose.yaml run --rm -T relay hook claude-code"
```

(`-T` passes the hook's JSON through on stdin.)

Two limits, so on your own PC the native relay (`npm install -g …`, see the [Setup guide](SETUP.md#5-install-the-relay-on-the-pc)) is still the better fit:
- Each container start adds about a second to every hook call.
- `agentos install` inside a container edits the container's settings, not your agent's, so use `--print` and paste the snippet, replacing `agentos` with the command above.

The container is a good fit on a server or a headless machine where agents already run in Docker.

## Settings reference

| Variable | Used by | Default |
|---|---|---|
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | web | empty: demo data |
| `WEB_PORT` | web | `8080` |
| `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF`, `SUPABASE_DB_PASSWORD` | supabase | none |
| `INGEST_TOKEN` | supabase, relay | none |
| `AGENTOS_URL` | relay | `$SUPABASE_URL/functions/v1/ingest` |
| `AGENTOS_HOST` | relay | `docker` |
| `AGENTOS_TAG` | all | `latest` |

Build options for the web image: `--build-arg BASE_HREF=/agentos/` to serve it under a sub-path, and `--build-arg SUPABASE_URL=… --build-arg SUPABASE_ANON_KEY=…` to bake the settings in instead. Behind a TLS-inspecting proxy, pass its certificate with `--secret id=extra_ca,src=proxy-ca.crt` (web and supabase images).

## Testing

```sh
docker build --target test app      # flutter analyze + the widget tests
docker build --target test relay    # the relay's tests
```

## If something goes wrong

- **`docker compose up` says the image is denied or not found.** The images appear after the Containers workflow has run once on `main`. GitHub makes a new package private: open your profile → **Packages** → each `agentos-*` package → **Package settings → Change visibility → Public**, or run `docker login ghcr.io`. Or build locally: `docker compose build`.
- **The page is blank.** Check `docker compose logs web`: the first lines say whether it found Supabase settings.
- **Port 8080 is taken.** Set `WEB_PORT=8081` in `.env`.
