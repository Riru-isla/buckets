import { describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import HomeView from '@/views/HomeView.vue'
import { useBudgetStore } from '@/stores/budget'
import { useExpensesStore } from '@/stores/expenses'
import { useSavingsStore } from '@/stores/savings'
import { sampleExpense, sampleMonth, testingPinia } from './helpers'

function mountHome(state = {}) {
  const pinia = testingPinia(state)
  const wrapper = mount(HomeView, {
    global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
    attachTo: document.body,
  })
  return { wrapper, budget: useBudgetStore(), expenses: useExpensesStore() }
}

const panelNames = (wrapper) => wrapper.findAll('.panel').map((p) => p.attributes('aria-label'))

describe('HomeView', () => {
  it('loads the month and its expenses', () => {
    const { wrapper, budget, expenses } = mountHome()
    expect(budget.loadCurrentMonth).toHaveBeenCalled()
    expect(expenses.load).toHaveBeenCalledWith()
    expect(useSavingsStore().load).toHaveBeenCalled()
    expect(wrapper.text()).toBe('Loading…')
  })

  it('links to the savings fund once it is loaded', () => {
    const { wrapper } = mountHome({
      budget: { month: sampleMonth() },
      savings: { balance: '1912.00' },
    })
    const link = wrapper.findAllComponents(RouterLinkStub).find((l) => l.props('to') === '/savings')
    expect(link.text()).toBe('Savings fund: 1.912,00 €')
    wrapper.unmount()

    const loading = mountHome({ budget: { month: sampleMonth() } }).wrapper
    expect(loading.find('.savings-link').exists()).toBe(false)
    loading.unmount()
  })

  it('shows what is left and one panel per bucket with its own expenses', () => {
    const { wrapper } = mountHome({
      budget: { month: sampleMonth() },
      expenses: {
        list: [
          sampleExpense({ id: 1, bucket_id: 42, description: 'Mercadona' }),
          sampleExpense({ id: 2, bucket_id: 41, description: 'Transfer to savings' }),
        ],
      },
    })

    expect(wrapper.get('.eyebrow').text()).toBe('October 2026')
    expect(wrapper.get('h1').text()).toBe('1.750,00 € left')
    expect(wrapper.get('.page-header .muted').text()).toBe(
      'of 2.000,00 € in your buckets · 10,00 € still expected',
    )
    expect(panelNames(wrapper)).toEqual(['Savings', 'Day to day'])
    const [savings, dayToDay] = wrapper.findAll('.panel')
    expect(savings.text()).toContain('Transfer to savings')
    expect(dayToDay.text()).toContain('Mercadona')
    expect(dayToDay.text()).not.toContain('Transfer to savings')
    expect(wrapper.find('.banner').exists()).toBe(false)
    wrapper.unmount()
  })

  it('omits "still expected" when nothing is expected', () => {
    const { wrapper } = mountHome({
      budget: { month: sampleMonth({ total_expected_expenses: '0.00' }) },
    })
    expect(wrapper.get('.page-header .muted').text()).toBe('of 2.000,00 € in your buckets')
    wrapper.unmount()
  })

  it('jumps to a panel from the bucket chips', async () => {
    const scrollIntoView = vi.fn()
    Element.prototype.scrollIntoView = scrollIntoView
    const { wrapper } = mountHome({ budget: { month: sampleMonth() } })
    const tabs = wrapper.findAll('.bucket-tab')
    expect(tabs.map((t) => t.text())).toEqual(['Savings', 'Day to day'])
    expect(tabs[1].classes()).toContain('bucket-violet')
    expect(wrapper.findAll('.panel')[1].classes()).toContain('bucket-violet')
    expect(tabs[0].attributes('aria-current')).toBe('true')

    await tabs[1].trigger('click')

    expect(scrollIntoView).toHaveBeenCalledWith({
      behavior: 'smooth',
      block: 'nearest',
      inline: 'start',
    })
    expect(scrollIntoView.mock.contexts[0]).toBe(wrapper.findAll('.carousel > li')[1].element)
    expect(wrapper.findAll('.bucket-tab')[1].classes()).toContain('active')
    expect(wrapper.findAll('.bucket-tab')[0].attributes('aria-current')).toBeUndefined()
    wrapper.unmount()
  })

  it('highlights the chip of the panel scrolled into view', async () => {
    const { wrapper } = mountHome({ budget: { month: sampleMonth() } })
    const carousel = wrapper.get('.carousel').element
    Object.defineProperty(carousel, 'scrollWidth', { value: 800, configurable: true })
    carousel.scrollLeft = 390

    await wrapper.get('.carousel').trigger('scroll')
    expect(wrapper.findAll('.bucket-tab')[1].classes()).toContain('active')

    Object.defineProperty(carousel, 'scrollWidth', { value: 0 })
    await wrapper.get('.carousel').trigger('scroll')
    expect(wrapper.findAll('.bucket-tab')[0].classes()).toContain('active')
    wrapper.unmount()
  })

  it('links to Plan when the month is over or there are no buckets', () => {
    const { wrapper } = mountHome({
      budget: { month: sampleMonth({ needs_closing: true, allocations: [] }) },
    })
    expect(wrapper.get('.banner').text()).toBe(
      'October 2026 is over. Review it and start November.',
    )
    expect(wrapper.text()).toContain('No buckets yet.')
    expect(wrapper.find('.carousel').exists()).toBe(false)
    expect(wrapper.findAllComponents(RouterLinkStub).map((l) => l.props('to'))).toEqual([
      '/months/7/close',
      '/plan',
    ])
    wrapper.unmount()
  })

  it('shows load errors', async () => {
    const pinia = testingPinia()
    useExpensesStore(pinia).load.mockRejectedValue(new Error('Network down'))
    const wrapper = mount(HomeView, {
      global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
    })
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe("Couldn't load this month: Network down")
  })
})

describe('HomeView on a computer', () => {
  it('only needs the bucket chips when more than three panels exist', () => {
    const three = mountHome({ budget: { month: sampleMonth() } }).wrapper
    expect(three.get('.bucket-tabs').classes()).toContain('fits-desktop')
    three.unmount()

    const allocations = [31, 32, 33, 34].map((id) => ({
      ...sampleMonth().allocations[0],
      id,
      bucket_id: id,
    }))
    const four = mountHome({ budget: { month: sampleMonth({ allocations }) } }).wrapper
    expect(four.get('.bucket-tabs').classes()).not.toContain('fits-desktop')
    four.unmount()
  })
})
