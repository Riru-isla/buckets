<script setup>
import { computed, ref } from 'vue'

const props = defineProps({
  modelValue: { type: Array, required: true },
  suggestions: { type: Array, default: () => [] },
})
const emit = defineEmits(['update:modelValue'])

const draft = ref('')
const available = computed(() => props.suggestions.filter((tag) => !props.modelValue.includes(tag)))

function normalize(text) {
  return text.trim().toLowerCase().replace(/^#+/, '').trim()
}

function add() {
  const tag = normalize(draft.value)
  draft.value = ''
  if (tag && !props.modelValue.includes(tag)) emit('update:modelValue', [...props.modelValue, tag])
}

function remove(tag) {
  emit(
    'update:modelValue',
    props.modelValue.filter((t) => t !== tag),
  )
}

// Comma also finishes a tag, like most tag inputs.
function onKeydown(event) {
  if (event.key === ',') {
    event.preventDefault()
    add()
  }
}

function removeLast() {
  if (draft.value === '' && props.modelValue.length) remove(props.modelValue.at(-1))
}
</script>

<template>
  <div class="tag-input">
    <span v-for="tag in modelValue" :key="tag" class="chip">
      #{{ tag }}
      <button
        type="button"
        class="chip-remove"
        :aria-label="`Remove tag ${tag}`"
        @click="remove(tag)"
      >
        ×
      </button>
    </span>
    <input
      v-model="draft"
      list="tag-suggestions"
      aria-label="Add tag"
      placeholder="Add a tag"
      autocomplete="off"
      @keydown.enter.prevent="add"
      @keydown="onKeydown"
      @keydown.backspace="removeLast"
      @blur="add"
    />
    <datalist id="tag-suggestions">
      <option v-for="tag in available" :key="tag" :value="tag"></option>
    </datalist>
  </div>
</template>
