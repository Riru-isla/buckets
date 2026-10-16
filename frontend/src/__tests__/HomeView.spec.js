import { describe, expect, it } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import HomeView from '@/views/HomeView.vue'
import { useBudgetStore } from '@/stores/budget'
import { sampleMonth, testingPinia } from './helpers'

function mountHome(budgetState = {}) {
  const pinia = testingPinia({ budget: budgetState })
  const wrapper = mount(HomeView, {
    global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
  })
  return { wrapper, budget: useBudgetStore() }
}

describe('HomeView', () => {
  it('loads the month', () => {
    const { wrapper, budget } = mountHome()
    expect(budget.loadCurrentMonth).toHaveBeenCalled()
    expect(wrapper.text()).toBe('Loading…')
  })

  it('shows what is left and a meter per bucket', () => {
    const { wrapper } = mountHome({ month: sampleMonth() })
    expect(wrapper.get('.eyebrow').text()).toBe('October 2026')
    expect(wrapper.get('h1').text()).toBe('1.750,00 € left')
    expect(wrapper.get('.page-header .muted').text()).toBe(
      'of 2.000,00 € in your buckets · 10,00 € still expected',
    )
    expect(wrapper.findAll('.meter-card')).toHaveLength(2)
    expect(wrapper.find('.banner').exists()).toBe(false)
  })

  it('omits "still expected" when nothing is expected', () => {
    const { wrapper } = mountHome({ month: sampleMonth({ total_expected_expenses: '0.00' }) })
    expect(wrapper.get('.page-header .muted').text()).toBe('of 2.000,00 € in your buckets')
  })

  it('links to Plan when the month is over or there are no buckets', () => {
    const { wrapper } = mountHome({ month: sampleMonth({ needs_closing: true, allocations: [] }) })
    expect(wrapper.get('.banner').text()).toBe(
      'October 2026 is over. Close it in Plan to start November.',
    )
    expect(wrapper.text()).toContain('No buckets yet.')
    const targets = wrapper.findAllComponents(RouterLinkStub).map((l) => l.props('to'))
    expect(targets).toEqual(['/plan', '/plan'])
  })

  it('shows load errors', async () => {
    const pinia = testingPinia()
    useBudgetStore(pinia).loadCurrentMonth.mockRejectedValue(new Error('Network down'))
    const wrapper = mount(HomeView, {
      global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
    })
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe("Couldn't load this month: Network down")
  })
})
