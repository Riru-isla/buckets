<script setup>
import { computed } from 'vue'
import { useAuthStore } from '@/stores/auth'
import { formatWhole, subtractAmounts } from '@/utils/money'

// How much better or worse than a previous amount of spending, from your
// wallet's point of view: spending less is +X (kept), more is -X. Rounded to
// whole units; within 1 of each other counts as the same.
const props = defineProps({
  spent: { type: String, required: true },
  previous: { type: String, required: true },
  label: { type: String, default: 'last month' },
})

const auth = useAuthStore()

const kept = computed(() => Math.round(Number(subtractAmounts(props.previous, props.spent))))
const tone = computed(() => (kept.value > 0 ? 'good' : kept.value < 0 ? 'bad' : 'neutral'))
const text = computed(() => {
  if (kept.value === 0) return `same as ${props.label}`
  const amount = formatWhole(Math.abs(kept.value), auth.currency)
  return kept.value > 0 ? `+${amount}` : `−${amount}`
})
const description = computed(() => {
  if (kept.value === 0) return `About the same as ${props.label}`
  const amount = formatWhole(Math.abs(kept.value), auth.currency)
  return kept.value > 0
    ? `${amount} less spent than ${props.label}`
    : `${amount} more spent than ${props.label}`
})
</script>

<template>
  <span class="difference-badge" :class="tone" :title="description" :aria-label="description">{{
    text
  }}</span>
</template>
