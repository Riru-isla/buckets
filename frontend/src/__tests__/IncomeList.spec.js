import { describe, expect, it } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import IncomeList from '@/components/IncomeList.vue'
import { useBudgetStore } from '@/stores/budget'
import { sampleMonth, testingPinia } from './helpers'

function mountList(monthOverrides) {
  const wrapper = mount(IncomeList, {
    props: { month: sampleMonth(monthOverrides) },
    global: { plugins: [testingPinia()] },
  })
  return { wrapper, budget: useBudgetStore() }
}

const received = (overrides) => ({
  income_entries: [
    {
      id: 11,
      income_source_id: 21,
      income_source_name: 'Main job',
      expected_amount: '3000.00',
      real_amount: '2900.00',
      difference: '-100.00',
      ...overrides,
    },
  ],
})

describe('IncomeList', () => {
  it('shows an empty state', () => {
    const { wrapper } = mountList({ income_entries: [] })
    expect(wrapper.text()).toContain('Where does your money come from?')
  })

  it('lists income with expected and received amounts', () => {
    const { wrapper } = mountList()
    expect(wrapper.text()).toContain('Main job')
    expect(wrapper.text()).toContain('3.000,00 €')
    expect(wrapper.text()).toContain('Not yet')
    expect(wrapper.find('.difference').exists()).toBe(false)
  })

  it('updates the expected amount', async () => {
    const { wrapper, budget } = mountList()
    await wrapper.get('[aria-label="Edit Main job expected amount"]').trigger('click')
    await wrapper.get('input[aria-label="Main job expected amount"]').setValue('3100')
    await wrapper.get('input[aria-label="Main job expected amount"]').trigger('keydown.enter')
    expect(budget.updateIncomeSource).toHaveBeenCalledWith(21, { expected_amount: '3100.00' })
  })

  it('records the received amount', async () => {
    const { wrapper, budget } = mountList()
    await wrapper.get('[aria-label="Edit Main job received amount"]').trigger('click')
    await wrapper.get('input[aria-label="Main job received amount"]').setValue('2900')
    await wrapper.get('input[aria-label="Main job received amount"]').trigger('keydown.enter')
    expect(budget.setRealIncome).toHaveBeenCalledWith(11, '2900.00')
  })

  it('shows the difference and offers to make the real amount the new expected', async () => {
    const { wrapper, budget } = mountList(received())
    expect(wrapper.get('.difference').text()).toContain('-100,00 € compared to expected.')

    await wrapper.get('.difference button').trigger('click')

    expect(budget.updateIncomeSource).toHaveBeenCalledWith(21, { expected_amount: '2900.00' })
  })

  it('hides the difference when real matches expected', () => {
    const { wrapper } = mountList(received({ real_amount: '3000.00', difference: '0.00' }))
    expect(wrapper.find('.difference').exists()).toBe(false)
  })

  it('removes an income source after confirmation', async () => {
    const { wrapper, budget } = mountList()
    await wrapper.get('.confirm-button button').trigger('click')
    await wrapper.get('.confirm-prompt button').trigger('click')
    expect(budget.archiveIncomeSource).toHaveBeenCalledWith(21)
  })

  it('adds a new income source and resets the form', async () => {
    const { wrapper, budget } = mountList()
    await wrapper.get('[aria-label="New income name"]').setValue('  Freelance ')
    await wrapper.get('[aria-label="New income expected amount"]').setValue('400')
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(budget.createIncomeSource).toHaveBeenCalledWith({
      name: 'Freelance',
      expected_amount: '400.00',
    })
    expect(wrapper.get('[aria-label="New income name"]').element.value).toBe('')
  })

  it('validates the new income form', async () => {
    const { wrapper, budget } = mountList()
    await wrapper.get('[aria-label="New income name"]').setValue('Freelance')
    await wrapper.get('form').trigger('submit')

    expect(budget.createIncomeSource).not.toHaveBeenCalled()
    expect(wrapper.get('[role="alert"]').text()).toBe(
      'Give the income a name and an expected amount.',
    )
  })

  it('keeps the form and shows server errors', async () => {
    const { wrapper, budget } = mountList()
    budget.createIncomeSource.mockRejectedValue(new Error('Name has already been taken'))
    await wrapper.get('[aria-label="New income name"]').setValue('Main job')
    await wrapper.get('[aria-label="New income expected amount"]').setValue('1')
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(wrapper.get('[role="alert"]').text()).toBe('Name has already been taken')
    expect(wrapper.get('[aria-label="New income name"]').element.value).toBe('Main job')
  })
})
