import { describe, expect, it } from 'vitest'
import { mount } from '@vue/test-utils'
import EditableText from '@/components/EditableText.vue'

const mountText = () =>
  mount(EditableText, {
    props: { value: 'Hobbies', label: 'Hobbies name' },
    attachTo: document.body,
  })

async function edit(wrapper, text, key = 'enter') {
  await wrapper.get('button').trigger('click')
  await wrapper.get('input').setValue(text)
  await wrapper.get('input').trigger(`keydown.${key}`)
}

describe('EditableText', () => {
  it('turns into a focused input and saves the trimmed value', async () => {
    const wrapper = mountText()
    expect(wrapper.get('button').attributes('aria-label')).toBe('Rename Hobbies')
    await wrapper.get('button').trigger('click')
    expect(document.activeElement).toBe(wrapper.get('input').element)

    await wrapper.get('input').setValue('  Warhammer ')
    await wrapper.get('input').trigger('keydown.enter')
    expect(wrapper.emitted('save')).toEqual([['Warhammer']])
    wrapper.unmount()
  })

  it('does not save blank or unchanged values, and blur after Enter is ignored', async () => {
    const wrapper = mountText()
    await edit(wrapper, '   ')
    await edit(wrapper, 'Hobbies')
    await wrapper.get('button').trigger('click')
    const input = wrapper.get('input')
    await input.trigger('keydown.enter')
    await input.trigger('blur')
    expect(wrapper.emitted('save')).toBeUndefined()
    wrapper.unmount()
  })

  it('cancels with Escape', async () => {
    const wrapper = mountText()
    await edit(wrapper, 'Other', 'esc')
    expect(wrapper.emitted('save')).toBeUndefined()
    expect(wrapper.get('button').text()).toBe('Hobbies')
    wrapper.unmount()
  })

  it('saves on blur', async () => {
    const wrapper = mountText()
    await wrapper.get('button').trigger('click')
    await wrapper.get('input').setValue('Games')
    await wrapper.get('input').trigger('blur')
    expect(wrapper.emitted('save')).toEqual([['Games']])
    wrapper.unmount()
  })
})
