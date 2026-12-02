# Buckets API (v1)

The JSON API behind the Vue app, versioned under `/api/v1` so a future iOS app can use it too.
In development, Vite proxies `/api` to the Rails server on port 3000.

## Authentication

Auth is JWT-based so web and a future iOS app share it:

- Access token: JWT, 15 min, sent as `Authorization: Bearer <token>`
- Refresh token: opaque, 30 days, rotated on every use (only a hash is stored)

## Endpoints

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

## Conventions

The month payload includes `expected_income`, `real_income`, `total_allocated` and `unallocated` (expected income − allocations), plus `total_spent`, `total_expected_expenses` and `left_to_spend`. Each allocation has `spent`, `expected`, `remaining` and `free` (remaining minus still-expected expenses).

Amounts are sent and returned as strings with 2 decimals (`"1000.00"`).

Errors always look like `{ "error": { "code", "message", "details"? } }`.

