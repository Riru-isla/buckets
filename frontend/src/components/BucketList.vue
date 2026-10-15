<script setup>
import { ref } from 'vue'
import { useBudgetStore } from '@/stores/budget'
import { useAction } from '@/composables/useAction'
import { parseAmount, percentage } from '@/utils/money'
import ConfirmButton from './ConfirmButton.vue'
import EditableAmount from './EditableAmount.vue'

const props = defineProps({ month: { type: Object, required: true } })

const budget = useBudgetStore()
const { busy, error, run } = useAction()

const name = ref('')
const amount = ref('')
const kind = ref('spending')

function share(allocation) {
  return percentage(allocation.amount, props.month.expected_income)
}

async function add() {
  const monthly = parseAmount(amount.value)
  if (!name.value.trim() || monthly === null) {
    error.value = 'Give the bucket a name and a monthly amount.'
    return
  }
  const added = await run(() =>
    budget.createBucket({ name: name.value.trim(), monthly_amount: monthly, kind: kind.value }),
  )
  if (added) {
    name.value = ''
    amount.value = ''
    kind.value = 'spending'
  }
}
</script>

<template>
  <section class="card" aria-labelledby="buckets-title">
    <h2 id="buckets-title">Buckets</h2>

    <p v-if="month.allocations.length === 0" class="muted">
      Split your income into buckets, e.g. Savings, Fixed expenses and Day to day.
    </p>

    <ul class="rows">
      <li v-for="allocation in month.allocations" :key="allocation.id" class="row">
        <div class="row-head">
          <span class="row-name">
            {{ allocation.bucket_name }}
            <span v-if="allocation.kind === 'savings'" class="tag">Savings</span>
          </span>
          <ConfirmButton
            label="Remove"
            :prompt="`Remove ${allocation.bucket_name}?`"
            confirm-label="Remove"
            @confirm="run(() => budget.archiveBucket(allocation.bucket_id))"
          />
        </div>
        <div class="row-amounts">
          <div class="amount-field">
            <span class="amount-label">Per month</span>
            <EditableAmount
              :value="allocation.amount"
              :label="`${allocation.bucket_name} monthly amount`"
              @save="
                (value) =>
                  run(() => budget.updateBucket(allocation.bucket_id, { monthly_amount: value }))
              "
            />
          </div>
          <span class="share">{{ Math.round(share(allocation)) }}% of income</span>
        </div>
        <div class="bar thin" aria-hidden="true">
          <span
            class="bar-fill"
            :class="allocation.kind"
            :style="{ width: `${share(allocation)}%` }"
          ></span>
        </div>
      </li>
    </ul>

    <form class="add-form" @submit.prevent="add">
      <input
        v-model="name"
        aria-label="New bucket name"
        placeholder="e.g. Day to day"
        maxlength="50"
      />
      <input
        v-model="amount"
        aria-label="New bucket monthly amount"
        placeholder="Amount"
        inputmode="decimal"
      />
      <select v-model="kind" aria-label="New bucket type">
        <option value="spending">Spending</option>
        <option value="savings">Savings</option>
      </select>
      <button type="submit" :disabled="busy">Add bucket</button>
    </form>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
  </section>
</template>
