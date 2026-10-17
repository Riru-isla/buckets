import { defineStore } from 'pinia'
import { api } from '@/api/client'

// The household's savings fund: stored balance plus its history.
export const useSavingsStore = defineStore('savings', {
  state: () => ({ balance: null, movements: [] }),

  actions: {
    async load() {
      this.apply(await api.get('/savings'))
    },

    // amount is positive; the kind decides the direction.
    async deposit(amount, description) {
      this.apply(await api.post('/savings/movements', { kind: 'deposit', amount, description }))
    },

    async withdraw(amount, description) {
      this.apply(await api.post('/savings/movements', { kind: 'withdrawal', amount, description }))
    },

    apply({ balance, movements }) {
      this.balance = balance
      this.movements = movements
    },
  },
})
