<script setup>
import { computed, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { shortDate } from '@/utils/dates'
import MoneyText from './MoneyText.vue'
import PayExpenseForm from './PayExpenseForm.vue'

const props = defineProps({ expense: { type: Object, required: true } })

const paying = ref(false)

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
        v-if="expense.status === 'expected' && !paying"
        type="button"
        class="small"
        @click="paying = true"
      >
        Mark as paid
      </button>
    </div>
    <PayExpenseForm
      v-if="paying"
      :expense="expense"
      @done="paying = false"
      @cancel="paying = false"
    />
  </li>
</template>
