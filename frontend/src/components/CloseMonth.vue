<script setup>
import { computed } from 'vue'
import { useBudgetStore } from '@/stores/budget'
import { useAction } from '@/composables/useAction'
import { monthLabel, nextMonthName } from '@/utils/dates'
import ConfirmButton from './ConfirmButton.vue'

const props = defineProps({ month: { type: Object, required: true } })

const budget = useBudgetStore()
const { error, run } = useAction()

const current = computed(() => monthLabel(props.month))
const next = computed(() => nextMonthName(props.month))
</script>

<template>
  <section
    class="card close-month"
    :class="{ highlight: month.needs_closing }"
    aria-labelledby="close-title"
  >
    <h2 id="close-title">Close {{ current }}</h2>
    <p class="muted">
      Closing locks this month and starts {{ next }} with the same buckets and income. Deciding what
      to do with leftovers is coming soon.
    </p>
    <ConfirmButton
      :label="`Close ${current}`"
      :prompt="`Close ${current}? You can't edit it afterwards.`"
      confirm-label="Close month"
      @confirm="run(() => budget.closeMonth())"
    />
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
  </section>
</template>
