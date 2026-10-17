<script setup>
import { computed, ref } from 'vue'
import { bucketClass } from '@/utils/colors'
import { monthLabel } from '@/utils/dates'
import { isZero, parseAmount } from '@/utils/money'
import EditableAmount from './EditableAmount.vue'
import MoneyText from './MoneyText.vue'
import MonthSummary from './MonthSummary.vue'

// Step 2 of closing a month: the server's preview of the next month, editable
// for that month only. Changes are reported to the parent, which asks the
// server for a fresh preview.
const props = defineProps({
  preview: { type: Object, required: true },
  // Income sources that already exist (new ones only live in the plan for now).
  existingSourceIds: { type: Array, required: true },
  newIncomes: { type: Array, required: true },
  previousName: { type: String, required: true },
  // The savings fund once this close is applied.
  savingsAfter: { type: String, required: true },
})
const emit = defineEmits([
  'set-income',
  'set-new-income',
  'add-income',
  'remove-income',
  'set-bucket',
])

const label = computed(() => monthLabel(props.preview))
const existingEntries = computed(() =>
  props.preview.income_entries.filter((e) => props.existingSourceIds.includes(e.income_source_id)),
)

const name = ref('')
const amount = ref('')
const formError = ref('')

function add() {
  const expected = parseAmount(amount.value)
  if (!name.value.trim() || expected === null) {
    formError.value = 'Give the income a name and an expected amount.'
    return
  }
  formError.value = ''
  emit('add-income', { name: name.value.trim(), amount: expected })
  name.value = ''
  amount.value = ''
}
</script>

<template>
  <div class="stack next-month-plan">
    <header class="page-header">
      <p class="eyebrow">Step 2 of 2</p>
      <h1>Plan {{ label }}</h1>
      <p class="muted">
        Changes here are for {{ label }} only. Your usual amounts stay as they are in Plan.
      </p>
    </header>

    <MonthSummary :month="preview" />
    <p class="card savings-after">
      Savings fund after closing: <strong><MoneyText :amount="savingsAfter" /></strong>
    </p>

    <section class="card" aria-labelledby="plan-income-title">
      <h2 id="plan-income-title">Income</h2>
      <ul class="rows compact">
        <li v-for="entry in existingEntries" :key="entry.income_source_id" class="row-head">
          <span class="row-name">{{ entry.income_source_name }}</span>
          <EditableAmount
            :value="entry.expected_amount"
            :label="`${entry.income_source_name} expected in ${label}`"
            @save="(value) => emit('set-income', entry.income_source_id, value)"
          />
        </li>
        <li v-for="(income, index) in newIncomes" :key="income.name" class="row-head">
          <span class="row-name">{{ income.name }} <span class="tag">New</span></span>
          <span class="inline-actions">
            <EditableAmount
              :value="income.amount"
              :label="`${income.name} expected in ${label}`"
              @save="(value) => emit('set-new-income', index, value)"
            />
            <button
              type="button"
              class="link danger"
              :aria-label="`Remove ${income.name}`"
              @click="emit('remove-income', index)"
            >
              Remove
            </button>
          </span>
        </li>
      </ul>
      <form class="add-form" @submit.prevent="add">
        <input
          v-model="name"
          aria-label="New income name"
          placeholder="e.g. Freelance"
          maxlength="50"
        />
        <input
          v-model="amount"
          aria-label="New income expected amount"
          placeholder="Amount"
          inputmode="decimal"
        />
        <button type="submit">Add income</button>
      </form>
      <p v-if="formError" class="form-error" role="alert">{{ formError }}</p>
    </section>

    <section class="card" aria-labelledby="plan-buckets-title">
      <h2 id="plan-buckets-title">Buckets</h2>
      <ul class="rows">
        <li
          v-for="allocation in preview.allocations"
          :key="allocation.bucket_id"
          class="row colored-row"
          :class="bucketClass(allocation.bucket_color)"
        >
          <div class="row-head">
            <span class="row-name">{{ allocation.bucket_name }}</span>
            <EditableAmount
              :value="allocation.amount"
              :label="`${allocation.bucket_name} in ${label}`"
              @save="(value) => emit('set-bucket', allocation.bucket_id, value)"
            />
          </div>
          <p v-if="!isZero(allocation.carried_over)" class="carried muted">
            Includes <MoneyText :amount="allocation.carried_over" signed /> from {{ previousName }}
          </p>
        </li>
      </ul>
    </section>
  </div>
</template>
