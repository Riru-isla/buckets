<script setup>
import { computed } from 'vue'

// A 6-month sparkline as tiny columns: earlier months in gray, the last one
// in the accent. Decorative; the numbers are shown next to it.
const props = defineProps({ values: { type: Array, required: true } })

const WIDTH = 6
const GAP = 2
const HEIGHT = 24

const bars = computed(() => {
  const numbers = props.values.map(Number)
  const max = Math.max(...numbers, 0)
  return numbers.map((value, index) => {
    const height = max > 0 ? Math.max((value / max) * HEIGHT, value > 0 ? 2 : 0) : 0
    return {
      x: index * (WIDTH + GAP),
      y: HEIGHT - height,
      height,
      current: index === numbers.length - 1,
    }
  })
})
const width = computed(() => props.values.length * (WIDTH + GAP) - GAP)
</script>

<template>
  <svg
    class="mini-bars"
    :width="width"
    :height="HEIGHT"
    :viewBox="`0 0 ${width} ${HEIGHT}`"
    aria-hidden="true"
  >
    <rect
      v-for="(bar, index) in bars"
      :key="index"
      :x="bar.x"
      :y="bar.y"
      :width="WIDTH"
      :height="bar.height"
      rx="1.5"
      :class="{ current: bar.current }"
    />
  </svg>
</template>
