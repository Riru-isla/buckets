<script setup>
import { computed } from 'vue'
import { RouterLink } from 'vue-router'
import { bucketClass } from '@/utils/colors'
import { isNegative, isZero, percentage } from '@/utils/money'
import MoneyText from './MoneyText.vue'

const props = defineProps({
  allocation: { type: Object, required: true },
  // Render as a link to the bucket's expenses.
  link: { type: Boolean, default: true },
})

// ok: fits, tight: fits now but not once expected expenses are paid, over: overspent
const state = computed(() => {
  if (isNegative(props.allocation.remaining)) return 'over'
  if (isNegative(props.allocation.free)) return 'tight'
  return 'ok'
})
const spentShare = computed(() =>
  state.value === 'over' ? 100 : percentage(props.allocation.spent, props.allocation.amount),
)
const expectedShare = computed(() =>
  Math.min(100 - spentShare.value, percentage(props.allocation.expected, props.allocation.amount)),
)
const overBy = computed(() => props.allocation.remaining.replace('-', ''))
</script>

<template>
  <component
    :is="link ? RouterLink : 'div'"
    :to="link ? `/buckets/${allocation.bucket_id}` : undefined"
    class="meter-card"
    :class="[state, bucketClass(allocation.bucket_color)]"
  >
    <div class="meter-head">
      <span class="row-name">
        {{ allocation.bucket_name }}
        <span v-if="allocation.kind === 'savings'" class="tag">Savings</span>
      </span>
      <MoneyText :amount="allocation.amount" class="muted" />
    </div>
    <div
      class="meter"
      role="meter"
      :aria-label="`${allocation.bucket_name} spent`"
      aria-valuemin="0"
      :aria-valuemax="Number(allocation.amount)"
      :aria-valuenow="Number(allocation.spent)"
    >
      <span class="meter-spent" :style="{ width: `${spentShare}%` }"></span>
      <span class="meter-expected" :style="{ width: `${expectedShare}%` }"></span>
    </div>
    <p class="meter-text">
      <strong v-if="state === 'over'" class="over-text"><MoneyText :amount="overBy" /> over</strong>
      <strong v-else><MoneyText :amount="allocation.remaining" /> left</strong>
      <span v-if="!isZero(allocation.expected)" class="muted">
        · <MoneyText :amount="allocation.expected" /> still expected
      </span>
    </p>
  </component>
</template>
