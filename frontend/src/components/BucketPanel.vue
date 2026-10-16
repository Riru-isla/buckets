<script setup>
import { computed } from 'vue'
import { RouterLink } from 'vue-router'
import { bucketClass } from '@/utils/colors'
import { isZero } from '@/utils/money'
import BucketMeter from './BucketMeter.vue'
import ExpenseRow from './ExpenseRow.vue'
import MoneyText from './MoneyText.vue'

const LATEST_COUNT = 5

const props = defineProps({
  allocation: { type: Object, required: true },
  // This bucket's expenses for the month, newest first (expected ones on top).
  expenses: { type: Array, default: () => [] },
})

const latest = computed(() => props.expenses.slice(0, LATEST_COUNT))
const hiddenCount = computed(() => props.expenses.length - latest.value.length)
</script>

<template>
  <article
    class="panel card"
    :class="bucketClass(allocation.bucket_color)"
    :aria-label="allocation.bucket_name"
  >
    <BucketMeter :allocation="allocation" :link="false" />

    <p v-if="!isZero(allocation.carried_over)" class="carried muted">
      Includes <MoneyText :amount="allocation.carried_over" signed /> carried over from last month
    </p>

    <dl class="panel-stats">
      <div>
        <dt>Spent</dt>
        <dd><MoneyText :amount="allocation.spent" /></dd>
      </div>
      <div>
        <dt>Expected</dt>
        <dd><MoneyText :amount="allocation.expected" /></dd>
      </div>
      <div>
        <dt>Free after expected</dt>
        <dd><MoneyText :amount="allocation.free" /></dd>
      </div>
    </dl>

    <h3>Latest expenses</h3>
    <p v-if="latest.length === 0" class="muted">Nothing here yet this month.</p>
    <ul v-else class="expense-list">
      <ExpenseRow v-for="expense in latest" :key="expense.id" :expense="expense" />
    </ul>

    <div class="panel-actions">
      <RouterLink :to="`/expenses/new?bucket=${allocation.bucket_id}`" class="button-link primary">
        + Add expense
      </RouterLink>
      <RouterLink :to="`/buckets/${allocation.bucket_id}`" class="see-all">
        {{ hiddenCount > 0 ? `See all ${expenses.length} expenses` : 'Open bucket' }}
      </RouterLink>
    </div>
  </article>
</template>
