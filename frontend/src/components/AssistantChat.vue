<script setup>
import { computed, ref } from 'vue'
import { useAssistantStore } from '@/stores/assistant'
import { useAction } from '@/composables/useAction'

const MAX_LENGTH = 4000
const PROVIDERS = {
  claude: 'Claude',
  kimi: 'Kimi',
  deepseek: 'DeepSeek',
  openai: 'ChatGPT',
  local: 'a local model',
}

const assistant = useAssistantStore()
const { busy, error, run } = useAction()
const question = ref('')

const canAsk = computed(() => !busy.value && question.value.trim() !== '')

function providerName(provider) {
  return PROVIDERS[provider] ?? provider
}

async function ask() {
  if (!canAsk.value) return
  const text = question.value.trim()
  question.value = ''
  const ok = await run(() => assistant.ask(text))
  if (!ok) question.value = text
}

// Enter sends; Shift+Enter starts a new line.
function onKeydown(event) {
  if (event.key === 'Enter' && !event.shiftKey && !event.isComposing) {
    event.preventDefault()
    ask()
  }
}

function startOver() {
  assistant.reset()
  error.value = ''
}
</script>

<template>
  <section class="card" aria-labelledby="assistant-title">
    <h2 id="assistant-title">Ask about your money</h2>
    <p class="muted small-text">
      Questions are answered by an AI service (like Claude) that looks up your Buckets data to
      answer. It can only read; it never changes anything. Check important numbers in the app.
    </p>

    <ol v-if="assistant.messages.length" class="chat-log" aria-live="polite">
      <li
        v-for="(message, index) in assistant.messages"
        :key="index"
        class="chat-message"
        :class="message.role"
      >
        <span class="visually-hidden">{{ message.role === 'user' ? 'You:' : 'Assistant:' }}</span>
        <p class="chat-text">{{ message.content }}</p>
        <p v-if="message.provider" class="chat-meta">
          Answered by {{ providerName(message.provider) }}
        </p>
      </li>
    </ol>
    <p v-if="busy" class="muted" role="status">Looking at your numbers…</p>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>

    <form class="chat-form" autocomplete="off" @submit.prevent="ask">
      <label for="assistant-question" class="visually-hidden">Your question</label>
      <textarea
        id="assistant-question"
        v-model="question"
        :maxlength="MAX_LENGTH"
        rows="2"
        placeholder="For example: why did I spend more this month?"
        @keydown="onKeydown"
      ></textarea>
      <div class="chat-actions">
        <button type="submit" :disabled="!canAsk">Ask</button>
        <button
          v-if="assistant.messages.length"
          type="button"
          class="secondary"
          :disabled="busy"
          @click="startOver"
        >
          New conversation
        </button>
      </div>
    </form>
  </section>
</template>
