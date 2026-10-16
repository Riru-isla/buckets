import { describe, expect, it } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import RecurringList from '@/components/RecurringList.vue'
import { useExpensesStore } from '@/stores/expenses'
import { testingPinia } from './helpers'

const netflix = {
  id: 9,
  bucket_id: 42,
  bucket_name: 'Fixed expenses',
  bucket_color: 'blue',
  category_id: 61,
  category_name: 'Subscriptions',
  description: 'Netflix',
  amount: '12.99',
  tags: ['tv', 'family'],
  active: true,
}

function mountList(recurring = [netflix]) {
  const wrapper = mount(RecurringList, {
    global: { plugins: [testingPinia({ expenses: { recurring } })] },
  })
  return { wrapper, expenses: useExpensesStore() }
}

describe('RecurringList', () => {
  it('loads and lists repeating expenses', () => {
    const { wrapper, expenses } = mountList()
    expect(expenses.loadRecurring).toHaveBeenCalled()
    expect(wrapper.get('.row-name').text()).toBe('Netflix')
    expect(wrapper.get('.row').classes()).toContain('bucket-blue')
    expect(wrapper.get('.expense-meta').text()).toBe('Fixed expenses · Subscriptions #tv #family')
    expect(wrapper.text()).toContain('12,99 €')
  })

  it('shows an empty state', () => {
    expect(mountList([]).wrapper.text()).toContain('Nothing repeats yet.')
  })

  it('changes the amount future months expect', async () => {
    const { wrapper, expenses } = mountList()
    await wrapper.get('[aria-label="Edit Netflix monthly amount"]').trigger('click')
    await wrapper.get('input[aria-label="Netflix monthly amount"]').setValue('13,99')
    await wrapper.get('input[aria-label="Netflix monthly amount"]').trigger('keydown.enter')
    expect(expenses.updateRecurring).toHaveBeenCalledWith(9, { amount: '13.99' })
  })

  it('stops repeating after confirmation', async () => {
    const { wrapper, expenses } = mountList()
    await wrapper.get('.confirm-button button').trigger('click')
    expect(wrapper.text()).toContain('Stop repeating Netflix?')
    await wrapper.get('.confirm-prompt button').trigger('click')
    expect(expenses.stopRecurring).toHaveBeenCalledWith(9)
  })

  it('shows errors', async () => {
    const { wrapper, expenses } = mountList()
    expenses.stopRecurring.mockRejectedValue(new Error('Resource not found'))
    await wrapper.get('.confirm-button button').trigger('click')
    await wrapper.get('.confirm-prompt button').trigger('click')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe('Resource not found')
  })
})
