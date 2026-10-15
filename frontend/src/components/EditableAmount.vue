<script setup>
import { nextTick, ref } from 'vue'
import { parseAmount } from '@/utils/money'
import MoneyText from './MoneyText.vue'

const props = defineProps({
  value: { type: String, default: null },
  label: { type: String, required: true },
  placeholder: { type: String, default: '—' },
  // Allow clearing the value (e.g. "income not received yet").
  allowEmpty: { type: Boolean, default: false },
})
const emit = defineEmits(['save'])

const editing = ref(false)
const draft = ref('')
const error = ref('')
const input = ref(null)

async function start() {
  draft.value = props.value ?? ''
  error.value = ''
  editing.value = true
  await nextTick()
  input.value.focus()
  input.value.select()
}

function cancel() {
  editing.value = false
}

function commit() {
  // Blur also fires after Enter/Escape removed the input.
  if (!editing.value) return

  if (draft.value.trim() === '' && props.allowEmpty) {
    editing.value = false
    if (props.value !== null) emit('save', null)
    return
  }

  const amount = parseAmount(draft.value)
  if (amount === null) {
    error.value = 'Enter an amount like 1250,50'
    return
  }
  editing.value = false
  if (amount !== props.value) emit('save', amount)
}
</script>

<template>
  <span class="editable-amount">
    <template v-if="editing">
      <input
        ref="input"
        v-model="draft"
        class="amount-input"
        inputmode="decimal"
        autocomplete="off"
        :aria-label="label"
        :aria-invalid="error ? 'true' : 'false'"
        @keydown.enter.prevent="commit"
        @keydown.esc.prevent="cancel"
        @blur="commit"
      />
      <small v-if="error" class="field-error" role="alert">{{ error }}</small>
    </template>
    <button v-else type="button" class="amount-button" :aria-label="`Edit ${label}`" @click="start">
      <MoneyText v-if="value !== null" :amount="value" />
      <span v-else class="muted">{{ placeholder }}</span>
    </button>
  </span>
</template>
