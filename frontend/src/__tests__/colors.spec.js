import { describe, expect, it } from 'vitest'
import { mount } from '@vue/test-utils'
import ColorPicker from '@/components/ColorPicker.vue'
import { BUCKET_COLORS, bucketClass } from '@/utils/colors'

describe('bucketClass', () => {
  it('maps a palette color to its CSS class, falling back to teal', () => {
    expect(bucketClass('amber')).toBe('bucket-amber')
    expect(bucketClass('red')).toBe('bucket-teal')
    expect(bucketClass(undefined)).toBe('bucket-teal')
  })

  it('has the same palette as the backend, without red', () => {
    expect(BUCKET_COLORS).toEqual([
      'teal',
      'blue',
      'violet',
      'amber',
      'green',
      'pink',
      'orange',
      'slate',
    ])
  })
})

describe('ColorPicker', () => {
  it('shows one swatch per color with the current one selected', () => {
    const wrapper = mount(ColorPicker, { props: { modelValue: 'blue', label: 'Color of Savings' } })

    expect(wrapper.attributes()).toMatchObject({
      role: 'radiogroup',
      'aria-label': 'Color of Savings',
    })
    const swatches = wrapper.findAll('[role="radio"]')
    expect(swatches.map((s) => s.attributes('aria-label'))).toEqual(BUCKET_COLORS)
    expect(swatches[1].classes()).toEqual(expect.arrayContaining(['bucket-blue', 'selected']))
    expect(swatches[1].attributes('aria-checked')).toBe('true')
    expect(swatches[0].attributes('aria-checked')).toBe('false')
  })

  it('emits the picked color', async () => {
    const wrapper = mount(ColorPicker, { props: { modelValue: 'blue', label: 'Color' } })
    await wrapper.find('[aria-label="pink"]').trigger('click')
    expect(wrapper.emitted('update:modelValue')).toEqual([['pink']])
  })
})
