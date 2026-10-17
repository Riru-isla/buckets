import { describe, expect, it } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import TagList from '@/components/TagList.vue'
import { useCatalogStore } from '@/stores/catalog'
import { sampleExpense, testingPinia } from './helpers'

const tags = [
  { id: 1, name: 'warhammer', expenses_count: 5 },
  { id: 2, name: 'gift', expenses_count: 1 },
  { id: 3, name: 'holidays', expenses_count: 0 },
]

function mountList(list = tags) {
  const wrapper = mount(TagList, {
    global: { plugins: [testingPinia({ catalog: { tags: list } })] },
  })
  return { wrapper, catalog: useCatalogStore() }
}

describe('TagList', () => {
  it('loads and lists tags with how often they are used', () => {
    const { wrapper, catalog } = mountList()
    expect(catalog.loadTags).toHaveBeenCalled()
    const rows = wrapper
      .findAll('.tag-name')
      .map((r) => [r.get('.text-button').text(), r.get('.tag-count').text()])
    expect(rows).toEqual([
      ['warhammer', '5 expenses'],
      ['gift', '1 expense'],
      ['holidays', '0 expenses'],
    ])
  })

  it('has an empty state', () => {
    expect(mountList([]).wrapper.text()).toContain('No tags yet.')
  })

  it('renames a tag', async () => {
    const { wrapper, catalog } = mountList()
    await wrapper.get('[aria-label="Rename gift"]').trigger('click')
    await wrapper.get('input[aria-label="gift tag name"]').setValue('presents')
    await wrapper.get('input[aria-label="gift tag name"]').trigger('keydown.enter')
    expect(catalog.renameTag).toHaveBeenCalledWith(2, 'presents')
  })

  it('removes a tag after saying how many expenses lose it', async () => {
    const { wrapper, catalog } = mountList()
    await wrapper.findAll('.confirm-button button')[0].trigger('click')
    expect(wrapper.get('.confirm-prompt').text()).toContain('Remove #warhammer from 5 expenses?')
    await wrapper.get('.confirm-prompt button').trigger('click')
    expect(catalog.deleteTag).toHaveBeenCalledWith(1)
  })

  it('adds a tag and clears the field', async () => {
    const { wrapper, catalog } = mountList()
    await wrapper.get('[aria-label="New tag name"]').setValue(' Holidays ')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(catalog.createTag).toHaveBeenCalledWith('Holidays')
    expect(wrapper.get('[aria-label="New tag name"]').element.value).toBe('')
  })

  it('validates and shows server errors', async () => {
    const { wrapper, catalog } = mountList()
    await wrapper.get('form').trigger('submit')
    expect(wrapper.get('[role="alert"]').text()).toBe('Give the tag a name.')

    catalog.createTag.mockRejectedValue(new Error('Name has already been taken'))
    await wrapper.get('[aria-label="New tag name"]').setValue('gift')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe('Name has already been taken')
    expect(wrapper.get('[aria-label="New tag name"]').element.value).toBe('gift')
  })
  describe('showing the expenses of a tag', () => {
    const paints = sampleExpense({ id: 7, description: 'Citadel paints', bucket_color: 'violet' })
    const planned = sampleExpense({
      id: 8,
      description: 'Army box',
      status: 'expected',
      spent_on: null,
    })

    it('opens the list under the tag when the count is clicked, and closes it again', async () => {
      const { wrapper, catalog } = mountList()
      let respond
      catalog.tagExpenses.mockReturnValue(new Promise((resolve) => (respond = resolve)))
      const count = wrapper.get('[aria-label="Show the 5 expenses tagged #warhammer"]')
      expect(count.attributes('aria-expanded')).toBe('false')

      await count.trigger('click')
      expect(wrapper.text()).toContain('Loading…')
      respond([paints, planned])
      await flushPromises()

      expect(catalog.tagExpenses).toHaveBeenCalledWith(1)
      expect(count.attributes('aria-expanded')).toBe('true')
      const rows = wrapper.findAll('.tag-expenses .expense-row')
      expect(rows.map((r) => r.get('.expense-meta').text().replace(/\s+/g, ' '))).toEqual([
        'Day to day · Groceries · 16 Oct',
        'Day to day · Groceries · expected',
      ])
      expect(rows[0].classes()).toEqual(expect.arrayContaining(['confirmed', 'bucket-violet']))
      expect(rows[1].classes()).toContain('expected')
      expect(rows[0].text()).toContain('40,50 €')

      await count.trigger('click')
      expect(wrapper.find('.tag-expenses').exists()).toBe(false)
    })

    it('shows one tag at a time', async () => {
      const { wrapper, catalog } = mountList()
      catalog.tagExpenses.mockResolvedValue([paints])
      await wrapper.get('[aria-label="Show the 5 expenses tagged #warhammer"]').trigger('click')
      await flushPromises()
      catalog.tagExpenses.mockResolvedValue([])
      await wrapper.get('[aria-label="Show the 1 expense tagged #gift"]').trigger('click')
      await flushPromises()

      expect(wrapper.findAll('.tag-expenses')).toHaveLength(1)
      expect(wrapper.get('.tag-expenses').text()).toBe('No expenses have this tag yet.')
    })

    it('shows loading errors', async () => {
      const { wrapper, catalog } = mountList()
      catalog.tagExpenses.mockRejectedValue(new Error('Network down'))
      await wrapper.get('[aria-label="Show the 1 expense tagged #gift"]').trigger('click')
      await flushPromises()
      expect(wrapper.get('.tag-expenses [role="alert"]').text()).toBe('Network down')
    })
  })
})
