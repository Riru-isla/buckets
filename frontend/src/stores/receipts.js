import { defineStore } from 'pinia'
import { api } from '@/api/client'

const HISTORY = ['accepted', 'rejected']

// Receipt photos read by an AI model into proposed expenses to review.
export const useReceiptsStore = defineStore('receipts', {
  // photos: receipt id -> object URL of its photo (loaded on demand)
  state: () => ({ list: [], photos: {} }),

  getters: {
    toReview: (state) => state.list.filter((r) => r.status === 'to_review').length,
    // Reading, to review or couldn't read: what still needs the user.
    open: (state) => state.list.filter((r) => !HISTORY.includes(r.status)),
    // Added or rejected.
    history: (state) => state.list.filter((r) => HISTORY.includes(r.status)),
    // Some are still being read (and not stuck): worth checking again soon.
    reading: (state) => state.list.some((r) => r.status === 'reading' && !r.stuck),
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

    // Undoes a rejection.
    async restore(id) {
      this.replace((await api.post(`/receipts/${id}/restore`)).receipt)
    },

    // Deletes a rejected receipt and its photo for good.
    async remove(id) {
      await api.delete(`/receipts/${id}`)
      this.list = this.list.filter((r) => r.id !== id)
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
