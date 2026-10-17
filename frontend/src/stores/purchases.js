import { defineStore } from 'pinia'
import { api } from '@/api/client'

// Big things being paid for, outright or in parts.
export const usePurchasesStore = defineStore('purchases', {
  state: () => ({ list: [], current: null }),

  getters: {
    // Purchases an expense can still be linked to.
    active: (state) => state.list.filter((p) => !p.paid_off),
  },

  actions: {
    async load() {
      this.list = (await api.get('/purchases')).purchases
    },

    async fetch(id) {
      this.current = (await api.get(`/purchases/${id}`)).purchase
      return this.current
    },

    // payload: { name, category_id, total_amount, monthly_amount, bucket_id, note,
    //            upfront: { amount, source }, first_payment }
    async create(payload) {
      this.current = (await api.post('/purchases', payload)).purchase
      return this.current
    },

    async update(id, attributes) {
      this.current = (await api.patch(`/purchases/${id}`, attributes)).purchase
      return this.current
    },

    async remove(id) {
      await api.delete(`/purchases/${id}`)
      this.list = this.list.filter((p) => p.id !== id)
      this.current = null
    },

    // An extra payment outside the buckets: { amount, source, description }
    async pay(id, payment) {
      this.current = (await api.post(`/purchases/${id}/payments`, payment)).purchase
      return this.current
    },

    // What an extra payment now would change; nothing is saved.
    async simulate(id, extra) {
      return api.get(`/purchases/${id}/simulation?extra=${encodeURIComponent(extra)}`)
    },
  },
})
