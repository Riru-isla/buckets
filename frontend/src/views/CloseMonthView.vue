<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { RouterLink, useRoute, useRouter } from 'vue-router'
import { useBudgetStore } from '@/stores/budget'
import { useExpensesStore } from '@/stores/expenses'
import { useAction } from '@/composables/useAction'
import { bucketClass } from '@/utils/colors'
import { monthLabel, nextMonthName, todayISO } from '@/utils/dates'
import { isNegative, isZero } from '@/utils/money'
import MoneyText from '@/components/MoneyText.vue'
import NextMonthPlan from '@/components/NextMonthPlan.vue'

const route = useRoute()
const router = useRouter()
const budget = useBudgetStore()
const expenses = useExpensesStore()
const { busy, error, run } = useAction()

const loaded = ref(false)
// bucket_id -> 'carry_over' | 'to_savings' | 'none'
const decisions = reactive({})
const moveIds = ref([])

const month = computed(() => budget.month)
const isCurrent = computed(() => month.value?.id === Number(route.params.id))
const next = computed(() => nextMonthName(month.value))
const unpaid = computed(() => expenses.list.filter((e) => e.status === 'expected'))

onMounted(async () => {
  const ok = await run(() =>
    Promise.all([budget.loadCurrentMonth(), expenses.load({ status: 'expected' })]),
  )
  if (ok) setDefaults()
  loaded.value = true
})

// Leftovers go to the savings fund and overspending is taken from next month's
// bucket. Repeating expenses come back on their own, so only one-off unpaid
// expenses move by default.
function setDefaults() {
  for (const allocation of month.value.allocations) {
    decisions[allocation.bucket_id] = isNegative(allocation.remaining) ? 'carry_over' : 'to_savings'
  }
  moveIds.value = unpaid.value.filter((e) => !e.repeats_monthly).map((e) => e.id)
}

function options(allocation) {
  const over = isNegative(allocation.remaining)
  return [
    {
      value: 'carry_over',
      label: over
        ? `Take it from ${next.value}'s ${allocation.bucket_name}`
        : `Carry it over to ${next.value}'s ${allocation.bucket_name}`,
    },
    {
      value: 'to_savings',
      label: over ? 'Cover it from your savings fund' : 'Move it to your savings fund',
    },
    { value: 'none', label: 'Leave it' },
  ]
}

// Builds the request from what is actually checked on screen rather than from
// component state: browsers can restore form fields on reload without telling
// Vue, and the user must get exactly what they see.
function readDecisions(form) {
  const data = new FormData(form)
  return {
    buckets: month.value.allocations
      .filter((a) => !isZero(a.remaining))
      .map((a) => ({
        bucket_id: a.bucket_id,
        action: data.get(`action-${a.bucket_id}`) ?? 'none',
      })),
    move_expected_expense_ids: data.getAll('move').map(Number),
  }
}

// Step 2: adjustments for the next month only, sent with the decisions.
const step = ref('leftovers') // 'leftovers' | 'plan'
const chosen = ref(null)
const preview = ref(null)
const savingsAfter = ref(null)
const plan = reactive({ buckets: {}, incomes: {}, newIncomes: [] })
// The next month starts when its paycheck arrived (it can be before the 1st).
const paidOn = ref(todayISO())

const existingSourceIds = computed(() => month.value.income_entries.map((e) => e.income_source_id))

function planPayload() {
  return {
    buckets: Object.entries(plan.buckets).map(([id, amount]) => ({
      bucket_id: Number(id),
      amount,
    })),
    incomes: Object.entries(plan.incomes).map(([id, amount]) => ({
      income_source_id: Number(id),
      expected_amount: amount,
    })),
    new_incomes: plan.newIncomes.map((i) => ({ name: i.name, expected_amount: i.amount })),
  }
}

async function refreshPreview() {
  const result = await budget.previewClose({
    ...chosen.value,
    paid_on: paidOn.value,
    plan: planPayload(),
  })
  preview.value = result.month
  savingsAfter.value = result.savings_balance
}

async function toPlan(event) {
  chosen.value = readDecisions(event.target)
  if (await run(refreshPreview)) step.value = 'plan'
}

// Applies a change and refreshes the preview; undoes it if the server refuses.
async function changePlan(apply, undo) {
  apply()
  if (!(await run(refreshPreview))) undo()
}

function setBucket(id, amount) {
  const before = plan.buckets[id]
  changePlan(
    () => (plan.buckets[id] = amount),
    () => (before === undefined ? delete plan.buckets[id] : (plan.buckets[id] = before)),
  )
}

function setIncome(id, amount) {
  const before = plan.incomes[id]
  changePlan(
    () => (plan.incomes[id] = amount),
    () => (before === undefined ? delete plan.incomes[id] : (plan.incomes[id] = before)),
  )
}

function addIncome(income) {
  changePlan(
    () => plan.newIncomes.push(income),
    () => plan.newIncomes.pop(),
  )
}

function setNewIncome(index, amount) {
  const before = plan.newIncomes[index].amount
  changePlan(
    () => (plan.newIncomes[index].amount = amount),
    () => (plan.newIncomes[index].amount = before),
  )
}

function removeIncome(index) {
  const [removed] = plan.newIncomes.splice(index, 1)
  // Removing can't make the plan invalid, so there's nothing to undo.
  changePlan(
    () => {},
    () => plan.newIncomes.splice(index, 0, removed),
  )
}

async function start() {
  const payload = { ...chosen.value, paid_on: paidOn.value, plan: planPayload() }
  if (await run(() => budget.closeMonth(payload))) router.push('/')
}
</script>

<template>
  <main class="page">
    <RouterLink to="/plan" class="back">← Plan</RouterLink>

    <p v-if="!loaded" class="muted">Loading…</p>
    <p v-else-if="!month" class="form-error" role="alert">Couldn't load this month: {{ error }}</p>
    <p v-else-if="!isCurrent" class="card muted">
      This month is already closed. <RouterLink to="/">Back to this month</RouterLink>
    </p>
    <!-- v-show keeps the choices on screen exactly as they were when going back. -->
    <form
      v-else
      v-show="step === 'leftovers'"
      class="stack close-review"
      autocomplete="off"
      @submit.prevent="toPlan"
    >
      <header class="page-header">
        <p class="eyebrow">Step 1 of 2</p>
        <h1>Close {{ monthLabel(month) }}</h1>
        <p class="muted">
          Decide what happens to what's left in each bucket. {{ next }} starts with your usual
          buckets and income.
        </p>
      </header>

      <section
        v-for="allocation in month.allocations"
        :key="allocation.id"
        class="card colored-row"
        :class="bucketClass(allocation.bucket_color)"
        :aria-label="allocation.bucket_name"
      >
        <h2>{{ allocation.bucket_name }}</h2>
        <p class="muted">
          Planned <MoneyText :amount="allocation.amount" /> · Spent
          <MoneyText :amount="allocation.spent" />
        </p>

        <p v-if="isZero(allocation.remaining)" class="leftover">Spent exactly as planned.</p>
        <template v-else>
          <p class="leftover" :class="{ over: isNegative(allocation.remaining) }">
            <template v-if="isNegative(allocation.remaining)">
              <MoneyText :amount="allocation.remaining.replace('-', '')" /> over budget
            </template>
            <template v-else><MoneyText :amount="allocation.remaining" /> left over</template>
          </p>
          <fieldset class="choice">
            <legend>What should happen?</legend>
            <label v-for="option in options(allocation)" :key="option.value" class="inline">
              <input
                v-model="decisions[allocation.bucket_id]"
                type="radio"
                :name="`action-${allocation.bucket_id}`"
                :value="option.value"
              />
              {{ option.label }}
            </label>
          </fieldset>
        </template>
      </section>

      <section v-if="unpaid.length" class="card" aria-labelledby="unpaid-title">
        <h2 id="unpaid-title">Not paid yet</h2>
        <p class="muted">
          Tick the ones you still expect to pay in {{ next }}. Repeating expenses come back on their
          own. The rest stay in {{ monthLabel(month) }} as never paid.
        </p>
        <label v-for="expense in unpaid" :key="expense.id" class="inline">
          <input v-model="moveIds" type="checkbox" name="move" :value="expense.id" />
          {{ expense.description }} · <MoneyText :amount="expense.amount" />
          <span v-if="expense.repeats_monthly" class="muted"> (monthly)</span>
        </label>
      </section>

      <p v-if="error && step === 'leftovers'" class="form-error" role="alert">{{ error }}</p>
      <button type="submit" :disabled="busy">Next: plan {{ next }} →</button>
    </form>

    <template v-if="step === 'plan'">
      <NextMonthPlan
        :preview="preview"
        :savings-after="savingsAfter"
        :existing-source-ids="existingSourceIds"
        :new-incomes="plan.newIncomes"
        :previous-name="monthLabel(month)"
        @set-income="setIncome"
        @set-new-income="setNewIncome"
        @add-income="addIncome"
        @remove-income="removeIncome"
        @set-bucket="setBucket"
      />
      <label class="card paycheck-date">
        When did the paycheck for {{ monthLabel(preview) }} arrive?
        <input v-model="paidOn" type="date" :min="month.opened_on" :max="todayISO()" />
        <span class="muted small-text">{{ monthLabel(preview) }} starts that day.</span>
      </label>
      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <div class="step-actions">
        <button type="button" class="secondary" @click="step = 'leftovers'">← Back</button>
        <button type="button" :disabled="busy" @click="start">
          Start {{ monthLabel(preview) }}
        </button>
      </div>
    </template>
  </main>
</template>
