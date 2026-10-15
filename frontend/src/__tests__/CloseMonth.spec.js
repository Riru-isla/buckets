import { describe, expect, it } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import CloseMonth from '@/components/CloseMonth.vue'
import { useBudgetStore } from '@/stores/budget'
import { sampleMonth, testingPinia } from './helpers'

function mountClose(overrides) {
  const wrapper = mount(CloseMonth, {
    props: { month: sampleMonth(overrides) },
    global: { plugins: [testingPinia()] },
  })
  return { wrapper, budget: useBudgetStore() }
}

describe('CloseMonth', () => {
  it('explains closing and closes after confirmation', async () => {
    const { wrapper, budget } = mountClose()
    expect(wrapper.get('h2').text()).toBe('Close October 2026')
    expect(wrapper.text()).toContain('starts November')
    expect(wrapper.classes()).not.toContain('highlight')

    await wrapper.get('.confirm-button button').trigger('click')
    expect(wrapper.text()).toContain("You can't edit it afterwards.")
    await wrapper.get('.confirm-prompt button').trigger('click')

    expect(budget.closeMonth).toHaveBeenCalled()
  })

  it('is highlighted when the month needs closing and shows errors', async () => {
    const { wrapper, budget } = mountClose({ needs_closing: true })
    budget.closeMonth.mockRejectedValue(new Error('Month is already closed'))
    expect(wrapper.classes()).toContain('highlight')

    await wrapper.get('.confirm-button button').trigger('click')
    await wrapper.get('.confirm-prompt button').trigger('click')
    await flushPromises()

    expect(wrapper.get('[role="alert"]').text()).toBe('Month is already closed')
  })
})
