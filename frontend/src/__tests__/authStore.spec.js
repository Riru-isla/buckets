import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { api } from '@/api/client'
import { tokens } from '@/api/tokens'
import { useAuthStore } from '@/stores/auth'
import { sampleUser } from './helpers'

vi.mock('@/api/client', () => ({
  api: { get: vi.fn(), post: vi.fn(), patch: vi.fn(), delete: vi.fn() },
}))

const session = { user: sampleUser(), access_token: 'a', refresh_token: 'r' }

describe('auth store', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    localStorage.clear()
  })

  it('logs in, stores tokens and exposes the user', async () => {
    api.post.mockResolvedValue(session)
    const auth = useAuthStore()

    await auth.login('alex@example.test', 'password123')

    expect(api.post).toHaveBeenCalledWith('/auth/login', {
      email: 'alex@example.test',
      password: 'password123',
    })
    expect(auth.isAuthenticated).toBe(true)
    expect(auth.currency).toBe('€')
    expect(tokens.refresh).toBe('r')
  })

  it('registers', async () => {
    api.post.mockResolvedValue(session)
    const auth = useAuthStore()

    await auth.register({ email: 'x@example.test', invite_code: 'ABCD2345' })

    expect(api.post).toHaveBeenCalledWith('/auth/register', {
      email: 'x@example.test',
      invite_code: 'ABCD2345',
    })
    expect(auth.user.id).toBe(1)
  })

  it('defaults the currency to euro when logged out', () => {
    expect(useAuthStore().currency).toBe('€')
  })

  describe('restore', () => {
    it('does nothing without stored tokens', async () => {
      const auth = useAuthStore()
      await auth.restore()
      expect(api.get).not.toHaveBeenCalled()
      expect(auth.restored).toBe(true)
    })

    it('loads the user from stored tokens, only once', async () => {
      tokens.save({ access_token: 'a', refresh_token: 'r' })
      api.get.mockResolvedValue({ user: sampleUser({ currency_symbol: '$' }) })
      const auth = useAuthStore()

      await auth.restore()
      await auth.restore()

      expect(api.get).toHaveBeenCalledExactlyOnceWith('/me')
      expect(auth.currency).toBe('$')
    })

    it('drops invalid stored tokens', async () => {
      tokens.save({ access_token: 'a', refresh_token: 'r' })
      api.get.mockRejectedValue(new Error('401'))
      const auth = useAuthStore()

      await auth.restore()

      expect(auth.isAuthenticated).toBe(false)
      expect(tokens.access).toBeNull()
    })
  })

  it('updates the profile', async () => {
    api.patch.mockResolvedValue({ user: sampleUser({ display_name: 'Sam' }) })
    const auth = useAuthStore()

    await auth.updateProfile({ display_name: 'Sam' })

    expect(api.patch).toHaveBeenCalledWith('/me', { display_name: 'Sam' })
    expect(auth.user.display_name).toBe('Sam')
  })

  describe('logout', () => {
    it('revokes the refresh token and clears the session', async () => {
      tokens.save({ access_token: 'a', refresh_token: 'r' })
      api.delete.mockResolvedValue(null)
      const auth = useAuthStore()
      auth.user = sampleUser()

      await auth.logout()

      expect(api.delete).toHaveBeenCalledWith('/auth/logout', { refresh_token: 'r' })
      expect(auth.user).toBeNull()
      expect(tokens.access).toBeNull()
    })

    it('still logs out locally when the server call fails', async () => {
      api.delete.mockRejectedValue(new Error('offline'))
      const auth = useAuthStore()
      auth.user = sampleUser()

      await auth.logout()

      expect(auth.user).toBeNull()
    })
  })
})
