<script setup>
import { computed, ref } from 'vue'
import { useExpensesStore } from '@/stores/expenses'
import { useAction } from '@/composables/useAction'
import { todayISO } from '@/utils/dates'
import { parseAmount } from '@/utils/money'

// Confirms an expected expense: same amount with one tap, or the real one.
const props = defineProps({ expense: { type: Object, required: true } })
const emit = defineEmits(['done', 'cancel'])

const expenses = useExpensesStore()
const { busy, error, run } = useAction()

const amount = ref(props.expense.amount)
const spentOn = ref(todayISO())
const updateFuture = ref(false)

const parsed = computed(() => parseAmount(amount.value))
const amountChanged = computed(() => parsed.value !== null && parsed.value !== props.expense.amount)
const canUpdateFuture = computed(() => amountChanged.value && props.expense.repeats_monthly)

async function confirm() {
  if (parsed.value === null || Number(parsed.value) === 0) {
    error.value = 'Enter the amount you paid, e.g. 45,00'
    return
  }
  const paid = await run(async () => {
    await expenses.confirm(props.expense.id, { amount: parsed.value, spent_on: spentOn.value })
    if (canUpdateFuture.value && updateFuture.value) {
      await expenses.updateRecurring(props.expense.recurring_expense_id, { amount: parsed.value })
    }
  })
  if (paid) emit('done')
}
</script>

<template>
  <form
    class="pay-form"
    :aria-label="`Mark ${expense.description} as paid`"
    @submit.prevent="confirm"
  >
    <div class="pay-fields">
      <label>
        Amount paid
        <input v-model="amount" inputmode="decimal" autocomplete="off" />
      </label>
      <label>
        Date
        <input v-model="spentOn" type="date" required />
      </label>
    </div>
    <label v-if="canUpdateFuture" class="inline">
      <input v-model="updateFuture" type="checkbox" />
      Also use this amount from next month
    </label>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
    <div class="pay-actions">
      <button type="button" class="small secondary" @click="emit('cancel')">Cancel</button>
      <button type="submit" class="small" :disabled="busy">Confirm</button>
    </div>
  </form>
</template>
