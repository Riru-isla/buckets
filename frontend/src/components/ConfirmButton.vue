<script setup>
import { ref } from 'vue'

defineProps({
  label: { type: String, required: true },
  prompt: { type: String, default: 'Are you sure?' },
  confirmLabel: { type: String, default: 'Yes' },
  danger: { type: Boolean, default: true },
})
const emit = defineEmits(['confirm'])

const asking = ref(false)

function confirm() {
  asking.value = false
  emit('confirm')
}
</script>

<template>
  <span class="confirm-button">
    <button v-if="!asking" type="button" class="link" :class="{ danger }" @click="asking = true">
      {{ label }}
    </button>
    <span v-else class="confirm-prompt" role="group" :aria-label="prompt">
      <span>{{ prompt }}</span>
      <button type="button" class="small" :class="{ danger }" @click="confirm">
        {{ confirmLabel }}
      </button>
      <button type="button" class="small secondary" @click="asking = false">Cancel</button>
    </span>
  </span>
</template>
