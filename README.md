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

Run the backend tests with `cd backend && bin/rails test`.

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

Errors always look like `{ "error": { "code", "message", "details"? } }`.

## Environment variables

- `ANTHROPIC_API_KEY` — cloud LLM tasks
- `OLLAMA_URL` — local LLM tasks (default `http://localhost:11434`)
- `DATABASE_URL` — optional, overrides `config/database.yml`
