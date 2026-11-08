# Buckets

AI-assisted conversational budgeting app. Split your monthly income into buckets
(e.g. savings / fixed expenses / day-to-day), track what's left in each, and decide
what to do with surpluses at month end.

## Structure

| Folder      | Stack                                   | Port |
|-------------|-----------------------------------------|------|
| `backend/`  | Rails 8 API-only + PostgreSQL           | 3000 |
| `frontend/` | Vue 3 + Vite + Pinia + Vue Router       | 5173 |

The API is versioned under `/api/v1` so a future iOS app can consume it too.
In development, Vite proxies `/api` to the Rails server.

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

## Production (on this Mac)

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

## API (v1)

Auth is JWT-based so web and a future iOS app share it:

- Access token: JWT, 15 min, sent as `Authorization: Bearer <token>`
- Refresh token: opaque, 30 days, rotated on every use (only a hash is stored)

| Method | Path | Auth | Notes |
|---|---|---|---|
| POST | `/api/v1/auth/register` | – | `email, password, display_name` + `household_name` (new household, owner) **or** `invite_code` (join, member) |
| POST | `/api/v1/auth/login` | – | `email, password` |
| POST | `/api/v1/auth/refresh` | – | `refresh_token` → new token pair |
| DELETE | `/api/v1/auth/logout` | ✓ | `refresh_token` → revoked |
| GET/PATCH | `/api/v1/me` | ✓ | `display_name`, `currency_symbol` (€ £ $ ¥) |
| GET/PATCH | `/api/v1/household` | ✓ | rename is owner-only; invite code only visible to owner |
| POST | `/api/v1/household/invite_code` | owner | regenerates the invite code |
| GET | `/api/v1/months` | ✓ | household months, newest first |
| GET | `/api/v1/months/current` | ✓ | open month + allocations; `needs_closing` once the calendar moves on |
| GET | `/api/v1/months/:id` | ✓ | |
| POST | `/api/v1/months/:id/close` | ✓ | closes it and returns the newly opened month (skipped months are not created) |
| PATCH | `/api/v1/months/:month_id/allocations/:id` | ✓ | `amount` — adjust one bucket for that month only |
| GET/POST | `/api/v1/buckets` | ✓ | `name, kind (spending\|savings), monthly_amount, color`; new buckets are allocated in the open month and get the next free color |
| GET/PATCH | `/api/v1/buckets/:id` | ✓ | also `position`; `apply_to_current_month` (default true) |
| DELETE | `/api/v1/buckets/:id` | ✓ | archives (soft delete), history is kept |
| GET/POST | `/api/v1/income_sources` | ✓ | `name, expected_amount`; new sources are added to the open month |
| GET/PATCH | `/api/v1/income_sources/:id` | ✓ | also `position`; `apply_to_current_month` (default true) |
| DELETE | `/api/v1/income_sources/:id` | ✓ | archives; keeps this month's entry if money was already received |
| PATCH | `/api/v1/months/:month_id/income_entries/:id` | ✓ | `real_amount` (null = not received yet), `expected_amount` (this month only) |
| GET/POST | `/api/v1/categories` | ✓ | households start with a default set; one category per expense |
| PATCH/DELETE | `/api/v1/categories/:id` | ✓ | rename/reorder; delete archives |
| GET/POST | `/api/v1/tags` | ✓ | `{ id, name, expenses_count }`, most used first |
| PATCH/DELETE | `/api/v1/tags/:id` | ✓ | rename everywhere (merges into an existing name); delete removes it from every expense |
| GET | `/api/v1/tags/:id/expenses` | ✓ | every expense with the tag, all months, newest first |
| GET | `/api/v1/expenses` | ✓ | open month by default; filters `month_id, bucket_id, category_id, status, tag` |
| POST | `/api/v1/expenses` | ✓ | `bucket_id, category_id, description, amount, status (confirmed\|expected), spent_on, note, tags[], repeats_monthly` |
| GET/PATCH/DELETE | `/api/v1/expenses/:id` | ✓ | only while the month is open |
| POST | `/api/v1/expenses/:id/confirm` | ✓ | mark an expected expense as paid (`amount`, `spent_on` optional) |
| GET | `/api/v1/expenses/suggestion?description=` | ✓ | bucket/category/tags used last time for that description |
| GET/PATCH/DELETE | `/api/v1/recurring_expenses(/:id)` | ✓ | monthly repeats; each new month gets an *expected* copy; delete stops repeating |
| GET | `/api/v1/savings` | ✓ | savings fund: `balance`, `set_aside` (in goals), `free`, `goals`, history |
| POST | `/api/v1/savings/movements` | ✓ | `kind: deposit\|withdrawal, amount, description, savings_goal_id` (into/out of a goal; without one, free savings) |
| POST | `/api/v1/savings/goals` | ✓ | `name, amount` (set aside now, from free savings), `target_amount` (optional); returns the fund |
| POST | `/api/v1/savings/goals/:id/move` | ✓ | `direction: add\|remove, amount` (positive): moves money from free savings into the goal or back out; the balance doesn't change |
| PATCH/DELETE | `/api/v1/savings/goals/:id` | ✓ | change what's set aside, the target or name; delete archives it and releases its money |
| GET | `/api/v1/insights[?month_id=]` | ✓ | a month vs the previous one and the usual (paid expenses only): totals, buckets, categories with trend, what changed and why, tags, month-by-month |
| GET/POST | `/api/v1/purchases` | ✓ | big things paid outright or in parts: `name, category_id, total_amount, monthly_amount, bucket_id, upfront{amount, source}, first_payment` |
| GET/PATCH/DELETE | `/api/v1/purchases/:id` | ✓ | with every payment; delete only while nothing is paid |
| POST | `/api/v1/purchases/:id/payments` | ✓ | extra payment from savings or elsewhere |
| GET | `/api/v1/purchases/:id/simulation?extra=` | ✓ | what an extra payment would change |
| GET | `/api/v1/receipts` | ✓ | receipt photos, newest first: `status` (reading, to_review, accepted, rejected, failed), `proposal` (expense values the model read), `model`, `error` |
| POST | `/api/v1/receipts` | ✓ | multipart `photo` (image, ≤ 15 MB) → `202`; an AI model reads it in the background (task `receipt`) |
| GET | `/api/v1/receipts/:id(/photo)` | ✓ | one receipt; `/photo` serves the image (only with the login) |
| POST | `/api/v1/receipts/:id/read` | ✓ | read again (to review or failed), optional `provider` to use another model → `202` |
| POST | `/api/v1/receipts/:id/reject` | ✓ | discards the proposal; deleted with its photo after 7 days (`deleted_on`), daily job; accepting is `POST /api/v1/expenses` with `receipt_id` |
| POST | `/api/v1/receipts/:id/restore` | ✓ | undoes a rejection (back to review) |
| DELETE | `/api/v1/receipts/:id` | ✓ | deletes a rejected receipt and its photo now; accepted receipts are deleted with their expense |
| GET | `/api/v1/assistant/providers` | ✓ | `{ providers: [{ name, model }] }`: the AI providers that can be picked: the fallback order first, then other configured ones |
| POST | `/api/v1/assistant/chat` | ✓ | `messages: [{role: user\|assistant, content}]` (1–20, alternating, ending with the question), optional `provider` asked first (others stay as fallbacks; `422 invalid_provider` if unknown) → `{ reply: { text, provider, model, action } }` (`action`: null, or `{ type: "prefill", form, path, values }` for the app to open that form filled in; the user always saves); 20 questions/minute per user; `503 ai_not_configured\|ai_unavailable` |

The month payload includes `expected_income`, `real_income`, `total_allocated` and `unallocated` (expected income − allocations), plus `total_spent`, `total_expected_expenses` and `left_to_spend`. Each allocation has `spent`, `expected`, `remaining` and `free` (remaining minus still-expected expenses).

Amounts are sent and returned as strings with 2 decimals (`"1000.00"`).

Errors always look like `{ "error": { "code", "message", "details"? } }`.

## Environment variables

- `DATABASE_URL` — optional, overrides `config/database.yml`
- `APP_TIME_ZONE` — decides when a month starts/ends (default `Europe/Madrid`)

In development, put them in `backend/.env` (git-ignored; see `backend/.env.example`). Never commit keys.

### AI assistant

The assistant answers questions about the household's money, and can fill in the app's forms (new purchase,
expense — also repeating ones —, income and bucket): the answer carries the values, the app opens its own form with
them, and only the user's click saves. For a guided setup ("I earn 3000, split it into…, I pay rent 650…") it plans
the steps once (income → buckets → repeating expenses) and the app opens each form in turn, to save or skip. The
assistant never starts on its own. It can only call a few read-only tools that query the
signed-in household's data (`app/services/assistant/tools.rb`); it has no access to the database, files or code beyond
that. Providers are tried in order, and the next one is used when one is down, rate limited or has a bad key. Only
metadata (provider, model, latency, tokens, error) is logged in `llm_calls`, never questions or answers.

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
