# Buckets

A household budgeting app with an AI assistant that answers questions about your money and fills in forms for you, but never saves anything itself.

Buckets splits each month's income into buckets (fixed expenses, day to day, savings), tracks what's left in each
one, and asks what to do with the leftovers when the month closes. It's built for a household sharing one budget:
a partner joins with an invite code. The AI part is the interesting bit. It's a tool-calling assistant whose
guardrails live in code rather than in the prompt: read-only tools scoped to your household, changes only through
forms you confirm, one client that falls back from a local Ollama model across five cloud providers, and
metadata-only logging.

**Stack:** Rails 8 (API-only) · PostgreSQL · Solid Queue · Vue 3 + Vite + Pinia · [llm_kit](https://github.com/Riru-isla/llm_kit) (Anthropic SDK + any OpenAI-compatible API) · Ollama

## Screenshots

> Placeholders: the images below aren't in the repo yet.

| | |
|---|---|
| ![Dashboard](docs/images/dashboard.png) | ![Assistant pre-filling a form](docs/images/assistant-prefill.png) |
| `docs/images/dashboard.png`: the current month's buckets | `docs/images/assistant-prefill.png`: the assistant opens a filled-in form |
| ![Receipt review](docs/images/receipt-review.png) | ![Assistant answering](docs/images/assistant-answer.png) |
| `docs/images/receipt-review.png`: a receipt read by a model, waiting for review | `docs/images/assistant-answer.png`: an answer built from tool look-ups |

## AI assistant

```mermaid
flowchart LR
  U[User] -->|question| A[Assistant]
  A -->|tool calls, up to 5 rounds| T["Read-only tools<br/>(signed-in household only)"]
  T --> DB[(PostgreSQL)]
  A --> L["LLM client<br/>(fallback chain)"]
  L --> P1["Local model<br/>(Ollama)"]
  L -.->|down, rate limited<br/>or rejected| P2[Claude]
  L -.-> P3["Kimi · DeepSeek<br/>Gemini · OpenAI"]
  L --> M[("llm_calls<br/>metadata only")]
  A -->|answer + optional prefill| F[Pre-filled app form]
  F -->|user clicks Save| S["REST API<br/>(normal validation)"]
```

- **Tools are read-only and scoped to your household.** The model can call 12 tools
  ([`tools.rb`](backend/app/services/assistant/tools.rb)): months, insights, expenses, overview, savings and purchases,
  plus form pre-fill and a guided setup plan. Every query goes through the signed-in household, so other ids come back
  as "not found". Code enforces the limits: an allowlist of tools, input checked against each tool's schema (unknown
  keys and bad types are rejected), results capped in size, and at most 5 tool rounds per question.
- **The assistant pre-fills, the user saves.** Pre-fill tools return values, not records. The app opens its own form
  (expense, repeating expense, purchase, income, bucket) with those values, and nothing is saved until the user clicks.
  For a guided setup ("I earn 3000, rent is 650…"), it plans income, then buckets, then repeating expenses, and the app
  opens each form in turn to save or skip.
- **Providers fall back in order, and each task can have its own list.** The provider layer is
  [llm_kit](https://github.com/Riru-isla/llm_kit), a gem I extracted from this app to share with other projects.
  Its client has two adapters (the Anthropic SDK, and any OpenAI-compatible API over plain `Net::HTTP`) and works
  through `LLM_PROVIDERS`, local model first by default. Unconfigured
  providers are skipped. If one is down, times out, is rate limited, rejects the request or has a bad key, the whole
  question starts again on the next one. `LLM_CHAT_PROVIDERS` and `LLM_RECEIPT_PROVIDERS` override the order per task,
  and users can choose a model to ask first. You add providers in [`config/llm.yml`](backend/config/llm.yml), not in code.
- **Receipts are read in the background and always reviewed.** A photo is resized and sent to a vision model by a
  background job. The model must call a single `propose_expense` tool, and its values go through the same validation as
  the expense form, with one retry if they're refused. The model never picks the bucket. The proposal waits in
  *to review* until the user accepts, edits, rejects or re-reads it with another model. The prompt treats receipt text
  as data, not instructions.
- **Rate limited.** Each user gets 20 assistant questions a minute and 30 receipt uploads or re-reads a minute.
- **Only metadata is logged.** Each provider call writes a row to `llm_calls` with the provider, model, status,
  latency, tokens and error. Questions and answers are never logged. `content` params are filtered from the Rails log.
  For reviewing answer quality, there's an opt-in, development-only transcript (`LLM_TRANSCRIPTS=1`).
- **Local models via Ollama.** Tested with `qwen3.5:9b` on a 16 GB Mac. One gotcha: Ollama's default 4096-token context
  silently drops the start of the conversation once the prompt, tool definitions and tool results fill it. A Modelfile
  variant with `num_ctx 16384` fixes it ([setup below](#environment-variables)). With the local model first, data
  leaves the machine only when the chain falls back to a cloud provider.

## Tech and engineering practices

- **100% line and branch coverage enforced:** SimpleCov fails the backend RSpec suite below 100%. Tests never call a
  real AI API: they use fake providers and fixed test config. The frontend has Vitest component tests.
- **JWT auth with rotating refresh tokens:** access tokens are 15-minute JWTs. Refresh tokens are opaque, last 30 days,
  rotate on every use, and only their SHA-256 digest is stored. Login and registration are rate limited.
- **Versioned REST API** under `/api/v1` with one error envelope, built so a future iOS app can share it.
  Full reference: [docs/API.md](docs/API.md).
- **Backups you can restore:** `bin/backup` runs daily via launchd and saves `pg_dump` plus receipt photos, keeping
  30 days. `bin/restore-check` restores the latest backup into a throwaway database, counts what's in it, and drops it.
- **Static checks:** RuboCop, Brakeman and bundler-audit.

## Structure

| Folder      | Stack                                   | Port |
|-------------|-----------------------------------------|------|
| `backend/`  | Rails 8 API-only + PostgreSQL           | 3000 |
| `frontend/` | Vue 3 + Vite + Pinia + Vue Router       | 5173 |

The API is versioned under `/api/v1` so a future iOS app can consume it too.
In development, Vite proxies `/api` to the Rails server. See [docs/API.md](docs/API.md) for every endpoint.

## Getting started

Requires Ruby 3.4, Node 24 and a running PostgreSQL (`brew services start postgresql@14`).

```bash
bin/dev      # installs deps if needed, prepares the DB, starts API (:3000) + web (:5173)
```

Open http://localhost:5173. Ctrl-C stops both servers.

Demo data (development only): `cd backend && bin/rails db:reset` wipes the dev database and reseeds it;
`bin/rails db:seed` only fills in what is missing. Log in as `demo.owner@example.test` / `password123`
(stop `bin/dev` first when resetting: a running server keeps the database open), or
`bin/rails db:seed:replant` to empty the tables and reseed without stopping the server.

Run the backend tests with `cd backend && bundle exec rspec`. Coverage is enforced (100% lines and branches); the HTML report lands in `backend/coverage/index.html`.

## Production (self-hosted on a Mac)

Production runs next to development with its own databases (`buckets_production*`), its own receipt photos
(`backend/storage_production/`) and settings in `backend/.env.production` (copy `.env.production.example`; git-ignores it).
Rails serves the API and the built web app on one port, `http://localhost:3100`.

```sh
bin/deploy            # back up, build the web app, migrate, restart (first run creates the databases; never seeds demo data)
bin/install-services  # start production at login and back up daily at 03:30 (launchd); --remove undoes it
bin/backup            # database + receipt photos to ~/Backups/buckets, keeping 30 days
bin/restore-check     # restores the latest backup into a throwaway database, counts it, removes it
```

To reach it from your phone: create an ngrok account, run `ngrok config add-authtoken <token>` once, put your free
static domain in `backend/.env.production` as `NGROK_URL=…` and run `bin/install-services` again (it adds `bin/tunnel`,
which refuses to start while new households are allowed).

After creating your household, set `ALLOW_NEW_HOUSEHOLDS=false` in `backend/.env.production` and run `bin/deploy`: the
app is public through ngrok, and invite codes still work for people you invite.

Restoring a backup for real replaces the production database; stop the service first
(`launchctl bootout gui/$(id -u)/com.buckets.production`) and use `pg_restore --clean`.

## Environment variables

- `DATABASE_URL` — optional, overrides `config/database.yml`
- `APP_TIME_ZONE` — decides when a month starts/ends (default `Europe/Madrid`)

In development, put them in `backend/.env` (git-ignored; see `backend/.env.example`). Never commit keys.

### AI providers

- `LLM_PROVIDERS` — the order every AI task tries (default `local,claude,kimi,deepseek,gemini,openai`); providers without a key/model are skipped
- `LLM_CHAT_PROVIDERS`, `LLM_RECEIPT_PROVIDERS` — optional: a different order for the assistant or for reading receipt photos (which needs models that see images)
- `ANTHROPIC_API_KEY`, `CLAUDE_MODEL` (default `claude-opus-5-5`), `CLAUDE_EFFORT` (`low\|medium\|high`, default `medium`)
- `CLAUDE_SONNET_MODEL` (default `claude-sonnet-5-5`), `CLAUDE_HAIKU_MODEL` (default `claude-haiku-5-5`) — same key; not in the default order, but can be picked in the assistant
- `KIMI_API_KEY`, `KIMI_MODEL`, `KIMI_BASE_URL` (default `https://api.moonshot.ai/v1`)
- `DEEPSEEK_API_KEY`, `DEEPSEEK_MODEL`
- `GEMINI_API_KEY`, `GEMINI_MODEL` (default `gemini-flash-latest`) — the free tier lets Google use what is sent to improve its products: demo data only
- `OPENAI_API_KEY`, `OPENAI_MODEL`
- `LOCAL_MODEL`, `OLLAMA_URL` (default `http://localhost:11434`) — any OpenAI-compatible local server, no key needed
- `LOCAL_MODELS=a,b` — several local models: the first is `local`, the others `local_2`, `local_3`… (pickable in the assistant)

Providers live in `backend/config/llm.yml`; add one there (Anthropic or any OpenAI-compatible API) without code changes.

**Local model with Ollama.** Tested on a 16 GB Mac: `qwen3.5:9b` (about 7.7 GB loaded) answers most questions
well, offers next steps and checks its work when challenged; it thinks before answering (10–30 s per round trip) and
pushes a 16 GB Mac into swap. Ollama's default context is 4096 tokens, which the prompt, tool definitions and a couple of
tool results overflow (Ollama then silently drops the start of the conversation), so create a variant with more:

```sh
printf 'FROM qwen3.5:9b\nPARAMETER num_ctx 16384\n' > /tmp/Modelfile
ollama create buckets-qwen35-9b -f /tmp/Modelfile   # same weights, no extra disk
```

Then in `backend/.env`: `LOCAL_MODELS=buckets-qwen35-9b` (and `local` in `LLM_PROVIDERS`). Its thinking comes
back separately from the answer; `LOCAL_REASONING_EFFORT=none` turns it off, ~15× faster but in our tests it then
skipped look-ups and invented numbers.

**Reviewing answers.** With `LLM_TRANSCRIPTS=1` (development only), each question is appended to
`backend/log/llm_transcripts.log` as one JSON line: the conversation, every tool call with its input and result, and the
answer. Request parameters named `content` are filtered from the Rails log, so conversations are otherwise never logged.
