# AI ideas (not built yet)

Notes from the Insights review (2026-10-18). The Insights page answers the quick
question at a glance ("am I spending more than last month?"); everything deeper
is better asked than charted. These ideas build on what already exists.

## 1. "Ask about your money" on the Insights page

A chat box under the quick summary. Examples:

- "Give me detailed information about the extra spending in Fixed expenses last month."
- "Why did Day to day go over budget in August?"
- "How much have I spent on #warhammer this year, and is it going up?"
- "Where could I cut 100 € a month without touching Warhammer?"

How it works:

- The AI gets the same structured data the page uses: the insights report
  (`GET /insights?month_id=`) for the months involved, plus the expense lists
  behind it (`GET /expenses?month_id=&category_id=&tag=`, `GET /tags/:id/expenses`).
  It answers from real numbers and names the expenses it is talking about.
- Built as tools the model can call (`get_insights(month)`, `list_expenses(filters)`,
  `list_months()`), so it only fetches what a question needs instead of
  receiving everything every time.
- Answers are text (with small tables when useful). No charts needed: the chat
  *is* the detail view.

## 2. Suggestions are proposals, never actions

Non-negotiable from the original spec: every AI action is a proposal the user
confirms. When an answer suggests a change, it comes with a review card:

- "Move 50 € a month from Day to day to Savings" -> [Review] -> bucket amounts, Apply/Cancel.
- "Stop repeating Spotify" -> shows the repeating expense -> Stop/Cancel.
- "Take 300 from savings and finance the rest of an iPhone at 200/month" ->
  the purchase form pre-filled -> Create/Cancel.

Nothing is saved until the user presses the button, and every field stays editable.

## 3. Setup assistant (from the original spec, step 7)

Describe your situation in plain words ("I earn 3000, rent is 650, I want to
save 700 a month...") and get a proposed setup: income, buckets, repeating
expenses, existing purchases. Same review screen: edit, then Apply or Cancel.

## 4. Month-end helper

At "Close <month>", an optional one-paragraph summary: what went well, what
went over and why, and a suggestion for next month (e.g. "Day to day was over
budget 2 of the last 3 months: raise it to 1100?"), as a proposal.

## Providers and privacy

- One `Llm::Client` with a provider per task (config, not code):
  Anthropic API by default, a local model through Ollama as an alternative.
- With the Anthropic API, the spending data in a question is sent to Anthropic.
  With Ollama it never leaves the Mac. The choice is per task (e.g. chat on the
  API, categorising on the local model).
- Needs `ANTHROPIC_API_KEY` (and optionally `OLLAMA_URL`) in the environment.
- Every call is logged (task, provider, latency, tokens, success) to decide
  later which tasks can move to the local model.

## Open questions for when we build it

- Chat history: keep conversations, or start fresh each time?
- Language: answer in the language the question is asked in?
- Limits: a monthly budget for API calls?
