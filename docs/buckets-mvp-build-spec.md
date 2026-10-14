# Buckets — Build Specification & Plan
## AI-powered conversational budgeting app — MVP build document

**Version:** 1.0 (MVP spec)
**Date:** 2026-10-13
**Purpose:** This document is the complete specification for building the MVP. An AI coding agent (Kimi Code) should implement features in the order defined in "Build Order", verifying each section's acceptance criteria before moving on.

---

## 1. Product Summary

A personal/household budgeting app where the user never has to learn the app's UI to configure it. Setup and adjustments happen through a natural-language conversation with an AI (text in MVP, voice later); the AI proposes a full budget configuration which the user **reviews and confirms before anything is saved**. Manual editing of every single setting exists in parallel — the user is never forced to trust the AI's interpretation.

Core concepts the app manages:

- **Income** — multiple sources, each with an *expected* amount per month and a *real* amount entered when money arrives.
- **Expenses** — manually entered in MVP, auto-categorized (rule-based: remembered merchants), user-adjustable.
- **Buckets** — the heart of the app. Expected monthly income is split into named allowances ("Rent", "Groceries", "Trip to Japan"). Each bucket shows allocated vs. spent: on track / too low / too high.
- **Loans** — simple tracking with payoff simulation.
- **Month-end flow** — summary of surplus/shortfall, user decides what happens to leftovers.

---

## 2. Locked-in Technical Decisions

Do not deviate from these without explicit user approval:

| Decision | Value |
|---|---|
| Backend | Ruby on Rails 8, **API-only mode** |
| Frontend | Vue 3 SPA (Vite), mobile-first, **fully separate repo/app** consuming the API |
| Database | **PostgreSQL** (via Homebrew or Docker on the M4 MacBook Pro) |
| Auth | Rails 8 built-in authentication generator (or Devise if preferred) |
| AI providers | Cloud = Anthropic API (Claude). Local = **Ollama** on the M4 (Llama 3.x / Qwen class) |
| LLM routing | Every AI task has a `provider: :cloud / :local` flag — config, not code forks |
| Users | **Multi-user + sharing from day one** via a Household model |
| Currency | **Cosmetic only** — per-user symbol setting (€ £ $ ¥). No exchange rates. All math in plain decimals. |
| Deployment | Local M4 MacBook Pro (production = `RAILS_ENV=production` on localhost). Personal use first. |
| Future-proofing | Pure API + pure Vue chosen so a native iOS app can consume the same API later |

### Money handling
- All monetary values stored as `decimal(12,2)`, never float.
- No currency conversion anywhere. The currency symbol is a user display setting rendered after amounts.

---

## 3. Data Model

Build these models and migrations. Associations are the core; validations reasonable and server-side.

```
User
  email, password_digest
  display_name
  currency_symbol          string, default "€"  # cosmetic only
  belongs_to :household
  has_many :income_sources
  has_many :expenses (via household for shared, see below)

Household
  name
  has_many :users
  has_many :income_sources
  has_many :expenses
  has_many :categories
  has_many :buckets
  has_many :loans
  has_many :months

Month                              # the period everything hangs off
  household_id
  year, month                      # integers; unique per household
  status: open | closed            # closed = month-end flow completed

IncomeSource
  household_id
  name                             # "Main job", "Freelance"
  expected_amount                  decimal(12,2)
  has_many :income_entries

IncomeEntry                        # the REAL amount received, per source per month
  income_source_id
  month_id
  real_amount                      decimal(12,2)
  (unique: income_source + month)

Expense
  household_id
  month_id
  category_id
  amount                           decimal(12,2)
  merchant                         string, nullable   # "Mercadona", "Netflix"
  note                             text, nullable
  spent_on                         date
  created_by_id                    user

Category
  household_id
  name                             # seeded list + user-defined
  kind: expense | income           # future-proof; MVP uses expense mostly

MerchantRule                       # rule-based auto-categorization
  household_id
  merchant_pattern                 # normalized lowercase match
  category_id

Bucket
  household_id
  name                             # "Rent", "Groceries", "Trip to Japan", "Emergency fund"
  kind: spending | savings
  monthly_allocation               decimal(12,2)  # target per month
  rollover_policy                  enum: rollover | absorb | reset   # what happens to leftovers (see 4.4)

BucketAllocation                   # how much of a specific month's income actually went to a bucket
  bucket_id
  month_id
  allocated_amount                 decimal(12,2)  # may differ from monthly_allocation after user adjustments
  (unique: bucket + month)

Loan
  household_id
  name
  total_amount                     decimal(12,2), nullable
  monthly_payment                  decimal(12,2)  # MANDATORY
  total_months                     integer, nullable
  start_date                       date
  extra_payments                   jsonb, default {}   # { "2026-10": 1000.00 } manual extra payments log

LlmTask (config table, or YAML config — either fine)
  key                              # "initial_config", "merchant_categorize", "nl_expense", "income_change"
  provider: cloud | local
  model                            string, nullable (default per provider)
  enabled                          boolean
```

### Seeds
Seed categories per household on creation: Groceries, Rent/Housing, Utilities, Transport, Leisure, Health, Subscriptions, Dining out, Other. Also create the household's first open `Month` for the current calendar month.

---

## 4. Feature Specifications (MVP)

### 4.1 Auth & Sharing
- Register / login / logout (session or token — token preferred, since iOS app will reuse the API; use Rails 8 token auth or `has_secure_token`).
- On registration, user creates or joins a `Household`. A household has an invite code (simple random string) another user can enter to join.
- Roles: `owner` / `member` (minimal; owner can manage household name and members).
- **Everything financial is scoped to the household.** Authorization check on every controller: current_user.household == resource.household.

### 4.2 Income (expected vs. real)
- CRUD for income sources (name + expected_amount).
- Per month, per source: an `IncomeEntry` for the real amount.
- **Flow when real ≠ expected:** show a prompt with the difference and three options:
  1. Redistribute buckets automatically (AI proposes reallocation → confirm screen → apply)
  2. Adjust manually (take user to bucket editing)
  3. Leave surplus/shortfall outside the calculation
- **When the user edits an income source's expected amount:** one-tap question — *"Make this the new expected amount?"* (Yes sets it; No leaves history untouched).

### 4.3 Expenses
- Manual entry: amount, merchant, note, category, date (default today).
- **Auto-categorization (rule-based in MVP):** on save, normalize merchant (lowercase, strip), look up `MerchantRule`; if found, pre-fill category (still editable). After the user saves an expense with a category, offer one-tap "Always categorize 'Mercadona' as Groceries?" → creates the rule.
- Expense list grouped by month, filterable by category; simple totals per category per month.
- User can edit/reassign category anytime (and optionally update the merchant rule).

### 4.4 Buckets (core feature)
- CRUD for buckets: name, kind (spending/savings), monthly_allocation, rollover_policy.
- **Month allocation view:** expected income (sum of income sources) at top; buckets below with their allocation; bar/percentage showing how much of expected income is allocated (allocated should ideally equal expected income — show "unallocated €X" if not).
- **Status per bucket per month:** allocated vs. sum of that month's expenses in related category/categories → `on_track` / `over` / `under`. (MVP mapping: a bucket can be linked to one or more categories — keep a simple `bucket_id` optional foreign key on `Category`, or a join table if trivial. If unlinked, bucket status is manual.)
- **Rollover on month open:** when a new month is created, apply each bucket's leftover per its `rollover_policy`:
  - `rollover`: leftover carries into the new month's BucketAllocation
  - `absorb`: leftover moves into a designated savings bucket (or "Unallocated" if none)
  - `reset`: leftover disappears from allocation (still visible in history)

### 4.5 Month-end summary flow
When the user closes a month (or opens the app in a new calendar month):
1. Summary screen: per bucket — allocated, spent, leftover/shortfall; total income expected vs. real; total spent.
2. If any bucket has leftover or shortfall, or income real ≠ expected: ask the user how to handle it (per bucket: rollover / absorb / adjust allocation; for income: options from 4.2).
3. Optionally: AI-generated one-paragraph insight ("You overspent Groceries by €80 three months in a row — consider raising that bucket to €X.") — cloud LLM, confirm-only, nothing auto-applied.
4. Confirm → month marked `closed`, new month created with applied policies.

### 4.6 Loans (simple, as specified)
- Fields: name, monthly_payment (**mandatory**), total_amount (optional), total_months (optional), start_date.
- List shows progress: months elapsed (or estimated from payments), estimated remaining.
- **Simulation endpoint:** given a loan + hypothetical extra payment this month → returns new payoff date and months saved. Logic: remaining = (total_amount − paid_so_far) if total known, else remaining_months = total_months − elapsed; recompute months to finish with monthly_payment + extra vs. monthly_payment. No interest math in MVP.

### 4.7 AI Configuration (cloud LLM, confirm-before-apply)
- **Endpoint:** user sends free-text description (their financial situation, goals, spendings) → cloud LLM (Claude) returns a **structured JSON proposal**: income sources (name, expected), buckets (name, allocation, kind), loans, suggested categories.
- **UI:** renders the proposal as an editable review screen (every field editable, items deletable) → "Apply" persists it; "Cancel" discards. **Nothing is saved without explicit confirmation.**
- This same mechanism powers the "redistribute buckets automatically" option in 4.2/4.5 — one generic `AIProposal → review → apply` pipeline; the prompt differs per task.
- Prompts must instruct the model to return strict JSON matching a schema (define schemas in code, validate server-side before sending to UI).

### 4.8 LLM Abstraction Layer
Implement from day one:

```ruby
# app/services/llm/client.rb
class Llm::Client
  def self.complete(task_key, prompt, schema: nil)
    task  = LlmTask.find_by(key: task_key)
    provider = task&.provider == "local" ? Llm::OllamaProvider : Llm::AnthropicProvider
    provider.complete(prompt: prompt, model: task&.model, schema: schema)
  end
end
```

- `Llm::AnthropicProvider` — calls Anthropic Messages API; env var `ANTHROPIC_API_KEY`; response parsed, JSON schema enforced.
- `Llm::OllamaProvider` — calls Ollama at `OLLAMA_URL` (default `http://localhost:11434`); `ollama pull llama3.1` documented in README.
- Config seeds (all cloud in MVP except as noted):
  - `initial_config` → cloud
  - `income_change_redistribution` → cloud
  - `monthly_insight` → cloud
  - `merchant_categorize` → **local** (flag exists; may stay unused until v1.0)
  - `nl_expense` → local flag (unused in MVP, exists in code)
- Every call logs: task, provider, latency, tokens (if available), success/failure — for deciding later which tasks to move local.

### 4.9 Frontend (Vue 3, mobile-first)
- Vite + Vue 3 + Pinia + Vue Router. No UI framework mandated — keep it lightweight; hand-rolled CSS or Pico/Bulma-level utility. Mobile-first = design for 375px width first, desktop is secondary.
- Views: Login/Register, Dashboard (current month: income vs real, buckets status, quick-add expense), Expenses (list + add), Buckets (allocation view), Loans (+ simulation), AI Setup (chat-style input → proposal review), Month-end summary, Settings (currency symbol, household, income sources, categories).
- Quick-add expense must be reachable in ≤2 taps from anywhere.

---

## 5. Build Order

Implement strictly in this order. Each step lists its acceptance criteria — do not proceed until they pass.

**Step 1 — Rails API skeleton + Postgres + auth + households**
- `rails new buckets_api --api -d postgresql`
- Rails 8 auth generator; User, Household, membership with role; invite-code join flow.
- ✅ AC: register → creates user + household; second user joins via invite code; token auth works from curl; all API endpoints scoped/authorized to household.

**Step 2 — Month model + Income (expected vs real)**
- Month auto-created for current calendar month on household creation; endpoints: income sources CRUD, income entries per month, diff endpoint (expected vs real per source + total).
- ✅ AC: create 2 income sources with expected amounts; enter real amounts (one different from expected); API returns diff; editing expected amount flags `pending_expected_update` for the yes/no prompt.

**Step 3 — Expenses + categories + merchant rules**
- CRUD; seeds on household creation; merchant-rule lookup on create; rule creation offer after manual assignment.
- ✅ AC: add "Mercadona 40.50" categorized Groceries; next "Mercadona" expense pre-fills Groceries; user can override and optionally update the rule; monthly totals per category correct.

**Step 4 — Buckets + allocation + status**
- Bucket CRUD with policies; category→bucket link; allocation per month; status calculation; unallocated amount display.
- ✅ AC: allocate full expected income across 4 buckets; add expenses; each bucket shows correct on_track/over/under with correct amounts.

**Step 5 — Month-end flow**
- Close month endpoint; summary payload; per-bucket leftover handling; rollover/absorb/reset execution on new month creation; AI insight paragraph (cloud, logged).
- ✅ AC: close October with leftovers → November opens with policies applied; shortfall bucket prompts adjustment; insight renders.

**Step 6 — Loans + simulation**
- Loan CRUD; progress; simulation endpoint as specified.
- ✅ AC: loan €5,000, €200/month → simulating €1,000 extra this month returns correct new end date and months saved (verify arithmetic with a test).

**Step 7 — LLM abstraction + AI setup pipeline**
- Providers, LlmTask seeds, logging; `initial_config` endpoint with JSON schema validation; generic proposal→review→apply endpoints.
- ✅ AC: send "I earn 2000 from my job and 400 freelancing, rent is 700, I want to save 300/month for a trip" → proposal JSON contains both income sources and sensible buckets; apply persists everything; cancel persists nothing; direct API call with garbage input returns 422, no partial writes.

**Step 8 — Vue SPA**
- Steps 1–7 consumed via API; build views in the order: auth → dashboard → quick-add expense → expenses → buckets → loans → AI setup → month-end → settings.
- ✅ AC: full MVP flow works end-to-end in a mobile-width browser: register → AI setup → confirm → log expenses → close month → see November.

**Step 9 — Hardening**
- Model/request specs for money math (especially loan simulation and rollover policies); README with setup (including Ollama install/pull commands and env vars); production boot on the M4.

---

## 6. Roadmap (post-MVP, for context — do NOT build now)

**v1.0** — CSV bank import + parsing; local LLM categorization via Ollama; natural-language expense entry ("12.50 coffee"); recurring expenses; reminders (month-end ready, loan due); smarter insights.

**v2.0** — Native iOS app (same API); true bank sync via Open Banking aggregator; full loan amortization (interest, snowball/avalanche); forecasting; advanced sharing (split expenses, personal vs shared buckets); deeper on-device AI.

---

## 7. Non-negotiables (from the product owner)

1. **Every AI action is proposal + explicit user confirmation. No exceptions.** Manual editing of everything always exists alongside AI.
2. **Multi-user household sharing is in the foundation**, not bolted on.
3. **Currency is a display symbol. Never do currency math.**
4. **The LLM provider is a per-task config flag.** Never hardcode cloud vs local in business logic.
5. Keep it a **simple app** — not a finance-rich companion. Resist feature creep beyond this document for the MVP.

---

## 8. Environment / Setup notes (M4 MacBook Pro)

- Postgres: `brew install postgresql@16` (or Docker) — dev + production on localhost.
- Ollama: `brew install ollama && ollama serve && ollama pull llama3.1` — required only when local tasks are enabled.
- Env vars: `ANTHROPIC_API_KEY`, `OLLAMA_URL` (default http://localhost:11434), `DATABASE_URL`.
- Rails API on port 3000, Vue dev server on 5173 with proxy to API. Production: build Vue to static, serve via `rails s -e production` (or a tiny static server) on localhost.
