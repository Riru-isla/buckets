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

```bash
# Backend
cd backend
bundle install
bin/rails db:prepare
bin/rails s            # http://localhost:3000/api/v1/health

# Frontend (separate terminal)
cd frontend
npm install
npm run dev            # http://localhost:5173
```

## Environment variables

- `ANTHROPIC_API_KEY` — cloud LLM tasks
- `OLLAMA_URL` — local LLM tasks (default `http://localhost:11434`)
- `DATABASE_URL` — optional, overrides `config/database.yml`
