<script setup>
import { computed, onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { useBudgetStore } from '@/stores/budget'
import { useExpensesStore } from '@/stores/expenses'
import { useSavingsStore } from '@/stores/savings'
import { useAction } from '@/composables/useAction'
import { monthLabel, nextMonthName, periodLabel } from '@/utils/dates'
import { bucketClass } from '@/utils/colors'
import { isZero } from '@/utils/money'
import BucketPanel from '@/components/BucketPanel.vue'
import MoneyText from '@/components/MoneyText.vue'

const budget = useBudgetStore()
const expenses = useExpensesStore()
const savings = useSavingsStore()
const { error, run } = useAction()

const carousel = ref(null)
const active = ref(0)

onMounted(() =>
  run(() => Promise.all([budget.loadCurrentMonth(), expenses.load(), savings.load()])),
)

const month = computed(() => budget.month)
const expensesByBucket = computed(() => Object.groupBy(expenses.list, (e) => e.bucket_id))

// Jump to a bucket's panel from the name chips (handy where you can't swipe).
function show(index) {
  active.value = index
  carousel.value.children[index].scrollIntoView({
    behavior: 'smooth',
    block: 'nearest',
    inline: 'start',
  })
}

// Keep the highlighted chip in sync while swiping.
function onScroll() {
  const el = carousel.value
  const panelWidth = el.scrollWidth / el.children.length
  active.value = panelWidth > 0 ? Math.round(el.scrollLeft / panelWidth) : 0
}
</script>

<template>
  <main class="page wide home">
    <p v-if="error" class="form-error" role="alert">Couldn't load this month: {{ error }}</p>
    <template v-else-if="month">
      <header class="page-header">
        <p class="eyebrow">{{ periodLabel(month) }}</p>
        <h1><MoneyText :amount="month.left_to_spend" /> left</h1>
        <p class="muted">
          of <MoneyText :amount="month.total_allocated" /> in your buckets<template
            v-if="!isZero(month.total_expected_expenses)"
          >
            · <MoneyText :amount="month.total_expected_expenses" /> still expected</template
          >
        </p>
        <RouterLink v-if="savings.balance !== null" to="/savings" class="savings-link">
          Savings fund: <MoneyText :amount="savings.balance" />
        </RouterLink>
      </header>

      <RouterLink v-if="month.needs_closing" :to="`/months/${month.id}/close`" class="banner">
        {{ monthLabel(month) }} is over. Review it and start {{ nextMonthName(month) }}.
      </RouterLink>

      <p v-if="month.allocations.length === 0" class="card muted">
        No buckets yet. <RouterLink to="/plan">Set up your income and buckets</RouterLink> to get
        started.
      </p>
      <template v-else>
        <nav
          class="bucket-tabs"
          :class="{ 'fits-desktop': month.allocations.length <= 3 }"
          aria-label="Buckets"
        >
          <button
            v-for="(allocation, index) in month.allocations"
            :key="allocation.id"
            type="button"
            class="bucket-tab"
            :class="[bucketClass(allocation.bucket_color), { active: index === active }]"
            :aria-current="index === active ? 'true' : undefined"
            @click="show(index)"
          >
            {{ allocation.bucket_name }}
          </button>
        </nav>
        <ul ref="carousel" class="carousel" @scroll.passive="onScroll">
          <li v-for="allocation in month.allocations" :key="allocation.id">
            <BucketPanel
              :allocation="allocation"
              :expenses="expensesByBucket[allocation.bucket_id]"
            />
          </li>
        </ul>
      </template>
    </template>
    <p v-else class="muted">Loading…</p>
  </main>
</template>
