<script setup>
import { useAssistantStore } from '@/stores/assistant'

// The note on a form the assistant filled in, with the guided setup's progress
// (and Skip / Stop) while one is running.
defineProps({
  // The button the user clicks to save, e.g. "Add expense".
  save: { type: String, required: true },
})

const assistant = useAssistantStore()
</script>

<template>
  <div class="prefill-note" role="status">
    <p>📝 Filled in by the assistant. Check everything, then click “{{ save }}”.</p>
    <p v-if="assistant.setupStep" class="setup-progress">
      Setup · step {{ assistant.setup.index + 1 }} of {{ assistant.setup.steps.length }}
      <button type="button" class="link" @click="assistant.skipStep()">Skip this step</button>
      <button type="button" class="link muted-link" @click="assistant.stopSetup()">
        Stop setup
      </button>
    </p>
  </div>
</template>
