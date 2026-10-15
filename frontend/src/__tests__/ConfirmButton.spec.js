import { describe, expect, it } from 'vitest'
import { mount } from '@vue/test-utils'
import ConfirmButton from '@/components/ConfirmButton.vue'

describe('ConfirmButton', () => {
  it('asks before emitting confirm', async () => {
    const wrapper = mount(ConfirmButton, {
      props: { label: 'Remove', prompt: 'Remove Savings?', confirmLabel: 'Yes' },
    })
    expect(wrapper.get('button').classes()).toContain('danger')

    await wrapper.get('button').trigger('click')
    expect(wrapper.get('[role="group"]').text()).toContain('Remove Savings?')
    expect(wrapper.emitted('confirm')).toBeUndefined()

    await wrapper.findAll('button')[0].trigger('click')
    expect(wrapper.emitted('confirm')).toHaveLength(1)
    expect(wrapper.find('[role="group"]').exists()).toBe(false)
  })

  it('can be cancelled', async () => {
    const wrapper = mount(ConfirmButton, { props: { label: 'Remove', danger: false } })
    expect(wrapper.get('button').classes()).not.toContain('danger')

    await wrapper.get('button').trigger('click')
    expect(wrapper.text()).toContain('Are you sure?')
    await wrapper.findAll('button')[1].trigger('click')

    expect(wrapper.emitted('confirm')).toBeUndefined()
    expect(wrapper.get('button').text()).toBe('Remove')
  })
})
