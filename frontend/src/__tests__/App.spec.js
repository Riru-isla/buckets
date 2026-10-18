import { describe, expect, it, vi } from 'vitest'
import { mount, RouterLinkStub } from '@vue/test-utils'
import App from '@/App.vue'
import { useAssistantStore } from '@/stores/assistant'
import { sampleUser, testingPinia } from './helpers'

let path = '/'
vi.mock('vue-router', async (importOriginal) => ({
  ...(await importOriginal()),
  useRoute: () => ({ path }),
}))

const mountApp = (user) =>
  mount(App, {
    global: {
      plugins: [testingPinia({ auth: { user } })],
      stubs: { RouterLink: RouterLinkStub, RouterView: true, AssistantPanel: true },
    },
  })

const links = (wrapper) => wrapper.findAllComponents(RouterLinkStub).map((l) => l.props('to'))

describe('App', () => {
  it('shows the navigation and the quick-add button when logged in', () => {
    path = '/plan'
    const wrapper = mountApp(sampleUser())
    expect(links(wrapper)).toEqual([
      '/',
      '/',
      '/plan',
      '/insights',
      '/savings',
      '/purchases',
      '/settings',
      '/expenses/new',
    ])
    expect(wrapper.get('a.fab').text()).toBe('+ Expense')
  })

  it('opens and closes the assistant from its floating button on every page', async () => {
    path = '/'
    const wrapper = mountApp(sampleUser())
    const askAi = wrapper.get('button.fab-assistant')
    expect(wrapper.find('assistant-panel-stub').exists()).toBe(true)
    expect(askAi.attributes('aria-expanded')).toBe('false')

    await askAi.trigger('click')
    expect(useAssistantStore().toggle).toHaveBeenCalled()
  })

  it.each(['/', '/expenses/new', '/expenses/5'])('hides the quick-add button on %s', (current) => {
    path = current
    expect(mountApp(sampleUser()).find('a.fab').exists()).toBe(false)
  })

  it('hides everything when logged out', () => {
    path = '/login'
    const wrapper = mountApp(null)
    expect(wrapper.find('nav').exists()).toBe(false)
    expect(wrapper.find('.fab').exists()).toBe(false)
    expect(wrapper.find('assistant-panel-stub').exists()).toBe(false)
  })
})
