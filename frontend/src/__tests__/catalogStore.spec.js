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
        path === '/tags'
          ? { tags: [{ id: 1, name: 'warhammer', expenses_count: 2 }] }
          : { categories: sampleCategories() },
      ),
    )
  })

  it('loads categories and tags', async () => {
    await catalog.loadCategories()
    await catalog.loadTags()
    expect(catalog.categories.map((c) => c.name)).toEqual(['Groceries', 'Hobbies', 'Other'])
    expect(catalog.tags).toEqual([{ id: 1, name: 'warhammer', expenses_count: 2 }])
    expect(catalog.tagNames).toEqual(['warhammer'])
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
  it.each([
    ['createTag', ['holidays'], 'post', ['/tags', { name: 'holidays' }]],
    ['renameTag', [1, 'miniatures'], 'patch', ['/tags/1', { name: 'miniatures' }]],
    ['deleteTag', [1], 'delete', ['/tags/1']],
  ])('%s calls the API and reloads tags', async (action, args, method, expected) => {
    await catalog[action](...args)
    expect(api[method]).toHaveBeenCalledWith(...expected)
    expect(api.get).toHaveBeenCalledWith('/tags')
  })

  it('loads the expenses of a tag', async () => {
    api.get.mockResolvedValueOnce({ expenses: [{ id: 7 }] })
    expect(await catalog.tagExpenses(1)).toEqual([{ id: 7 }])
    expect(api.get).toHaveBeenCalledWith('/tags/1/expenses')
  })
})
