import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createMemoryHistory } from 'vue-router'
import { createPinia, setActivePinia } from 'pinia'
import { setSessionExpiredHandler } from '@/api/client'
import { authGuard, createAppRouter } from '@/router'
import { safeRedirect } from '@/router/redirect'
import { useAuthStore } from '@/stores/auth'
import { sampleUser } from './helpers'

vi.mock('@/api/client', () => ({ setSessionExpiredHandler: vi.fn(), api: {} }))

describe('router', () => {
  let auth

  beforeEach(() => {
    setActivePinia(createPinia())
    auth = useAuthStore()
    auth.restore = vi.fn()
  })

  describe('authGuard', () => {
    it('sends anonymous users to login, remembering where they wanted to go', async () => {
      const result = await authGuard({ meta: { requiresAuth: true }, fullPath: '/settings' })
      expect(auth.restore).toHaveBeenCalled()
      expect(result).toEqual({ name: 'login', query: { redirect: '/settings' } })
    })

    it('keeps logged-in users away from login/register', async () => {
      auth.user = sampleUser()
      expect(await authGuard({ meta: { guestOnly: true } })).toEqual({ name: 'dashboard' })
    })

    it('lets everything else through', async () => {
      expect(await authGuard({ meta: { guestOnly: true } })).toBeUndefined()
      auth.user = sampleUser()
      expect(await authGuard({ meta: { requiresAuth: true } })).toBeUndefined()
    })
  })

  it('creates a router that guards navigation and handles session expiry', async () => {
    const router = createAppRouter(createMemoryHistory())

    await router.push('/settings')
    expect(router.currentRoute.value.name).toBe('login')

    await router.push('/does-not-exist')
    expect(router.currentRoute.value.fullPath).toBe('/login?redirect=/')

    auth.user = sampleUser()
    const handler = setSessionExpiredHandler.mock.calls.at(-1)[0]
    await router.push('/settings')
    handler()
    await vi.waitFor(() => expect(router.currentRoute.value.name).toBe('login'))
    expect(auth.user).toBeNull()
  })

  it('uses browser history by default', () => {
    expect(createAppRouter().options.history.base).toBe('')
  })

  describe('safeRedirect', () => {
    it.each([
      ['/settings', '/settings'],
      ['//evil.example', '/'],
      ['https://evil.example', '/'],
      [undefined, '/'],
      [['/a'], '/'],
    ])('%s -> %s', (input, expected) => {
      expect(safeRedirect(input)).toBe(expected)
    })
  })
})
