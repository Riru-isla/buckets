<script setup>
import { computed } from 'vue'
import { compareAmounts } from '@/utils/money'
import MoneyText from './MoneyText.vue'

const props = defineProps({
  label: { type: String, required: true },
  amount: { type: String, required: true },
  // Compared with this amount (e.g. last month), when given.
  versus: { type: String, default: null },
  versusLabel: { type: String, default: 'last month' },
  // Spending going down is good; income or savings going up is.
  upIsGood: { type: Boolean, default: false },
  // The usual amount (average of previous months), when known.
  usual: { type: String, default: null },
  note: { type: String, default: null },
})

// Only used when there is something to compare with (see the template).
const direction = computed(() => compareAmounts(props.amount, props.versus))
const tone = computed(() => {
  if (direction.value === 0) return 'neutral'
  return direction.value > 0 === props.upIsGood ? 'good' : 'bad'
})
const difference = computed(() => {
  const cents = Math.round((Number(props.amount) - Number(props.versus)) * 100)
  return (Math.abs(cents) / 100).toFixed(2)
})
</script>

<template>
  <div class="stat-tile">
    <span class="stat-label">{{ label }}</span>
    <span class="stat-value"><MoneyText :amount="amount" /></span>
    <span v-if="versus !== null" class="stat-delta" :class="tone">
      <template v-if="direction === 0">Same as {{ versusLabel }}</template>
      <template v-else>
        <span aria-hidden="true">{{ direction > 0 ? '▲' : '▼' }}&nbsp;</span>
        <MoneyText :amount="difference" /> {{ direction > 0 ? 'more' : 'less' }} than
        {{ versusLabel }}
      </template>
    </span>
    <span v-if="usual !== null" class="stat-note muted"
      >Usually around <MoneyText :amount="usual"
    /></span>
    <span v-if="note" class="stat-note muted">{{ note }}</span>
  </div>
</template>
