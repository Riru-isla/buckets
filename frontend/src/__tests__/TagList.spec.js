import { describe, expect, it } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import TagList from '@/components/TagList.vue'
import { useCatalogStore } from '@/stores/catalog'
import { testingPinia } from './helpers'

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
      .map((r) => [r.get('.text-button').text(), r.get('.muted').text()])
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
})
