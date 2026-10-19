import { defineStore } from 'pinia'
import { api } from '@/api/client'

// Receipt photos read by an AI model into proposed expenses to review.
export const useReceiptsStore = defineStore('receipts', {
  // photos: receipt id -> object URL of its photo (loaded on demand)
  state: () => ({ list: [], photos: {} }),

  getters: {
    toReview: (state) => state.list.filter((r) => r.status === 'to_review').length,
    // Some are still being read: worth checking again soon.
    reading: (state) => state.list.some((r) => r.status === 'reading'),
  },

  actions: {
    async load() {
      this.list = (await api.get('/receipts')).receipts
    },

    async fetch(id) {
      return (await api.get(`/receipts/${id}`)).receipt
    },

    // Sends a photo; the model reads it in the background.
    async upload(file) {
      const form = new FormData()
      form.append('photo', file)
      const { receipt } = await api.upload('/receipts', form)
      this.list.unshift(receipt)
    },

    async reject(id) {
      this.replace((await api.post(`/receipts/${id}/reject`)).receipt)
    },

    // Reads it again, with another model if given (e.g. after a wrong reading).
    async readAgain(id, provider = null) {
      const body = provider ? { provider } : {}
      this.replace((await api.post(`/receipts/${id}/read`, body)).receipt)
    },

    // The photo is behind the login, so it is fetched and shown from memory.
    async photoUrl(id) {
      this.photos[id] ??= URL.createObjectURL(await api.blob(`/receipts/${id}/photo`))
      return this.photos[id]
    },

    replace(receipt) {
      const index = this.list.findIndex((r) => r.id === receipt.id)
      if (index !== -1) this.list[index] = receipt
    },
  },
})
