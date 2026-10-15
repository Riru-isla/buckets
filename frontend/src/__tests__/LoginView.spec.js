import { beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import LoginView from '@/views/LoginView.vue'
import { useAuthStore } from '@/stores/auth'
import { testingPinia } from './helpers'

const push = vi.fn()
let query = {}
vi.mock('vue-router', async (importOriginal) => ({
  ...(await importOriginal()),
  useRouter: () => ({ push }),
  useRoute: () => ({ query }),
}))

function mountLogin() {
  const wrapper = mount(LoginView, {
    global: { plugins: [testingPinia()], stubs: { RouterLink: RouterLinkStub } },
  })
  return { wrapper, auth: useAuthStore() }
}

async function submit(wrapper) {
  await wrapper.get('input[type="email"]').setValue('alex@example.test')
  await wrapper.get('input[type="password"]').setValue('password123')
  await wrapper.get('form').trigger('submit')
  await flushPromises()
}

describe('LoginView', () => {
  beforeEach(() => {
    push.mockReset()
    query = {}
  })

  it('logs in and goes to the dashboard', async () => {
    const { wrapper, auth } = mountLogin()
    await submit(wrapper)
    expect(auth.login).toHaveBeenCalledWith('alex@example.test', 'password123')
    expect(push).toHaveBeenCalledWith('/')
    expect(wrapper.findComponent(RouterLinkStub).props('to')).toBe('/register')
  })

  it('returns to the page that required login', async () => {
    query = { redirect: '/settings' }
    const { wrapper } = mountLogin()
    await submit(wrapper)
    expect(push).toHaveBeenCalledWith('/settings')
  })

  it('shows errors and stays on the page', async () => {
    const { wrapper, auth } = mountLogin()
    auth.login.mockRejectedValue(new Error('Invalid email or password'))
    await submit(wrapper)
    expect(wrapper.get('[role="alert"]').text()).toBe('Invalid email or password')
    expect(push).not.toHaveBeenCalled()
  })
})
