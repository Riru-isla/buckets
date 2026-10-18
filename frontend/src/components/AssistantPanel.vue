<script setup>
import { computed, nextTick, ref, watch } from 'vue'
import { useAssistantStore } from '@/stores/assistant'
import { renderMarkdown } from '@/utils/markdown'

const MAX_LENGTH = 4000
const PROVIDERS = {
  claude: 'Claude',
  kimi: 'Kimi',
  deepseek: 'DeepSeek',
  gemini: 'Gemini',
  openai: 'ChatGPT',
  local: 'Local model',
}

const assistant = useAssistantStore()
const question = ref('')
const input = ref(null)
const log = ref(null)

const canAsk = computed(() => !assistant.busy && question.value.trim() !== '')
// e.g. "Auto (Claude → Gemini → Local model)"
const autoLabel = computed(
  () => `Auto (${assistant.providers.map((p) => providerName(p.name)).join(' → ')})`,
)

function providerName(provider) {
  return PROVIDERS[provider] ?? provider
}

// Ready to type as soon as it opens.
watch(
  () => assistant.open,
  async (open) => {
    if (!open) return
    // The model picker is a convenience: without the list, the panel still works.
    if (!assistant.providers) assistant.loadProviders().catch(() => {})
    await nextTick()
    input.value.focus()
    scrollToEnd()
  },
)

// Keep the latest message in view.
watch(
  () => [assistant.messages.length, assistant.busy],
  async () => {
    await nextTick()
    scrollToEnd()
  },
)

function scrollToEnd() {
  log.value.scrollTop = log.value.scrollHeight
}

async function ask() {
  if (!canAsk.value) return
  const text = question.value.trim()
  question.value = ''
  if (!(await assistant.ask(text))) question.value = text
}

// Enter sends; Shift+Enter starts a new line.
function onKeydown(event) {
  if (event.key === 'Enter' && !event.shiftKey && !event.isComposing) {
    event.preventDefault()
    ask()
  }
}
</script>

<template>
  <section
    v-show="assistant.open"
    id="assistant-panel"
    class="assistant-panel"
    role="dialog"
    aria-labelledby="assistant-title"
    @keydown.esc="assistant.close()"
  >
    <header class="assistant-header">
      <h2 id="assistant-title">Assistant</h2>
      <template v-if="assistant.providers?.length > 1">
        <label for="assistant-model" class="visually-hidden">AI model</label>
        <select
          id="assistant-model"
          class="assistant-model"
          :value="assistant.provider"
          :disabled="assistant.busy"
          @change="assistant.choose($event.target.value)"
        >
          <option value="">{{ autoLabel }}</option>
          <option v-for="p in assistant.providers" :key="p.name" :value="p.name">
            {{ providerName(p.name) }} · {{ p.model }}
          </option>
        </select>
      </template>
      <button
        v-if="assistant.messages.length"
        type="button"
        class="secondary small"
        :disabled="assistant.busy"
        @click="assistant.reset()"
      >
        New conversation
      </button>
      <button
        type="button"
        class="secondary small"
        aria-label="Close assistant"
        @click="assistant.close()"
      >
        ✕
      </button>
    </header>

    <div ref="log" class="assistant-log">
      <div v-if="!assistant.messages.length" class="muted small-text">
        <p>
          Ask about your money: what you spent and on what, what's left this month, how your savings
          and purchases are going.
        </p>
        <p>
          Answers come from an AI service (like Claude) that looks up your Buckets data. For now it
          can only read; it doesn't change anything. Check important numbers in the app.
        </p>
      </div>
      <ol v-else class="chat-log" aria-live="polite">
        <li
          v-for="(message, index) in assistant.messages"
          :key="index"
          class="chat-message"
          :class="message.role"
        >
          <span class="visually-hidden">{{ message.role === 'user' ? 'You:' : 'Assistant:' }}</span>
          <!-- eslint-disable-next-line vue/no-v-html -- rendered without HTML, links or images -->
          <div
            v-if="message.role === 'assistant'"
            class="chat-text markdown"
            v-html="renderMarkdown(message.content)"
          ></div>
          <p v-else class="chat-text">{{ message.content }}</p>
          <p v-if="message.provider" class="chat-meta">
            Answered by {{ providerName(message.provider) }}
          </p>
        </li>
      </ol>
      <p v-if="assistant.busy" class="muted" role="status">Looking at your numbers…</p>
      <p v-if="assistant.error" class="form-error" role="alert">{{ assistant.error }}</p>
    </div>

    <form class="chat-form" autocomplete="off" @submit.prevent="ask">
      <label for="assistant-question" class="visually-hidden">Your question</label>
      <textarea
        id="assistant-question"
        ref="input"
        v-model="question"
        :maxlength="MAX_LENGTH"
        rows="2"
        placeholder="For example: how much is left for day to day?"
        @keydown="onKeydown"
      ></textarea>
      <button type="submit" :disabled="!canAsk">Ask</button>
    </form>
  </section>
</template>
