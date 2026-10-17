import { beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import SettingsView from '@/views/SettingsView.vue'
import { api } from '@/api/client'
import { useAuthStore } from '@/stores/auth'
import { useCatalogStore } from '@/stores/catalog'
import { sampleUser, testingPinia } from './helpers'

const push = vi.fn()
vi.mock('vue-router', async (importOriginal) => ({
  ...(await importOriginal()),
  useRouter: () => ({ push }),
}))
vi.mock('@/api/client', () => ({ api: { get: vi.fn(), patch: vi.fn(), post: vi.fn() } }))

const household = (overrides = {}) => ({
  id: 1,
  name: 'Home',
  invite_code: 'ABCD2345',
  members: [
    { id: 1, display_name: 'Alex', role: 'owner' },
    { id: 2, display_name: 'Sam', role: 'member' },
  ],
  ...overrides,
})

async function mountSettings(user = sampleUser(), householdData = household()) {
  api.get.mockResolvedValue({ household: householdData })
  const wrapper = mount(SettingsView, { global: { plugins: [testingPinia({ auth: { user } })] } })
  await flushPromises()
  return { wrapper, auth: useAuthStore() }
}

describe('SettingsView', () => {
  beforeEach(() => push.mockReset())

  it('saves the profile', async () => {
    const { wrapper, auth } = await mountSettings()
    await wrapper.get('input[maxlength="50"]').setValue('Alexa')
    await wrapper.get('select').setValue('£')
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(auth.updateProfile).toHaveBeenCalledWith({ display_name: 'Alexa', currency_symbol: '£' })
    expect(wrapper.get('.success').text()).toBe('Saved.')

    await wrapper.get('select').setValue('$')
    expect(wrapper.find('.success').exists()).toBe(false)
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    await wrapper.get('input[maxlength="50"]').setValue('A')
    expect(wrapper.find('.success').exists()).toBe(false)
  })

  it('shows profile errors', async () => {
    const { wrapper, auth } = await mountSettings()
    auth.updateProfile.mockRejectedValue(new Error('Display name is too long'))
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe('Display name is too long')
  })

  it('shows the household, members and invite code to the owner', async () => {
    const { wrapper } = await mountSettings()
    expect(wrapper.get('[aria-label="Household name"]').element.value).toBe('Home')
    expect(wrapper.get('.code').text()).toBe('ABCD2345')
    expect(wrapper.findAll('.members li').map((li) => li.text())).toEqual([
      'Alex owner',
      'Sam member',
    ])
  })

  it('lets the owner rename the household', async () => {
    const { wrapper } = await mountSettings()
    api.patch.mockResolvedValue({ household: household({ name: 'Casa' }) })
    await wrapper.get('[aria-label="Household name"]').setValue('Casa')
    await wrapper.findAll('form')[1].trigger('submit')
    await flushPromises()
    expect(api.patch).toHaveBeenCalledWith('/household', { name: 'Casa' })
  })

  it('lets the owner regenerate the invite code', async () => {
    const { wrapper } = await mountSettings()
    api.post.mockResolvedValue({ household: household({ invite_code: 'NEWC0DE2' }) })
    await wrapper.get('.invite .confirm-button button').trigger('click')
    await wrapper.get('.invite .confirm-prompt button').trigger('click')
    await flushPromises()
    expect(api.post).toHaveBeenCalledWith('/household/invite_code')
    expect(wrapper.get('.code').text()).toBe('NEWC0DE2')
  })

  it('shows members the household name without rename or invite code', async () => {
    const { wrapper } = await mountSettings(
      sampleUser({ role: 'member' }),
      household({ invite_code: null }),
    )
    expect(wrapper.find('[aria-label="Household name"]').exists()).toBe(false)
    expect(wrapper.text()).toContain('Home')
    expect(wrapper.find('.invite').exists()).toBe(false)
  })

  it('shows household load errors', async () => {
    api.get.mockRejectedValue(new Error('Network down'))
    const wrapper = mount(SettingsView, {
      global: { plugins: [testingPinia({ auth: { user: sampleUser() } })] },
    })
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe('Network down')
  })

  it('manages categories', async () => {
    const { wrapper } = await mountSettings()
    expect(wrapper.find('#categories-title').exists()).toBe(true)
    expect(useCatalogStore().loadCategories).toHaveBeenCalled()
  })

  it('manages tags', async () => {
    const { wrapper } = await mountSettings()
    expect(wrapper.find('#tags-title').exists()).toBe(true)
    expect(useCatalogStore().loadTags).toHaveBeenCalled()
  })

  it('logs out', async () => {
    const { wrapper, auth } = await mountSettings()
    await wrapper.get('button.full').trigger('click')
    await flushPromises()
    expect(auth.logout).toHaveBeenCalled()
    expect(push).toHaveBeenCalledWith('/login')
  })
})
