import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { flushPromises, mount } from '@vue/test-utils'
import { api, ApiError } from '@/api/client'
import { useAssistantStore } from '@/stores/assistant'
import AssistantPanel from '@/components/AssistantPanel.vue'

const push = vi.fn()
vi.mock('vue-router', () => ({ useRouter: () => ({ push }) }))

vi.mock('@/api/client', async (importOriginal) => ({
  ...(await importOriginal()),
  api: { get: vi.fn(), post: vi.fn() },
}))

const reply = (text, provider = 'claude') => ({ reply: { text, provider, model: 'm' } })

// A conversation of n questions and answers.
const conversation = (n) =>
  Array.from({ length: n }, (_, i) => [
    { role: 'user', content: `q${i}` },
    { role: 'assistant', content: `a${i}`, provider: 'claude' },
  ]).flat()

const providers = [
  { name: 'claude', model: 'claude-opus-5-5' },
  { name: 'gemini', model: 'gemini-flash-latest' },
  { name: 'local', model: 'buckets-qwen7b' },
  { name: 'claude_haiku', model: 'claude-haiku-5-5' },
  { name: 'local_2', model: 'buckets-qwen35-9b' },
]

beforeEach(() => {
  localStorage.clear()
  setActivePinia(createPinia())
  api.post.mockReset()
  api.get.mockReset().mockResolvedValue({ providers: [] })
})

describe('assistant store', () => {
  it('opens and closes the panel', () => {
    const assistant = useAssistantStore()
    assistant.toggle()
    expect(assistant.open).toBe(true)
    assistant.toggle()
    expect(assistant.open).toBe(false)
    assistant.open = true
    assistant.close()
    expect(assistant.open).toBe(false)
  })

  it('sends the conversation and adds the answer', async () => {
    api.post.mockResolvedValue(reply('Hola'))
    const assistant = useAssistantStore()
    assistant.messages = conversation(1)

    expect(await assistant.ask('¿Y este mes?')).toBe(true)

    expect(api.post).toHaveBeenCalledWith('/assistant/chat', {
      messages: [
        { role: 'user', content: 'q0' },
        { role: 'assistant', content: 'a0' },
        { role: 'user', content: '¿Y este mes?' },
      ],
    })
    expect(assistant.messages.slice(-2)).toEqual([
      { role: 'user', content: '¿Y este mes?' },
      { role: 'assistant', content: 'Hola', provider: 'claude', action: null },
    ])
    expect(assistant.busy).toBe(false)
  })

  it('asks the chosen model first, remembering the choice', async () => {
    api.post.mockResolvedValue(reply('ok', 'gemini'))
    const assistant = useAssistantStore()
    expect(assistant.provider).toBe('')

    assistant.choose('gemini')
    await assistant.ask('Hi')

    expect(api.post.mock.calls[0][1]).toMatchObject({ provider: 'gemini' })
    expect(localStorage.getItem('buckets.assistantProvider')).toBe('gemini')
    setActivePinia(createPinia())
    expect(useAssistantStore().provider).toBe('gemini')
  })

  it('loads the models that can answer, forgetting a remembered one that is gone', async () => {
    api.get.mockResolvedValue({ providers })
    localStorage.setItem('buckets.assistantProvider', 'kimi')
    const assistant = useAssistantStore()

    await assistant.loadProviders()

    expect(api.get).toHaveBeenCalledWith('/assistant/providers')
    expect(assistant.providers).toEqual(providers)
    expect(assistant.provider).toBe('')

    assistant.choose('local')
    await assistant.loadProviders()
    expect(assistant.provider).toBe('local')
  })

  it('sends only the latest 9 questions and answers with the new question', async () => {
    api.post.mockResolvedValue(reply('ok'))
    const assistant = useAssistantStore()
    assistant.messages = conversation(12)

    await assistant.ask('new')

    expect(api.post.mock.calls[0][1]).not.toHaveProperty('provider')
    const sent = api.post.mock.calls[0][1].messages
    expect(sent).toHaveLength(19)
    expect(sent[0]).toEqual({ role: 'user', content: 'q3' })
    expect(sent.at(-1)).toEqual({ role: 'user', content: 'new' })
    expect(assistant.messages).toHaveLength(26)
  })

  it('takes the question back out and keeps the error when asking fails', async () => {
    api.post.mockRejectedValue(new Error('down'))
    const assistant = useAssistantStore()

    expect(await assistant.ask('Hi')).toBe(false)
    expect(assistant.messages).toEqual([])
    expect(assistant.error).toBe('down')
    expect(assistant.busy).toBe(false)
  })

  it('keeps a form the assistant filled in until that form takes it', async () => {
    const action = {
      type: 'prefill',
      form: 'purchase',
      path: '/purchases/new',
      values: { name: 'Xbox' },
    }
    api.post.mockResolvedValue({ reply: { text: 'Check the form', provider: 'gemini', action } })
    const assistant = useAssistantStore()

    await assistant.ask('Add an Xbox')

    expect(assistant.messages.at(-1).action).toEqual(action)
    expect(assistant.prefill).toEqual(action)
    expect(assistant.takePrefill('expense')).toBeNull()
    expect(assistant.takePrefill('purchase')).toEqual(action)
    expect(assistant.prefill).toBeNull()
    expect(assistant.takePrefill('purchase')).toBeNull()

    assistant.reopen(action)
    expect(assistant.prefill).toEqual(action)
    expect(assistant.prefill).not.toBe(action)
  })

  it('ignores actions it does not know', async () => {
    api.post.mockResolvedValue({
      reply: { text: 'Hi', provider: 'gemini', action: { type: 'dance' } },
    })
    const assistant = useAssistantStore()
    await assistant.ask('Hi')
    expect(assistant.prefill).toBeNull()
  })

  it('starts over, clearing any error', () => {
    const assistant = useAssistantStore()
    assistant.messages = conversation(2)
    assistant.error = 'down'
    assistant.reset()
    expect(assistant.messages).toEqual([])
    expect(assistant.error).toBe('')
  })
})

describe('AssistantPanel', () => {
  // Each message as [who, text, who answered], as a screen reader would hear it.
  const messageTexts = (wrapper) =>
    wrapper
      .findAll('.chat-message')
      .map((li) => [li.find('.visually-hidden'), li.find('.chat-text'), li.find('.chat-meta')])
      .map((parts) => parts.filter((part) => part.exists()).map((part) => part.text()))

  const button = (wrapper, label) =>
    wrapper
      .findAll('button')
      .find((b) => b.text() === label || b.attributes('aria-label') === label)

  let wrapper
  afterEach(() => wrapper?.unmount())

  async function mountOpen() {
    wrapper = mount(AssistantPanel, { attachTo: document.body })
    useAssistantStore().open = true
    await flushPromises()
    return wrapper
  }

  it('is hidden until opened, then focuses the question box', async () => {
    wrapper = mount(AssistantPanel, { attachTo: document.body })
    expect(wrapper.find('[role="dialog"]').isVisible()).toBe(false)

    useAssistantStore().open = true
    await flushPromises()

    expect(wrapper.find('[role="dialog"]').isVisible()).toBe(true)
    expect(document.activeElement).toBe(wrapper.find('textarea').element)

    useAssistantStore().open = false
    await flushPromises()
    expect(wrapper.find('[role="dialog"]').isVisible()).toBe(false)
  })

  it('offers a model picker once the models are loaded', async () => {
    api.get.mockResolvedValue({ providers })
    await mountOpen()

    const select = wrapper.get('select#assistant-model')
    expect(select.findAll('option').map((o) => o.text())).toEqual([
      'Auto',
      'Claude · claude-opus-5-5',
      'Gemini · gemini-flash-latest',
      'Local model · buckets-qwen7b',
      'Claude Haiku · claude-haiku-5-5',
      'Local model · buckets-qwen35-9b',
    ])

    await select.setValue('gemini')
    expect(useAssistantStore().provider).toBe('gemini')

    useAssistantStore().open = false
    await flushPromises()
    useAssistantStore().open = true
    await flushPromises()
    expect(api.get).toHaveBeenCalledTimes(1)
  })

  it('hides the picker with a single model or when the list fails to load', async () => {
    api.get.mockResolvedValue({ providers: providers.slice(0, 1) })
    await mountOpen()
    expect(wrapper.find('select').exists()).toBe(false)
    wrapper.unmount()

    setActivePinia(createPinia())
    api.get.mockRejectedValue(new Error('offline'))
    await mountOpen()
    expect(wrapper.find('select').exists()).toBe(false)
    expect(wrapper.find('[role="alert"]').exists()).toBe(false)
  })

  it('explains what the assistant does before the first question', async () => {
    await mountOpen()
    expect(wrapper.text()).toContain('it can only read')
    expect(wrapper.find('.chat-log').exists()).toBe(false)
    expect(wrapper.find('button[type="submit"]').attributes('disabled')).toBeDefined()
    expect(button(wrapper, 'New conversation')).toBeUndefined()
  })

  it('asks a question and shows the answer with who answered, scrolled into view', async () => {
    let answer
    api.post.mockReturnValue(new Promise((resolve) => (answer = resolve)))
    await mountOpen()
    const log = wrapper.find('.assistant-log').element
    Object.defineProperty(log, 'scrollHeight', { value: 500 })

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
    expect(wrapper.find('[role="status"]').exists()).toBe(false)
    expect(log.scrollTop).toBe(500)
  })

  it('formats answers from Markdown but shows questions as typed', async () => {
    api.post.mockResolvedValue(reply('You spent **more** in August:\n\n* August: 553,26 €'))
    await mountOpen()
    await wrapper.find('textarea').setValue('**groceries**?')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(wrapper.find('.chat-message.user .chat-text').text()).toBe('**groceries**?')
    const answer = wrapper.find('.chat-message.assistant .chat-text')
    expect(answer.find('strong').text()).toBe('more')
    expect(answer.findAll('li').map((li) => li.text())).toEqual(['August: 553,26 €'])
  })

  describe('forms filled in by the assistant', () => {
    const action = { type: 'prefill', form: 'purchase', path: '/purchases/new', values: {} }
    let phone = false

    beforeEach(() => {
      push.mockReset()
      phone = false
      window.matchMedia = vi.fn(() => ({ matches: phone }))
    })

    it('goes to the form, keeping the panel open on wide screens', async () => {
      api.post.mockResolvedValue({ reply: { text: 'Check it', provider: 'gemini', action } })
      await mountOpen()
      await wrapper.find('textarea').setValue('Add an Xbox')
      await wrapper.find('form').trigger('submit')
      await flushPromises()

      expect(push).toHaveBeenCalledWith('/purchases/new')
      expect(window.matchMedia).toHaveBeenCalledWith('(max-width: 599px)')
      expect(useAssistantStore().open).toBe(true)
      expect(wrapper.get('.chat-action').text()).toContain(
        '📝 Purchase form filled in: check it and save it yourself.',
      )
    })

    it('closes the panel on phones, and opens the form again on request', async () => {
      phone = true
      const assistant = useAssistantStore()
      assistant.messages = [
        { role: 'user', content: 'Add it' },
        { role: 'assistant', content: 'Done', action: { ...action, form: 'goal' } },
      ]
      await mountOpen()
      expect(wrapper.get('.chat-action').text()).toContain('📝 Form filled in')

      await wrapper.get('.chat-action button').trigger('click')
      await flushPromises()
      expect(push).toHaveBeenCalledWith('/purchases/new')
      expect(assistant.open).toBe(false)

      assistant.prefill = null
      await flushPromises()
      expect(push).toHaveBeenCalledTimes(1)
    })
  })

  describe('guided setup', () => {
    const steps = [
      { form: 'income_source', path: '/plan', title: 'Income: Salary', values: {} },
      { form: 'bucket', path: '/plan', title: 'Bucket: Savings', values: {} },
    ]

    beforeEach(() => {
      push.mockReset()
      window.matchMedia = vi.fn(() => ({ matches: false }))
    })

    it('shows the planned steps in the answer and starts them on request', async () => {
      const assistant = useAssistantStore()
      assistant.messages = [
        { role: 'user', content: 'Help me set up' },
        { role: 'assistant', content: 'Here is the plan', action: { type: 'setup', steps } },
      ]
      await mountOpen()

      const plan = wrapper.get('.chat-action')
      expect(plan.text()).toContain('A setup in 2 steps')
      expect(plan.findAll('li').map((li) => li.text())).toEqual([
        'Income: Salary',
        'Bucket: Savings',
      ])
      await button(plan, 'Start setup').trigger('click')
      await flushPromises()

      expect(push).toHaveBeenCalledWith('/plan')
      const card = wrapper.get('.setup-card')
      expect(card.get('.setup-title').text()).toBe('Setup · step 1 of 2')
      expect(card.findAll('.setup-steps li').map((li) => li.text())).toEqual([
        '● Income: Salary',
        'Bucket: Savings',
      ])
      expect(button(plan, 'Start setup').attributes('disabled')).toBeDefined()

      await button(card, 'Skip').trigger('click')
      const stepTexts = () =>
        card.findAll('.setup-steps li').map((li) => li.text().replace(/\s+/g, ' '))
      expect(stepTexts()[0]).toBe('– Income: Salary (skipped)')
      await button(card, 'Open the form').trigger('click')
      expect(assistant.prefill.form).toBe('bucket')

      assistant.stepSaved('bucket')
      await flushPromises()
      expect(card.get('.setup-title').text()).toBe('Setup finished ✓')
      expect(stepTexts()[1]).toBe('✓ Bucket: Savings (done)')
      expect(button(card, 'Skip')).toBeUndefined()
      expect(button(plan, 'Start setup').attributes('disabled')).toBeUndefined()

      await button(card, 'Close').trigger('click')
      expect(wrapper.find('.setup-card').exists()).toBe(false)
    })

    it('can be stopped halfway', async () => {
      const assistant = useAssistantStore()
      assistant.startSetup({ type: 'setup', steps })
      await mountOpen()
      await button(wrapper.get('.setup-card'), 'Stop setup').trigger('click')
      expect(assistant.setup).toBeNull()
    })

    it('names each form it fills in', async () => {
      const assistant = useAssistantStore()
      assistant.messages = ['expense', 'income_source', 'bucket'].flatMap((form) => [
        { role: 'user', content: 'x' },
        {
          role: 'assistant',
          content: 'y',
          action: { type: 'prefill', form, path: '/plan', values: {} },
        },
      ])
      await mountOpen()
      expect(wrapper.findAll('.chat-action').map((a) => a.text().split(' filled in')[0])).toEqual([
        '📝 Expense form',
        '📝 Income form',
        '📝 Bucket form',
      ])
    })
  })

  it('names unknown providers as they come', async () => {
    api.post.mockResolvedValue(reply('ok', 'mistral'))
    await mountOpen()
    await wrapper.find('textarea').setValue('Hi')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(wrapper.find('.chat-meta').text()).toBe('Answered by mistral')
  })

  it('sends with Enter but not with Shift+Enter, while composing, or when blank', async () => {
    api.post.mockResolvedValue(reply('ok'))
    await mountOpen()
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
    await mountOpen()

    await wrapper.find('textarea').setValue('Hi')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(wrapper.find('[role="alert"]').text()).toBe("The assistant isn't set up yet")
    expect(wrapper.find('textarea').element.value).toBe('Hi')
    expect(wrapper.find('.chat-log').exists()).toBe(false)
  })

  it('starts a new conversation', async () => {
    const assistant = useAssistantStore()
    assistant.messages = conversation(1)
    await mountOpen()

    await button(wrapper, 'New conversation').trigger('click')

    expect(assistant.messages).toEqual([])
    expect(button(wrapper, 'New conversation')).toBeUndefined()
  })

  it('closes with the close button or Escape, keeping the conversation', async () => {
    const assistant = useAssistantStore()
    assistant.messages = conversation(1)
    await mountOpen()

    await button(wrapper, 'Close assistant').trigger('click')
    expect(assistant.open).toBe(false)

    assistant.open = true
    await flushPromises()
    await wrapper.find('textarea').trigger('keydown', { key: 'Escape' })
    expect(assistant.open).toBe(false)
    expect(assistant.messages).toHaveLength(2)
  })
})
