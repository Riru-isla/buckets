<script setup>
import { computed } from 'vue'
import { RouterLink } from 'vue-router'
import { useExpensesStore } from '@/stores/expenses'
import { useAction } from '@/composables/useAction'
import { shortDate } from '@/utils/dates'
import MoneyText from './MoneyText.vue'

const props = defineProps({ expense: { type: Object, required: true } })

// "Groceries · 16 Oct · monthly"
const meta = computed(() =>
  [
    props.expense.category_name,
    props.expense.spent_on && shortDate(props.expense.spent_on),
    props.expense.repeats_monthly && 'monthly',
  ]
    .filter(Boolean)
    .join(' · '),
)

const expenses = useExpensesStore()
const { busy, error, run } = useAction()
</script>

<template>
  <li class="expense-row" :class="expense.status">
    <RouterLink :to="`/expenses/${expense.id}`" class="expense-main">
      <span class="expense-description">{{ expense.description }}</span>
      <span class="expense-meta">{{ meta }}</span>
      <span v-if="expense.tags.length" class="chips">
        <span v-for="tag in expense.tags" :key="tag" class="chip">#{{ tag }}</span>
      </span>
    </RouterLink>
    <div class="expense-side">
      <MoneyText :amount="expense.amount" />
      <button
        v-if="expense.status === 'expected'"
        type="button"
        class="small"
        :disabled="busy"
        :aria-label="`Mark ${expense.description} as paid`"
        @click="run(() => expenses.confirm(expense.id))"
      >
        Paid
      </button>
    </div>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
  </li>
</template>
