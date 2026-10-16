import { defineStore } from 'pinia'
import { api } from '@/api/client'

// Categories and tags used to label expenses.
export const useCatalogStore = defineStore('catalog', {
  state: () => ({ categories: [], tags: [] }),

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
  },
})
