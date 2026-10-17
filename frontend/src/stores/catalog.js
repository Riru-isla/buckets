import { defineStore } from 'pinia'
import { api } from '@/api/client'

// Categories and tags used to label expenses.
export const useCatalogStore = defineStore('catalog', {
  // tags: [{ id, name, expenses_count }], most used first
  state: () => ({ categories: [], tags: [] }),

  getters: {
    tagNames: (state) => state.tags.map((t) => t.name),
  },

  actions: {
    async loadCategories() {
      this.categories = (await api.get('/categories')).categories
    },

    async loadTags() {
      this.tags = (await api.get('/tags')).tags
    },

    async createCategory(name) {
      await api.post('/categories', { name })
      await this.loadCategories()
    },

    async renameCategory(id, name) {
      await api.patch(`/categories/${id}`, { name })
      await this.loadCategories()
    },

    async archiveCategory(id) {
      await api.delete(`/categories/${id}`)
      await this.loadCategories()
    },

    async createTag(name) {
      await api.post('/tags', { name })
      await this.loadTags()
    },

    // Renaming to an existing tag's name merges the two.
    async renameTag(id, name) {
      await api.patch(`/tags/${id}`, { name })
      await this.loadTags()
    },

    // Every expense with the tag, across months, newest first.
    async tagExpenses(id) {
      return (await api.get(`/tags/${id}/expenses`)).expenses
    },

    // Removes the tag from every expense (the expenses stay).
    async deleteTag(id) {
      await api.delete(`/tags/${id}`)
      await this.loadTags()
    },
  },
})
