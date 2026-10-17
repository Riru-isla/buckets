import { describe, expect, it } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import PlanView from '@/views/PlanView.vue'
import { useBudgetStore } from '@/stores/budget'
import { useCatalogStore } from '@/stores/catalog'
import { sampleMonth, testingPinia } from './helpers'

function mountPlan(budgetState = {}) {
  const pinia = testingPinia({ budget: budgetState })
  const wrapper = mount(PlanView, {
    global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
  })
  return { wrapper, budget: useBudgetStore(), catalog: useCatalogStore() }
}

describe('PlanView', () => {
  it('loads the current month and shows loading meanwhile', () => {
    const { wrapper, budget } = mountPlan()
    expect(budget.loadCurrentMonth).toHaveBeenCalled()
    expect(wrapper.text()).toBe('Loading…')
  })

  it('renders the summary, income, buckets, repeating expenses and closing', () => {
    const { wrapper, catalog } = mountPlan({ month: sampleMonth() })
    expect(wrapper.get('.eyebrow').text()).toBe('Plan')
    expect(wrapper.get('h1').text()).toBe('October 2026')
    for (const id of ['#income-title', '#buckets-title', '#recurring-title', '#close-title']) {
      expect(wrapper.find(id).exists()).toBe(true)
    }
    expect(wrapper.find('#categories-title').exists()).toBe(false) // they live in Settings
    expect(catalog.loadCategories).not.toHaveBeenCalled()
    expect(wrapper.find('.banner').exists()).toBe(false)
  })

  it('prompts to close a month that is over', () => {
    const { wrapper } = mountPlan({ month: sampleMonth({ needs_closing: true }) })
    expect(wrapper.get('.banner').text()).toBe(
      'October 2026 is over. Close it below to start November.',
    )
  })

  it('shows load errors', async () => {
    const pinia = testingPinia()
    useBudgetStore(pinia).loadCurrentMonth.mockRejectedValue(new Error('Network down'))
    const wrapper = mount(PlanView, {
      global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
    })
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe("Couldn't load this month: Network down")
  })
})
