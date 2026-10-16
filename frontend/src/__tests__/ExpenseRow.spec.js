import { describe, expect, it } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import ExpenseRow from '@/components/ExpenseRow.vue'
import { useExpensesStore } from '@/stores/expenses'
import { sampleExpense, testingPinia } from './helpers'

function mountRow(overrides) {
  const wrapper = mount(ExpenseRow, {
    props: { expense: sampleExpense(overrides) },
    global: { plugins: [testingPinia()], stubs: { RouterLink: RouterLinkStub } },
  })
  return { wrapper, expenses: useExpensesStore() }
}

describe('ExpenseRow', () => {
  it('shows a confirmed expense and links to its edit page', () => {
    const { wrapper } = mountRow({ tags: ['food', 'weekly'] })
    expect(wrapper.findComponent(RouterLinkStub).props('to')).toBe('/expenses/51')
    expect(wrapper.get('.expense-meta').text()).toBe('Groceries · 16 Oct')
    expect(wrapper.findAll('.chip').map((c) => c.text())).toEqual(['#food', '#weekly'])
    expect(wrapper.text()).toContain('40,50 €')
    expect(wrapper.find('button').exists()).toBe(false)
  })

  it('shows expected repeating expenses with a Paid button', async () => {
    const { wrapper, expenses } = mountRow({
      status: 'expected',
      spent_on: null,
      repeats_monthly: true,
      description: 'Netflix',
    })
    expect(wrapper.classes()).toContain('expected')
    expect(wrapper.get('.expense-meta').text()).toBe('Groceries · monthly')
    expect(wrapper.find('.chips').exists()).toBe(false)

    await wrapper.get('[aria-label="Mark Netflix as paid"]').trigger('click')
    expect(expenses.confirm).toHaveBeenCalledWith(51)
  })

  it('shows errors from confirming', async () => {
    const { wrapper, expenses } = mountRow({ status: 'expected', spent_on: null })
    expenses.confirm.mockRejectedValue(new Error('Month is closed'))
    await wrapper.get('button').trigger('click')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe('Month is closed')
  })
})
