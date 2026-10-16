import { defineStore } from 'pinia'
import { api } from '@/api/client'
import { useBudgetStore } from './budget'

// Expenses of the open month. Every change reloads the month so bucket
// meters stay in sync with the server's totals.
export const useExpensesStore = defineStore('expenses', {
  state: () => ({ list: [], recurring: [] }),

  actions: {
    // filters: { bucket_id, category_id, status, tag }
    async load(filters = {}) {
      const query = new URLSearchParams(filters).toString()
      this.list = (await api.get(`/expenses${query ? `?${query}` : ''}`)).expenses
    },

    async fetch(id) {
      return (await api.get(`/expenses/${id}`)).expense
    },

    async create(attributes) {
      const expense = (await api.post('/expenses', attributes)).expense
      await useBudgetStore().loadCurrentMonth()
      return expense
    },

    async update(id, attributes) {
      const expense = (await api.patch(`/expenses/${id}`, attributes)).expense
      this.replace(expense)
      await useBudgetStore().loadCurrentMonth()
      return expense
    },

    // Marks an expected expense as paid.
    async confirm(id, attributes = {}) {
      const expense = (await api.post(`/expenses/${id}/confirm`, attributes)).expense
      this.replace(expense)
      await useBudgetStore().loadCurrentMonth()
      return expense
    },

    // Repeating expenses that new months will expect.
    async loadRecurring() {
      this.recurring = (await api.get('/recurring_expenses')).recurring_expenses
    },

    // Changes what future months expect for a repeating expense.
    async updateRecurring(id, attributes) {
      const recurring = (await api.patch(`/recurring_expenses/${id}`, attributes)).recurring_expense
      this.recurring = this.recurring.map((r) => (r.id === id ? recurring : r))
      return recurring
    },

    // Future months stop expecting it; this month's expense is left alone.
    async stopRecurring(id) {
      await api.delete(`/recurring_expenses/${id}`)
      this.recurring = this.recurring.filter((r) => r.id !== id)
    },

    async remove(id) {
      await api.delete(`/expenses/${id}`)
      this.list = this.list.filter((e) => e.id !== id)
      await useBudgetStore().loadCurrentMonth()
    },

    // Bucket/category/tags used last time for the same description, or null.
    async suggestion(description) {
      return (await api.get(`/expenses/suggestion?description=${encodeURIComponent(description)}`))
        .suggestion
    },

    replace(expense) {
      this.list = this.list.map((e) => (e.id === expense.id ? expense : e))
    },
  },
})
