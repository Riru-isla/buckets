<script setup>
import { nextTick, ref } from 'vue'

const props = defineProps({
  value: { type: String, required: true },
  label: { type: String, required: true },
  maxlength: { type: Number, default: 50 },
})
const emit = defineEmits(['save'])

const editing = ref(false)
const draft = ref('')
const input = ref(null)

async function start() {
  draft.value = props.value
  editing.value = true
  await nextTick()
  input.value.focus()
}

function commit() {
  if (!editing.value) return
  editing.value = false
  const text = draft.value.trim()
  if (text && text !== props.value) emit('save', text)
}
</script>

<template>
  <input
    v-if="editing"
    ref="input"
    v-model="draft"
    class="text-input"
    :aria-label="label"
    :maxlength="maxlength"
    @keydown.enter.prevent="commit"
    @keydown.esc.prevent="editing = false"
    @blur="commit"
  />
  <button v-else type="button" class="text-button" :aria-label="`Rename ${value}`" @click="start">
    {{ value }}
  </button>
</template>
