<script setup>
import { computed } from 'vue'
import MoneyText from './MoneyText.vue'
import { isNegative, isZero, percentage } from '@/utils/money'

const props = defineProps({ month: { type: Object, required: true } })

const allocatedShare = computed(() =>
  percentage(props.month.total_allocated, props.month.expected_income),
)
const status = computed(() => {
  if (isZero(props.month.expected_income)) return 'empty'
  if (isNegative(props.month.unallocated)) return 'over'
  if (isZero(props.month.unallocated)) return 'balanced'
  return 'under'
})
</script>

<template>
  <section class="card summary" aria-label="Month summary">
    <dl class="summary-grid">
      <div>
        <dt>Expected income</dt>
        <dd><MoneyText :amount="month.expected_income" /></dd>
      </div>
      <div>
        <dt>Received so far</dt>
        <dd><MoneyText :amount="month.real_income" /></dd>
      </div>
      <div>
        <dt>In buckets</dt>
        <dd><MoneyText :amount="month.total_allocated" /></dd>
      </div>
      <div>
        <dt>Unallocated</dt>
        <dd><MoneyText :amount="month.unallocated" /></dd>
      </div>
    </dl>

    <div
      class="bar"
      role="progressbar"
      aria-label="Share of expected income in buckets"
      :aria-valuenow="Math.round(allocatedShare)"
      aria-valuemin="0"
      aria-valuemax="100"
    >
      <span class="bar-fill" :class="status" :style="{ width: `${allocatedShare}%` }"></span>
    </div>

    <p class="summary-status" :class="status">
      <template v-if="status === 'empty'"
        >Add your income to start splitting it into buckets.</template
      >
      <template v-else-if="status === 'over'">
        Your buckets add up to more than you expect to earn.
      </template>
      <template v-else-if="status === 'balanced'">Every bit of income has a bucket.</template>
      <template v-else>
        <MoneyText :amount="month.unallocated" /> is not in any bucket yet.
      </template>
    </p>
  </section>
</template>
