<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { RouterLink, useRoute, useRouter } from 'vue-router'
import { useBudgetStore } from '@/stores/budget'
import { useExpensesStore } from '@/stores/expenses'
import { useAction } from '@/composables/useAction'
import { bucketClass } from '@/utils/colors'
import { monthLabel, nextMonthName } from '@/utils/dates'
import { isNegative, isZero } from '@/utils/money'
import MoneyText from '@/components/MoneyText.vue'

const route = useRoute()
const router = useRouter()
const budget = useBudgetStore()
const expenses = useExpensesStore()
const { busy, error, run } = useAction()

const loaded = ref(false)
// bucket_id -> { action: 'carry_over' | 'to_savings' | 'none', target: savings bucket_id }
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

function savingsFor(allocation) {
  return month.value.allocations.filter(
    (a) => a.kind === 'savings' && a.bucket_id !== allocation.bucket_id,
  )
}

// Leftovers go to savings when there is one, savings buckets keep theirs, and
// overspending is taken from next month's bucket. Repeating expenses come back
// on their own, so only one-off unpaid expenses move by default.
function setDefaults() {
  for (const allocation of month.value.allocations) {
    const savings = savingsFor(allocation)
    const toSavings =
      !isNegative(allocation.remaining) && allocation.kind !== 'savings' && savings.length > 0
    decisions[allocation.bucket_id] = {
      action: toSavings ? 'to_savings' : 'carry_over',
      target: savings[0]?.bucket_id ?? null,
    }
  }
  moveIds.value = unpaid.value.filter((e) => !e.repeats_monthly).map((e) => e.id)
}

function options(allocation) {
  const over = isNegative(allocation.remaining)
  const savings = savingsFor(allocation)
  const savingsName = savings.length === 1 ? savings[0].bucket_name : 'savings'
  return [
    {
      value: 'carry_over',
      label: over
        ? `Take it from ${next.value}'s ${allocation.bucket_name}`
        : `Carry it over to ${next.value}'s ${allocation.bucket_name}`,
    },
    ...(savings.length
      ? [
          {
            value: 'to_savings',
            label: over ? `Cover it from ${savingsName}` : `Move it to ${savingsName}`,
          },
        ]
      : []),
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
      .map((a) => {
        const action = data.get(`action-${a.bucket_id}`) ?? 'none'
        // The savings picker only exists when there is more than one savings bucket.
        const target = data.get(`target-${a.bucket_id}`) ?? savingsFor(a)[0]?.bucket_id
        return {
          bucket_id: a.bucket_id,
          action,
          target_bucket_id: action === 'to_savings' ? Number(target) : null,
        }
      }),
    move_expected_expense_ids: data.getAll('move').map(Number),
  }
}

async function submit(event) {
  const payload = readDecisions(event.target)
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
    <form v-else class="stack close-review" autocomplete="off" @submit.prevent="submit">
      <header class="page-header">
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
                v-model="decisions[allocation.bucket_id].action"
                type="radio"
                :name="`action-${allocation.bucket_id}`"
                :value="option.value"
              />
              {{ option.label }}
            </label>
            <select
              v-if="
                decisions[allocation.bucket_id].action === 'to_savings' &&
                savingsFor(allocation).length > 1
              "
              v-model="decisions[allocation.bucket_id].target"
              :name="`target-${allocation.bucket_id}`"
              aria-label="Savings bucket"
            >
              <option
                v-for="savings in savingsFor(allocation)"
                :key="savings.bucket_id"
                :value="savings.bucket_id"
              >
                {{ savings.bucket_name }}
              </option>
            </select>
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

      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <button type="submit" :disabled="busy">
        Close {{ monthLabel(month) }} and start {{ next }}
      </button>
    </form>
  </main>
</template>
