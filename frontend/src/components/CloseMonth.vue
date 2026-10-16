<script setup>
import { computed } from 'vue'
import { RouterLink } from 'vue-router'
import { monthLabel, nextMonthName } from '@/utils/dates'

const props = defineProps({ month: { type: Object, required: true } })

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
      Review what's left in each bucket, decide what to do with it, and start {{ next }}. Closing
      locks {{ current }}.
    </p>
    <RouterLink :to="`/months/${month.id}/close`" class="button-link"
      >Review and close {{ current }}</RouterLink
    >
  </section>
</template>
