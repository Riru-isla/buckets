import { describe, expect, it } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import CategoryList from '@/components/CategoryList.vue'
import { useCatalogStore } from '@/stores/catalog'
import { sampleCategories, testingPinia } from './helpers'

function mountList() {
  const wrapper = mount(CategoryList, {
    global: { plugins: [testingPinia({ catalog: { categories: sampleCategories() } })] },
  })
  return { wrapper, catalog: useCatalogStore() }
}

describe('CategoryList', () => {
  it('loads and lists categories', () => {
    const { wrapper, catalog } = mountList()
    expect(catalog.loadCategories).toHaveBeenCalled()
    expect(wrapper.findAll('.text-button').map((b) => b.text())).toEqual([
      'Groceries',
      'Hobbies',
      'Other',
    ])
  })

  it('renames a category', async () => {
    const { wrapper, catalog } = mountList()
    await wrapper.get('[aria-label="Rename Hobbies"]').trigger('click')
    await wrapper.get('input[aria-label="Hobbies name"]').setValue('Warhammer')
    await wrapper.get('input[aria-label="Hobbies name"]').trigger('keydown.enter')
    expect(catalog.renameCategory).toHaveBeenCalledWith(62, 'Warhammer')
  })

  it('removes a category after confirmation', async () => {
    const { wrapper, catalog } = mountList()
    await wrapper.findAll('.confirm-button button')[1].trigger('click')
    await wrapper.get('.confirm-prompt button').trigger('click')
    expect(catalog.archiveCategory).toHaveBeenCalledWith(62)
  })

  it('adds a category and clears the field', async () => {
    const { wrapper, catalog } = mountList()
    await wrapper.get('[aria-label="New category name"]').setValue(' Pets ')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(catalog.createCategory).toHaveBeenCalledWith('Pets')
    expect(wrapper.get('[aria-label="New category name"]').element.value).toBe('')
  })

  it('validates and keeps the name on server errors', async () => {
    const { wrapper, catalog } = mountList()
    await wrapper.get('form').trigger('submit')
    expect(wrapper.get('[role="alert"]').text()).toBe('Give the category a name.')

    catalog.createCategory.mockRejectedValue(new Error('Name has already been taken'))
    await wrapper.get('[aria-label="New category name"]').setValue('Groceries')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe('Name has already been taken')
    expect(wrapper.get('[aria-label="New category name"]').element.value).toBe('Groceries')
  })
})
