<script setup>
import { computed, onMounted } from 'vue'
import { RouterLink } from 'vue-router'
import { useBudgetStore } from '@/stores/budget'
import { useAction } from '@/composables/useAction'
import { monthLabel, nextMonthName } from '@/utils/dates'
import { isZero } from '@/utils/money'
import BucketMeter from '@/components/BucketMeter.vue'
import MoneyText from '@/components/MoneyText.vue'

const budget = useBudgetStore()
const { error, run } = useAction()

onMounted(() => run(() => budget.loadCurrentMonth()))

const month = computed(() => budget.month)
</script>

<template>
  <main class="page">
    <p v-if="error" class="form-error" role="alert">Couldn't load this month: {{ error }}</p>
    <template v-else-if="month">
      <header class="page-header">
        <p class="eyebrow">{{ monthLabel(month) }}</p>
        <h1><MoneyText :amount="month.left_to_spend" /> left</h1>
        <p class="muted">
          of <MoneyText :amount="month.total_allocated" /> in your buckets<template
            v-if="!isZero(month.total_expected_expenses)"
          >
            · <MoneyText :amount="month.total_expected_expenses" /> still expected</template
          >
        </p>
      </header>

      <RouterLink v-if="month.needs_closing" to="/plan" class="banner">
        {{ monthLabel(month) }} is over. Close it in Plan to start {{ nextMonthName(month) }}.
      </RouterLink>

      <p v-if="month.allocations.length === 0" class="card muted">
        No buckets yet. <RouterLink to="/plan">Set up your income and buckets</RouterLink> to get
        started.
      </p>
      <ul v-else class="meters">
        <li v-for="allocation in month.allocations" :key="allocation.id">
          <BucketMeter :allocation="allocation" />
        </li>
      </ul>
    </template>
    <p v-else class="muted">Loading…</p>
  </main>
</template>
