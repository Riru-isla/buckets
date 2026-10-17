<script setup>
import { computed, ref } from 'vue'
import { useAuthStore } from '@/stores/auth'
import { monthLabel } from '@/utils/dates'
import { formatCompact } from '@/utils/money'
import MoneyText from './MoneyText.vue'

// Spent per month as columns, income as a tick on the same euro axis (one
// axis: both are euros). Hover or focus a month for its numbers; the table
// below has every value without hovering.
const props = defineProps({
  // [{ year, month, income, spent, saved, so_far }], oldest first
  months: { type: Array, required: true },
})

const auth = useAuthStore()

const VIEW_WIDTH = 560
const PLOT_TOP = 12
const PLOT_HEIGHT = 170
const AXIS_WIDTH = 52
const X_BAND = 28
const VIEW_HEIGHT = PLOT_TOP + PLOT_HEIGHT + X_BAND
const STEPS = [50, 100, 200, 250, 500, 1000, 2000, 2500, 5000, 10000, 20000, 50000]

const active = ref(null)

const scale = computed(() => {
  const max = Math.max(0, ...props.months.flatMap((m) => [Number(m.spent), Number(m.income)]))
  const step = STEPS.find((s) => max / s <= 4) ?? STEPS.at(-1)
  const top = Math.max(step, Math.ceil(max / step) * step)
  return { top, ticks: Array.from({ length: Math.round(top / step) + 1 }, (_, i) => i * step) }
})

const y = (value) => PLOT_TOP + PLOT_HEIGHT - (Number(value) / scale.value.top) * PLOT_HEIGHT

const slots = computed(() => {
  const slotWidth = (VIEW_WIDTH - AXIS_WIDTH) / props.months.length
  const barWidth = Math.min(24, slotWidth * 0.5)
  return props.months.map((month, index) => {
    const x = AXIS_WIDTH + index * slotWidth
    const center = x + slotWidth / 2
    const top = y(month.spent)
    const height = PLOT_TOP + PLOT_HEIGHT - top
    const radius = Math.min(4, height, barWidth / 2)
    const left = center - barWidth / 2
    const right = center + barWidth / 2
    const base = PLOT_TOP + PLOT_HEIGHT
    return {
      month,
      x,
      width: slotWidth,
      center,
      // Rounded at the data end, square at the baseline.
      bar:
        height > 0
          ? `M${left},${base} V${top + radius} Q${left},${top} ${left + radius},${top} H${right - radius} Q${right},${top} ${right},${top + radius} V${base} Z`
          : null,
      incomeY: y(month.income),
      tickHalf: Math.min(18, slotWidth * 0.35),
      label: monthLabel(month).split(' ')[0].slice(0, 3),
    }
  })
})

const activeMonth = computed(() => (active.value === null ? null : props.months[active.value]))

function name(month) {
  return `${monthLabel(month)}${month.so_far ? ' (so far)' : ''}`
}
</script>

<template>
  <figure class="monthly-chart">
    <div class="chart-legend" aria-hidden="true">
      <span><span class="key key-spent"></span>Spent</span>
      <span><span class="key key-income"></span>Income</span>
    </div>

    <svg
      :viewBox="`0 0 ${VIEW_WIDTH} ${VIEW_HEIGHT}`"
      role="img"
      aria-label="Income and spending per month"
    >
      <g class="grid">
        <template v-for="tick in scale.ticks" :key="tick">
          <line :x1="AXIS_WIDTH" :x2="VIEW_WIDTH" :y1="y(tick)" :y2="y(tick)" />
          <text :x="AXIS_WIDTH - 8" :y="y(tick) + 4" text-anchor="end">
            {{ formatCompact(tick, auth.currency) }}
          </text>
        </template>
      </g>
      <g
        v-for="(slot, index) in slots"
        :key="index"
        :class="{ active: active === index, 'so-far': slot.month.so_far }"
      >
        <path v-if="slot.bar" :d="slot.bar" class="bar-spent" />
        <line
          v-if="Number(slot.month.income) > 0"
          class="tick-income"
          :x1="slot.center - slot.tickHalf"
          :x2="slot.center + slot.tickHalf"
          :y1="slot.incomeY"
          :y2="slot.incomeY"
        />
        <text class="x-label" :x="slot.center" :y="VIEW_HEIGHT - 8" text-anchor="middle">
          {{ slot.label }}
        </text>
        <rect
          class="hit"
          :x="slot.x"
          :y="0"
          :width="slot.width"
          :height="VIEW_HEIGHT"
          tabindex="0"
          :aria-label="name(slot.month)"
          @mouseenter="active = index"
          @focus="active = index"
          @mouseleave="active = null"
          @blur="active = null"
        />
      </g>
    </svg>

    <figcaption class="chart-readout" aria-live="polite">
      <template v-if="activeMonth">
        <strong>{{ name(activeMonth) }}</strong> · spent <MoneyText :amount="activeMonth.spent" /> ·
        income
        <MoneyText :amount="activeMonth.income" />
        <template v-if="activeMonth.saved !== null">
          · saved <MoneyText :amount="activeMonth.saved"
        /></template>
      </template>
      <span v-else class="muted">Hover or tap a month to see its numbers.</span>
    </figcaption>

    <details class="chart-table">
      <summary>Show as a table</summary>
      <table>
        <thead>
          <tr>
            <th scope="col">Month</th>
            <th scope="col">Income</th>
            <th scope="col">Spent</th>
            <th scope="col">Saved</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="(month, index) in months" :key="index">
            <th scope="row">{{ name(month) }}</th>
            <td><MoneyText :amount="month.income" /></td>
            <td><MoneyText :amount="month.spent" /></td>
            <td>
              <MoneyText v-if="month.saved !== null" :amount="month.saved" />
              <span v-else class="muted">at close</span>
            </td>
          </tr>
        </tbody>
      </table>
    </details>
  </figure>
</template>
