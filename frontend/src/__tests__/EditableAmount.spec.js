import { describe, expect, it } from 'vitest'
import { mount } from '@vue/test-utils'
import EditableAmount from '@/components/EditableAmount.vue'
import { testingPinia } from './helpers'

function mountAmount(props = {}) {
  return mount(EditableAmount, {
    props: { value: '1000.00', label: 'Savings monthly amount', ...props },
    global: { plugins: [testingPinia()] },
    attachTo: document.body,
  })
}

async function edit(wrapper, text, key = 'enter') {
  await wrapper.get('button').trigger('click')
  const input = wrapper.get('input')
  await input.setValue(text)
  await input.trigger(`keydown.${key}`)
  return input
}

describe('EditableAmount', () => {
  it('shows the amount as a button and switches to a focused input', async () => {
    const wrapper = mountAmount()
    expect(wrapper.get('button').attributes('aria-label')).toBe('Edit Savings monthly amount')
    expect(wrapper.text()).toBe('1.000,00 €')

    await wrapper.get('button').trigger('click')

    const input = wrapper.get('input')
    expect(input.element.value).toBe('1000.00')
    expect(document.activeElement).toBe(input.element)
    wrapper.unmount()
  })

  it('emits the normalized amount on Enter', async () => {
    const wrapper = mountAmount()
    await edit(wrapper, '1.250,5')
    expect(wrapper.emitted('save')).toEqual([['1250.50']])
    expect(wrapper.find('input').exists()).toBe(false)
  })

  it('saves on blur, and ignores the blur that follows Enter', async () => {
    const wrapper = mountAmount()
    await wrapper.get('button').trigger('click')
    const input = wrapper.get('input')
    await input.setValue('900')
    await input.trigger('blur')
    await input.trigger('blur')
    expect(wrapper.emitted('save')).toEqual([['900.00']])
  })

  it('does not emit when the value is unchanged', async () => {
    const wrapper = mountAmount()
    await edit(wrapper, '1000')
    expect(wrapper.emitted('save')).toBeUndefined()
  })

  it('cancels with Escape', async () => {
    const wrapper = mountAmount()
    await edit(wrapper, '5', 'esc')
    expect(wrapper.emitted('save')).toBeUndefined()
    expect(wrapper.text()).toBe('1.000,00 €')
  })

  it('shows an error and keeps editing for invalid input', async () => {
    const wrapper = mountAmount()
    await edit(wrapper, 'lots')
    expect(wrapper.get('[role="alert"]').text()).toBe('Enter an amount like 1250,50')
    expect(wrapper.get('input').attributes('aria-invalid')).toBe('true')
    expect(wrapper.emitted('save')).toBeUndefined()
  })

  it('rejects an empty value unless allowed', async () => {
    const wrapper = mountAmount()
    await edit(wrapper, '  ')
    expect(wrapper.find('[role="alert"]').exists()).toBe(true)
  })

  describe('with allowEmpty', () => {
    it('shows the placeholder for a missing value', () => {
      expect(mountAmount({ value: null, allowEmpty: true, placeholder: 'Not yet' }).text()).toBe(
        'Not yet',
      )
    })

    it('starts editing from an empty field', async () => {
      const wrapper = mountAmount({ value: null, allowEmpty: true })
      await wrapper.get('button').trigger('click')
      expect(wrapper.get('input').element.value).toBe('')
    })

    it('emits null when a value is cleared', async () => {
      const wrapper = mountAmount({ allowEmpty: true })
      await edit(wrapper, '')
      expect(wrapper.emitted('save')).toEqual([[null]])
    })

    it('does not emit when it was already empty', async () => {
      const wrapper = mountAmount({ value: null, allowEmpty: true })
      await edit(wrapper, '')
      expect(wrapper.emitted('save')).toBeUndefined()
    })
  })
})
