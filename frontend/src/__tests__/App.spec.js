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
    path = '/'
    const wrapper = mountApp(sampleUser())
    expect(links(wrapper)).toEqual(['/', '/', '/plan', '/settings', '/expenses/new'])
    expect(wrapper.get('.fab').text()).toBe('+ Expense')
  })

  it('hides the quick-add button on the expense form', () => {
    path = '/expenses/new'
    expect(mountApp(sampleUser()).find('.fab').exists()).toBe(false)
  })

  it('hides everything when logged out', () => {
    path = '/login'
    const wrapper = mountApp(null)
    expect(wrapper.find('nav').exists()).toBe(false)
    expect(wrapper.find('.fab').exists()).toBe(false)
  })
})
