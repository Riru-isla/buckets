import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { api } from '@/api/client'
import { useCatalogStore } from '@/stores/catalog'
import { sampleCategories } from './helpers'

vi.mock('@/api/client', () => ({
  api: { get: vi.fn(), post: vi.fn(), patch: vi.fn(), delete: vi.fn() },
}))

describe('catalog store', () => {
  let catalog

  beforeEach(() => {
    setActivePinia(createPinia())
    catalog = useCatalogStore()
    api.get.mockImplementation((path) =>
      Promise.resolve(
        path === '/tags' ? { tags: ['warhammer'] } : { categories: sampleCategories() },
      ),
    )
  })

  it('loads categories and tags', async () => {
    await catalog.loadCategories()
    await catalog.loadTags()
    expect(catalog.categories.map((c) => c.name)).toEqual(['Groceries', 'Hobbies', 'Other'])
    expect(catalog.tags).toEqual(['warhammer'])
  })

  it.each([
    ['createCategory', ['Pets'], 'post', ['/categories', { name: 'Pets' }]],
    ['renameCategory', [62, 'Warhammer'], 'patch', ['/categories/62', { name: 'Warhammer' }]],
    ['archiveCategory', [62], 'delete', ['/categories/62']],
  ])('%s calls the API and reloads categories', async (action, args, method, expected) => {
    await catalog[action](...args)
    expect(api[method]).toHaveBeenCalledWith(...expected)
    expect(api.get).toHaveBeenCalledWith('/categories')
  })
})
