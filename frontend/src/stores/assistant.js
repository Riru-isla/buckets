import { defineStore } from 'pinia'
import { api } from '@/api/client'
import { assistantProvider, rememberAssistantProvider } from '@/utils/preferences'

// The server keeps no conversation: the whole history is sent with each question.
// It accepts at most 20 messages, so only the latest 9 questions and answers go
// along with the new question.
const RECENT = 18

// The AI assistant: whether its panel is open and the conversation, kept while
// the app is open (so it survives closing the panel and moving between pages).
export const useAssistantStore = defineStore('assistant', {
  // providers: the AI models that can answer, in fallback order (null until loaded)
  // provider: the one picked in the panel, asked first ('' = that order)
  // prefill: a form the assistant filled in, waiting for that form to show it
  //          ({ type: 'prefill', form: 'purchase', path, values }), or null
  state: () => ({
    open: false,
    messages: [],
    busy: false,
    error: '',
    providers: null,
    provider: assistantProvider(),
    prefill: null,
  }),

  actions: {
    toggle() {
      this.open = !this.open
    },

    close() {
      this.open = false
    },

    async loadProviders() {
      const { providers } = await api.get('/assistant/providers')
      this.providers = providers
      // A remembered model that is no longer set up goes back to automatic.
      if (this.provider && !providers.some((p) => p.name === this.provider)) this.choose('')
    },

    choose(provider) {
      this.provider = provider
      rememberAssistantProvider(provider)
    },

    // Adds the question, asks, and adds the answer. If asking fails, the
    // question is taken back out (so it can be sent again) and false is returned.
    async ask(question) {
      const history = this.messages.slice(-RECENT).map(({ role, content }) => ({ role, content }))
      this.messages.push({ role: 'user', content: question })
      this.busy = true
      this.error = ''
      try {
        const { reply } = await api.post('/assistant/chat', {
          messages: [...history, { role: 'user', content: question }],
          ...(this.provider && { provider: this.provider }),
        })
        this.messages.push({
          role: 'assistant',
          content: reply.text,
          provider: reply.provider,
          action: reply.action ?? null,
        })
        if (reply.action?.type === 'prefill') this.prefill = reply.action
        return true
      } catch (e) {
        this.messages.pop()
        this.error = e.message
        return false
      } finally {
        this.busy = false
      }
    },

    // Opens a form the assistant filled in again (e.g. after navigating away).
    reopen(action) {
      this.prefill = { ...action }
    },

    // The prefill waiting for this form, handed over once.
    takePrefill(form) {
      if (this.prefill?.form !== form) return null
      const prefill = this.prefill
      this.prefill = null
      return prefill
    },

    reset() {
      this.messages = []
      this.error = ''
    },
  },
})
