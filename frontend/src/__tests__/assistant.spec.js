import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { flushPromises, mount } from '@vue/test-utils'
import { api, ApiError } from '@/api/client'
import { useAssistantStore } from '@/stores/assistant'
import AssistantChat from '@/components/AssistantChat.vue'

vi.mock('@/api/client', async (importOriginal) => ({
  ...(await importOriginal()),
  api: { post: vi.fn() },
}))

const reply = (text, provider = 'claude') => ({ reply: { text, provider, model: 'm' } })

// A conversation of n questions and answers.
const conversation = (n) =>
  Array.from({ length: n }, (_, i) => [
    { role: 'user', content: `q${i}` },
    { role: 'assistant', content: `a${i}`, provider: 'claude' },
  ]).flat()

beforeEach(() => {
  setActivePinia(createPinia())
  api.post.mockReset()
})

describe('assistant store', () => {
  it('sends the conversation and adds the answer', async () => {
    api.post.mockResolvedValue(reply('Hola'))
    const assistant = useAssistantStore()
    assistant.messages = conversation(1)

    await assistant.ask('¿Y este mes?')

    expect(api.post).toHaveBeenCalledWith('/assistant/chat', {
      messages: [
        { role: 'user', content: 'q0' },
        { role: 'assistant', content: 'a0' },
        { role: 'user', content: '¿Y este mes?' },
      ],
    })
    expect(assistant.messages.slice(-2)).toEqual([
      { role: 'user', content: '¿Y este mes?' },
      { role: 'assistant', content: 'Hola', provider: 'claude' },
    ])
  })

  it('sends only the latest 9 questions and answers with the new question', async () => {
    api.post.mockResolvedValue(reply('ok'))
    const assistant = useAssistantStore()
    assistant.messages = conversation(12)

    await assistant.ask('new')

    const sent = api.post.mock.calls[0][1].messages
    expect(sent).toHaveLength(19)
    expect(sent[0]).toEqual({ role: 'user', content: 'q3' })
    expect(sent.at(-1)).toEqual({ role: 'user', content: 'new' })
    expect(assistant.messages).toHaveLength(26)
  })

  it('takes the question back out when asking fails', async () => {
    api.post.mockRejectedValue(new Error('down'))
    const assistant = useAssistantStore()

    await expect(assistant.ask('Hi')).rejects.toThrow('down')
    expect(assistant.messages).toEqual([])
  })

  it('starts over', () => {
    const assistant = useAssistantStore()
    assistant.messages = conversation(2)
    assistant.reset()
    expect(assistant.messages).toEqual([])
  })
})

describe('AssistantChat', () => {
  // Each message as [who, text, who answered], as a screen reader would hear it.
  const messageTexts = (wrapper) =>
    wrapper
      .findAll('.chat-message')
      .map((li) => [li.find('.visually-hidden'), li.find('.chat-text'), li.find('.chat-meta')])
      .map((parts) => parts.filter((part) => part.exists()).map((part) => part.text()))

  it('explains what the assistant does before the first question', () => {
    const wrapper = mount(AssistantChat)
    expect(wrapper.text()).toContain('It can only read')
    expect(wrapper.find('.chat-log').exists()).toBe(false)
    expect(wrapper.find('button[type="submit"]').attributes('disabled')).toBeDefined()
    expect(wrapper.text()).not.toContain('New conversation')
  })

  it('asks a question and shows the answer with who answered', async () => {
    let answer
    api.post.mockReturnValue(new Promise((resolve) => (answer = resolve)))
    const wrapper = mount(AssistantChat)

    await wrapper.find('textarea').setValue('  How much on #warhammer?  ')
    await wrapper.find('form').trigger('submit')

    expect(wrapper.find('textarea').element.value).toBe('')
    expect(wrapper.find('[role="status"]').text()).toContain('Looking at your numbers')
    expect(wrapper.find('button[type="submit"]').attributes('disabled')).toBeDefined()

    answer(reply('76,25 €', 'kimi'))
    await flushPromises()

    expect(messageTexts(wrapper)).toEqual([
      ['You:', 'How much on #warhammer?'],
      ['Assistant:', '76,25 €', 'Answered by Kimi'],
    ])
    expect(wrapper.find('.chat-message.user').exists()).toBe(true)
    expect(wrapper.find('[role="status"]').exists()).toBe(false)
  })

  it('names unknown providers as they come', async () => {
    api.post.mockResolvedValue(reply('ok', 'mistral'))
    const wrapper = mount(AssistantChat)
    await wrapper.find('textarea').setValue('Hi')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(wrapper.find('.chat-meta').text()).toBe('Answered by mistral')
  })

  it('sends with Enter but not with Shift+Enter, while composing, or when blank', async () => {
    api.post.mockResolvedValue(reply('ok'))
    const wrapper = mount(AssistantChat)
    const textarea = wrapper.find('textarea')

    await textarea.setValue('   ')
    await textarea.trigger('keydown', { key: 'Enter' })
    await textarea.setValue('Hi')
    await textarea.trigger('keydown', { key: 'Enter', shiftKey: true })
    await textarea.trigger('keydown', { key: 'Enter', isComposing: true })
    await textarea.trigger('keydown', { key: 'a' })
    expect(api.post).not.toHaveBeenCalled()

    await textarea.trigger('keydown', { key: 'Enter' })
    await flushPromises()
    expect(api.post).toHaveBeenCalledTimes(1)
  })

  it('shows the error and gives the question back when it fails', async () => {
    api.post.mockRejectedValue(
      new ApiError(503, {
        error: { code: 'ai_not_configured', message: "The assistant isn't set up yet" },
      }),
    )
    const wrapper = mount(AssistantChat)

    await wrapper.find('textarea').setValue('Hi')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(wrapper.find('[role="alert"]').text()).toBe("The assistant isn't set up yet")
    expect(wrapper.find('textarea').element.value).toBe('Hi')
    expect(wrapper.find('.chat-log').exists()).toBe(false)
  })

  it('starts a new conversation, clearing any error', async () => {
    const assistant = useAssistantStore()
    assistant.messages = conversation(1)
    api.post.mockRejectedValue(new Error('down'))
    const wrapper = mount(AssistantChat)
    await wrapper.find('textarea').setValue('Hi')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    const startOver = wrapper.findAll('button').find((b) => b.text() === 'New conversation')
    await startOver.trigger('click')

    expect(assistant.messages).toEqual([])
    expect(wrapper.find('[role="alert"]').exists()).toBe(false)
    expect(wrapper.text()).not.toContain('New conversation')
  })
})
