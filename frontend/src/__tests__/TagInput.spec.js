import { describe, expect, it } from 'vitest'
import { mount } from '@vue/test-utils'
import TagInput from '@/components/TagInput.vue'

// Wires v-model like a parent component would.
function setup(modelValue = [], suggestions) {
  const wrapper = mount(TagInput, {
    props: {
      modelValue,
      suggestions,
      'onUpdate:modelValue': (value) => wrapper.setProps({ modelValue: value }),
    },
  })
  return wrapper
}

const emitted = (wrapper) => wrapper.emitted('update:modelValue')?.at(-1)?.[0]

describe('TagInput', () => {
  it('adds a normalized tag on Enter', async () => {
    const wrapper = setup(['gift'])
    await wrapper.get('input').setValue('  #Warhammer ')
    await wrapper.get('input').trigger('keydown', { key: 'Enter' })
    expect(emitted(wrapper)).toEqual(['gift', 'warhammer'])
    expect(wrapper.get('input').element.value).toBe('')
  })

  it('adds on comma and on blur', async () => {
    const wrapper = setup()
    await wrapper.get('input').setValue('tv')
    await wrapper.get('input').trigger('keydown', { key: ',' })
    expect(emitted(wrapper)).toEqual(['tv'])

    await wrapper.setProps({ modelValue: ['tv'] })
    await wrapper.get('input').setValue('family')
    await wrapper.get('input').trigger('blur')
    expect(emitted(wrapper)).toEqual(['tv', 'family'])
  })

  it('ignores other keys, blanks and duplicates', async () => {
    const wrapper = setup(['tv'])
    await wrapper.get('input').setValue('t')
    await wrapper.get('input').trigger('keydown', { key: 'a' })
    await wrapper.get('input').setValue('  # ')
    await wrapper.get('input').trigger('blur')
    await wrapper.get('input').setValue('TV')
    await wrapper.get('input').trigger('blur')
    expect(wrapper.emitted('update:modelValue')).toBeUndefined()
  })

  it('removes tags with the × button or Backspace on an empty input', async () => {
    const wrapper = setup(['a', 'b', 'c'])
    await wrapper.get('[aria-label="Remove tag b"]').trigger('click')
    expect(emitted(wrapper)).toEqual(['a', 'c'])

    await wrapper.get('input').trigger('keydown', { key: 'Backspace' })
    expect(emitted(wrapper)).toEqual(['a'])
  })

  it('keeps Backspace for editing text, and does nothing without tags', async () => {
    const wrapper = setup(['a'])
    await wrapper.get('input').setValue('x')
    await wrapper.get('input').trigger('keydown', { key: 'Backspace' })
    expect(wrapper.emitted('update:modelValue')).toBeUndefined()

    const empty = setup([])
    await empty.get('input').trigger('keydown', { key: 'Backspace' })
    expect(empty.emitted('update:modelValue')).toBeUndefined()
  })

  it('suggests only tags that are not selected yet', () => {
    const wrapper = setup(['tv'], ['tv', 'warhammer'])
    expect(wrapper.findAll('option').map((o) => o.attributes('value'))).toEqual(['warhammer'])
  })

  it('has a default empty suggestion list', () => {
    expect(setup().findAll('option')).toHaveLength(0)
  })
})
