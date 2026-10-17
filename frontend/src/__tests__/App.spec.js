import { describe, expect, it, vi } from 'vitest'
import { mount, RouterLinkStub } from '@vue/test-utils'
import App from '@/App.vue'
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
      stubs: { RouterLink: RouterLinkStub, RouterView: true },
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
    expect(wrapper.get('.fab').text()).toBe('+ Expense')
  })

  it.each(['/', '/expenses/new', '/expenses/5'])('hides the quick-add button on %s', (current) => {
    path = current
    expect(mountApp(sampleUser()).find('.fab').exists()).toBe(false)
  })

  it('hides everything when logged out', () => {
    path = '/login'
    const wrapper = mountApp(null)
    expect(wrapper.find('nav').exists()).toBe(false)
    expect(wrapper.find('.fab').exists()).toBe(false)
  })
})
