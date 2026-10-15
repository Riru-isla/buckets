import { beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import RegisterView from '@/views/RegisterView.vue'
import { useAuthStore } from '@/stores/auth'
import { testingPinia } from './helpers'

const push = vi.fn()
vi.mock('vue-router', async (importOriginal) => ({
  ...(await importOriginal()),
  useRouter: () => ({ push }),
}))

function mountRegister() {
  const wrapper = mount(RegisterView, {
    global: { plugins: [testingPinia()], stubs: { RouterLink: RouterLinkStub } },
  })
  return { wrapper, auth: useAuthStore() }
}

async function fillAccount(wrapper) {
  await wrapper.get('input[autocomplete="given-name"]').setValue('Riley')
  await wrapper.get('input[type="email"]').setValue('riley@example.test')
  await wrapper.get('input[type="password"]').setValue('password123')
}

const account = { display_name: 'Riley', email: 'riley@example.test', password: 'password123' }

describe('RegisterView', () => {
  beforeEach(() => push.mockReset())

  it('creates a new household with a name', async () => {
    const { wrapper, auth } = mountRegister()
    await fillAccount(wrapper)
    await wrapper.get('input[placeholder="e.g. Home"]').setValue(' Home ')
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(auth.register).toHaveBeenCalledWith({ ...account, household_name: 'Home' })
    expect(push).toHaveBeenCalledWith('/')
  })

  it('lets the server pick a household name when left empty', async () => {
    const { wrapper, auth } = mountRegister()
    await fillAccount(wrapper)
    await wrapper.get('form').trigger('submit')
    expect(auth.register).toHaveBeenCalledWith(account)
  })

  it('joins a household with an invite code', async () => {
    const { wrapper, auth } = mountRegister()
    await fillAccount(wrapper)
    await wrapper.get('input[value="join"]').setValue(true)
    await wrapper.get('input[autocapitalize="characters"]').setValue('ABCD2345')
    await wrapper.get('form').trigger('submit')

    expect(auth.register).toHaveBeenCalledWith({ ...account, invite_code: 'ABCD2345' })
  })

  it('can switch back from joining to creating a household', async () => {
    const { wrapper } = mountRegister()
    await wrapper.get('input[value="join"]').setValue(true)
    expect(wrapper.find('input[placeholder="e.g. Home"]').exists()).toBe(false)

    await wrapper.get('input[value="create"]').setValue(true)
    expect(wrapper.find('input[placeholder="e.g. Home"]').exists()).toBe(true)
  })

  it('shows errors', async () => {
    const { wrapper, auth } = mountRegister()
    auth.register.mockRejectedValue(new Error('Invite code not found'))
    await fillAccount(wrapper)
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(wrapper.get('[role="alert"]').text()).toBe('Invite code not found')
    expect(push).not.toHaveBeenCalled()
  })
})
