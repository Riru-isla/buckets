<script setup>
import { BUCKET_COLORS, bucketClass } from '@/utils/colors'

defineProps({
  modelValue: { type: String, required: true },
  label: { type: String, required: true },
})
const emit = defineEmits(['update:modelValue'])
</script>

<template>
  <div class="color-picker" role="radiogroup" :aria-label="label">
    <button
      v-for="color in BUCKET_COLORS"
      :key="color"
      type="button"
      role="radio"
      class="swatch"
      :class="[bucketClass(color), { selected: color === modelValue }]"
      :aria-checked="color === modelValue ? 'true' : 'false'"
      :aria-label="color"
      @click="emit('update:modelValue', color)"
    ></button>
  </div>
</template>
