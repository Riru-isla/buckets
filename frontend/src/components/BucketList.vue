<script setup>
import { onMounted, ref, watch } from 'vue'
import { useBudgetStore } from '@/stores/budget'
import { useAssistantStore } from '@/stores/assistant'
import { useAction } from '@/composables/useAction'
import { bucketClass } from '@/utils/colors'
import { isZero, parseAmount, percentage } from '@/utils/money'
import ColorPicker from './ColorPicker.vue'
import ConfirmButton from './ConfirmButton.vue'
import EditableAmount from './EditableAmount.vue'
import MoneyText from './MoneyText.vue'
import PrefillNote from './PrefillNote.vue'

const props = defineProps({ month: { type: Object, required: true } })

const budget = useBudgetStore()
const assistant = useAssistantStore()
const { busy, error, run } = useAction()
const prefilled = ref(false)

const name = ref('')
const amount = ref('')
const kind = ref('spending')
// Bucket whose color swatches are open (one at a time).
const pickingColorFor = ref(null)

async function changeColor(allocation, color) {
  pickingColorFor.value = null
  await run(() => budget.updateBucket(allocation.bucket_id, { color }))
}

// The assistant can fill in "Add bucket" (the user adds it).
onMounted(applyPrefill)
watch(() => assistant.prefill, applyPrefill)

function applyPrefill() {
  const prefill = assistant.takePrefill('bucket')
  if (!prefill) return
  name.value = prefill.values.name ?? ''
  amount.value = prefill.values.monthly_amount?.replace('.', ',') ?? ''
  kind.value = prefill.values.kind === 'savings' ? 'savings' : 'spending'
  error.value = ''
  prefilled.value = true
}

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
    prefilled.value = false
    assistant.stepSaved('bucket')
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
      <li
        v-for="allocation in month.allocations"
        :key="allocation.id"
        class="row colored-row"
        :class="bucketClass(allocation.bucket_color)"
      >
        <div class="row-head">
          <span class="row-name">
            <button
              type="button"
              class="color-dot"
              :aria-label="`Change color of ${allocation.bucket_name}`"
              :aria-expanded="pickingColorFor === allocation.bucket_id ? 'true' : 'false'"
              @click="
                pickingColorFor =
                  pickingColorFor === allocation.bucket_id ? null : allocation.bucket_id
              "
            ></button>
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
        <ColorPicker
          v-if="pickingColorFor === allocation.bucket_id"
          :model-value="allocation.bucket_color"
          :label="`Color of ${allocation.bucket_name}`"
          @update:model-value="(color) => changeColor(allocation, color)"
        />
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
          <span class="share">
            {{ Math.round(share(allocation)) }}% of income
            <template v-if="!isZero(allocation.carried_over)">
              · incl. <MoneyText :amount="allocation.carried_over" signed /> carried over
            </template>
          </span>
        </div>
        <div class="bar thin" aria-hidden="true">
          <span class="bar-fill" :style="{ width: `${share(allocation)}%` }"></span>
        </div>
      </li>
    </ul>

    <PrefillNote v-if="prefilled" save="Add bucket" />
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
