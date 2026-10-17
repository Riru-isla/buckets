import { defineStore } from 'pinia'
import { api } from '@/api/client'

// The open month plus the buckets and income sources it is built from.
// Mutations reload the month so totals always come from the server.
export const useBudgetStore = defineStore('budget', {
  state: () => ({ month: null }),

  actions: {
    async loadCurrentMonth() {
      this.month = (await api.get('/months/current')).month
    },

    async createBucket(attributes) {
      await api.post('/buckets', attributes)
      await this.loadCurrentMonth()
    },

    async updateBucket(id, attributes) {
      await api.patch(`/buckets/${id}`, attributes)
      await this.loadCurrentMonth()
    },

    async archiveBucket(id) {
      await api.delete(`/buckets/${id}`)
      await this.loadCurrentMonth()
    },

    async createIncomeSource(attributes) {
      await api.post('/income_sources', attributes)
      await this.loadCurrentMonth()
    },

    async updateIncomeSource(id, attributes) {
      await api.patch(`/income_sources/${id}`, attributes)
      await this.loadCurrentMonth()
    },

    async archiveIncomeSource(id) {
      await api.delete(`/income_sources/${id}`)
      await this.loadCurrentMonth()
    },

    // realAmount: "1850.50", or null for "not received yet"
    async setRealIncome(entryId, realAmount) {
      const data = await api.patch(`/months/${this.month.id}/income_entries/${entryId}`, {
        real_amount: realAmount,
      })
      this.month = data.month
    },

    // What closing with this payload would give, without closing anything:
    // { month, savings_balance }
    async previewClose(payload) {
      return api.post(`/months/${this.month.id}/close_preview`, payload)
    },

    // payload: { buckets: [{ bucket_id, action, target_bucket_id }], move_expected_expense_ids,
    //            plan: { buckets, incomes, new_incomes } }
    async closeMonth(payload = {}) {
      this.month = (await api.post(`/months/${this.month.id}/close`, payload)).month
    },
  },
})
