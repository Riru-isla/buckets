<script setup>
import { computed } from 'vue'
import { useAuthStore } from '@/stores/auth'
import { formatAmount, isNegative } from '@/utils/money'

const props = defineProps({
  amount: { type: String, required: true },
  // Show a leading "+" for positive amounts (differences).
  signed: { type: Boolean, default: false },
})

const auth = useAuthStore()
const negative = computed(() => isNegative(props.amount))
const text = computed(() => {
  const formatted = formatAmount(props.amount, auth.currency)
  return props.signed && !negative.value && Number(props.amount) > 0 ? `+${formatted}` : formatted
})
</script>

<template>
  <span class="money" :class="{ negative }">{{ text }}</span>
</template>
