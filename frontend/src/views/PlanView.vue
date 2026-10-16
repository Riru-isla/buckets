<script setup>
import { computed, onMounted } from 'vue'
import { useBudgetStore } from '@/stores/budget'
import { useAction } from '@/composables/useAction'
import { monthLabel, nextMonthName } from '@/utils/dates'
import BucketList from '@/components/BucketList.vue'
import CategoryList from '@/components/CategoryList.vue'
import CloseMonth from '@/components/CloseMonth.vue'
import IncomeList from '@/components/IncomeList.vue'
import RecurringList from '@/components/RecurringList.vue'
import MonthSummary from '@/components/MonthSummary.vue'

const budget = useBudgetStore()
const { error, run } = useAction()

onMounted(() => run(() => budget.loadCurrentMonth()))

const month = computed(() => budget.month)
</script>

<template>
  <main class="page wide">
    <p v-if="error" class="form-error" role="alert">Couldn't load this month: {{ error }}</p>
    <template v-else-if="month">
      <header class="page-header">
        <p class="eyebrow">Plan</p>
        <h1>{{ monthLabel(month) }}</h1>
      </header>

      <p v-if="month.needs_closing" class="banner" role="status">
        {{ monthLabel(month) }} is over. Close it below to start {{ nextMonthName(month) }}.
      </p>

      <MonthSummary :month="month" />
      <div class="plan-grid">
        <IncomeList :month="month" />
        <BucketList :month="month" />
        <RecurringList />
        <CategoryList />
        <CloseMonth :month="month" />
      </div>
    </template>
    <p v-else class="muted">Loading…</p>
  </main>
</template>
