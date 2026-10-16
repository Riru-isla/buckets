import { describe, expect, it } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import PayExpenseForm from '@/components/PayExpenseForm.vue'
import { useExpensesStore } from '@/stores/expenses'
import { todayISO } from '@/utils/dates'
import { sampleExpense, testingPinia } from './helpers'

const internet = (overrides) =>
  sampleExpense({
    id: 77,
    description: 'Internet & phone',
    amount: '45.00',
    status: 'expected',
    spent_on: null,
    repeats_monthly: true,
    recurring_expense_id: 9,
    ...overrides,
  })

function mountForm(expense = internet()) {
  const wrapper = mount(PayExpenseForm, {
    props: { expense },
    global: { plugins: [testingPinia()] },
  })
  return { wrapper, expenses: useExpensesStore() }
}

const amountInput = (wrapper) => wrapper.findAll('input')[0]
const dateInput = (wrapper) => wrapper.get('input[type="date"]')

describe('PayExpenseForm', () => {
  it('starts with the planned amount and today, and confirms in one tap', async () => {
    const { wrapper, expenses } = mountForm()
    expect(wrapper.attributes('aria-label')).toBe('Mark Internet & phone as paid')
    expect(amountInput(wrapper).element.value).toBe('45.00')
    expect(dateInput(wrapper).element.value).toBe(todayISO())
    expect(wrapper.text()).not.toContain('Also use this amount')

    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(expenses.confirm).toHaveBeenCalledWith(77, { amount: '45.00', spent_on: todayISO() })
    expect(expenses.updateRecurring).not.toHaveBeenCalled()
    expect(wrapper.emitted('done')).toHaveLength(1)
  })

  it('records a different amount and date for this month only', async () => {
    const { wrapper, expenses } = mountForm()
    await amountInput(wrapper).setValue('47,90')
    await dateInput(wrapper).setValue('2026-10-02')
    expect(wrapper.text()).toContain('Also use this amount from next month')

    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(expenses.confirm).toHaveBeenCalledWith(77, { amount: '47.90', spent_on: '2026-10-02' })
    expect(expenses.updateRecurring).not.toHaveBeenCalled()
  })

  it('can also update what next months expect', async () => {
    const { wrapper, expenses } = mountForm()
    await amountInput(wrapper).setValue('47,90')
    await wrapper.get('input[type="checkbox"]').setValue(true)
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(expenses.updateRecurring).toHaveBeenCalledWith(9, { amount: '47.90' })
  })

  it('does not offer updating next months for one-off expenses', async () => {
    const { wrapper } = mountForm(internet({ repeats_monthly: false, recurring_expense_id: null }))
    await amountInput(wrapper).setValue('50')
    expect(wrapper.find('input[type="checkbox"]').exists()).toBe(false)
  })

  it('validates the amount', async () => {
    const { wrapper, expenses } = mountForm()
    await amountInput(wrapper).setValue('abc')
    await wrapper.get('form').trigger('submit')
    expect(wrapper.get('[role="alert"]').text()).toBe('Enter the amount you paid, e.g. 45,00')

    await amountInput(wrapper).setValue('0')
    await wrapper.get('form').trigger('submit')
    expect(expenses.confirm).not.toHaveBeenCalled()
  })

  it('keeps the form open and shows server errors', async () => {
    const { wrapper, expenses } = mountForm()
    expenses.confirm.mockRejectedValue(new Error('Month is closed'))
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe('Month is closed')
    expect(wrapper.emitted('done')).toBeUndefined()
  })

  it('can be cancelled', async () => {
    const { wrapper } = mountForm()
    await wrapper.get('button.secondary').trigger('click')
    expect(wrapper.emitted('cancel')).toHaveLength(1)
  })
})
