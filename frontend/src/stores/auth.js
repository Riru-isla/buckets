import { defineStore } from 'pinia'
import { api } from '@/api/client'
import { tokens } from '@/api/tokens'

export const useAuthStore = defineStore('auth', {
  state: () => ({ user: null, restored: false }),

  getters: {
    isAuthenticated: (state) => state.user !== null,
    currency: (state) => state.user?.currency_symbol ?? '€',
  },

  actions: {
    async login(email, password) {
      this.startSession(await api.post('/auth/login', { email, password }))
    },

    // payload: { email, password, display_name } + household_name or invite_code
    async register(payload) {
      this.startSession(await api.post('/auth/register', payload))
    },

    startSession(data) {
      tokens.save(data)
      this.user = data.user
    },

    // Loads the user from stored tokens once per page load.
    async restore() {
      if (this.restored) return
      this.restored = true
      if (!tokens.access && !tokens.refresh) return
      try {
        this.user = (await api.get('/me')).user
      } catch {
        tokens.clear()
      }
    },

    async updateProfile(attributes) {
      this.user = (await api.patch('/me', attributes)).user
    },

    async logout() {
      try {
        await api.delete('/auth/logout', { refresh_token: tokens.refresh })
      } catch {
        // Token already invalid server-side; logging out locally is enough.
      } finally {
        this.expire()
      }
    },

    expire() {
      tokens.clear()
      this.user = null
    },
  },
})
