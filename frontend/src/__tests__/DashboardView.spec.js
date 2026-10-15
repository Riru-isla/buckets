import { describe, expect, it } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import DashboardView from '@/views/DashboardView.vue'
import { useBudgetStore } from '@/stores/budget'
import { sampleMonth, testingPinia } from './helpers'

function mountDashboard(budgetState = {}) {
  const pinia = testingPinia({ budget: budgetState })
  const wrapper = mount(DashboardView, { global: { plugins: [pinia] } })
  return { wrapper, budget: useBudgetStore() }
}

describe('DashboardView', () => {
  it('loads the current month and shows loading meanwhile', () => {
    const { wrapper, budget } = mountDashboard()
    expect(budget.loadCurrentMonth).toHaveBeenCalled()
    expect(wrapper.text()).toBe('Loading…')
  })

  it('renders the month with all sections', () => {
    const { wrapper } = mountDashboard({ month: sampleMonth() })
    expect(wrapper.get('h1').text()).toBe('October 2026')
    expect(wrapper.find('[aria-label="Month summary"]').exists()).toBe(true)
    expect(wrapper.find('#income-title').exists()).toBe(true)
    expect(wrapper.find('#buckets-title').exists()).toBe(true)
    expect(wrapper.find('#close-title').exists()).toBe(true)
    expect(wrapper.find('.banner').exists()).toBe(false)
  })

  it('prompts to close a month that is over', () => {
    const { wrapper } = mountDashboard({ month: sampleMonth({ needs_closing: true }) })
    expect(wrapper.get('.banner').text()).toBe(
      'October 2026 is over. Close it below to start November.',
    )
  })

  it('shows load errors', async () => {
    const pinia = testingPinia()
    const budget = useBudgetStore(pinia)
    budget.loadCurrentMonth.mockRejectedValue(new Error('Network down'))
    const wrapper = mount(DashboardView, { global: { plugins: [pinia] } })
    await flushPromises()

    expect(wrapper.get('[role="alert"]').text()).toBe("Couldn't load this month: Network down")
  })
})
