<script setup>
import { onMounted } from 'vue'
import { useExpensesStore } from '@/stores/expenses'
import { useAction } from '@/composables/useAction'
import { bucketClass } from '@/utils/colors'
import ConfirmButton from './ConfirmButton.vue'
import EditableAmount from './EditableAmount.vue'

const expenses = useExpensesStore()
const { error, run } = useAction()

onMounted(() => run(() => expenses.loadRecurring()))

// "Fixed expenses · Subscriptions #tv #family"
function details(item) {
  return [`${item.bucket_name} · ${item.category_name}`, ...item.tags.map((t) => `#${t}`)].join(' ')
}
</script>

<template>
  <section class="card" aria-labelledby="recurring-title">
    <h2 id="recurring-title">Repeating expenses</h2>
    <p class="muted">
      Each new month starts with these as expected. Changes apply from next month.
    </p>

    <p v-if="expenses.recurring.length === 0" class="muted">
      Nothing repeats yet. Tick "Repeats every month" when adding an expense.
    </p>
    <ul v-else class="rows">
      <li
        v-for="item in expenses.recurring"
        :key="item.id"
        class="row colored-row"
        :class="bucketClass(item.bucket_color)"
      >
        <div class="row-head">
          <span class="row-name">{{ item.description }}</span>
          <ConfirmButton
            label="Stop"
            :prompt="`Stop repeating ${item.description}?`"
            confirm-label="Stop"
            @confirm="run(() => expenses.stopRecurring(item.id))"
          />
        </div>
        <div class="row-amounts">
          <span class="expense-meta">{{ details(item) }}</span>
          <EditableAmount
            :value="item.amount"
            :label="`${item.description} monthly amount`"
            @save="(value) => run(() => expenses.updateRecurring(item.id, { amount: value }))"
          />
        </div>
      </li>
    </ul>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
  </section>
</template>
