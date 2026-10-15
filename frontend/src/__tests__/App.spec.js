import { describe, expect, it } from 'vitest'
import { mount, RouterLinkStub } from '@vue/test-utils'
import App from '@/App.vue'
import { sampleUser, testingPinia } from './helpers'

const mountApp = (user) =>
  mount(App, {
    global: {
      plugins: [testingPinia({ auth: { user } })],
      stubs: { RouterLink: RouterLinkStub, RouterView: true },
    },
  })

describe('App', () => {
  it('shows the navigation when logged in', () => {
    const wrapper = mountApp(sampleUser())
    expect(wrapper.findAllComponents(RouterLinkStub).map((l) => l.props('to'))).toEqual([
      '/',
      '/',
      '/settings',
    ])
  })

  it('hides the navigation when logged out', () => {
    expect(mountApp(null).find('nav').exists()).toBe(false)
  })
})
