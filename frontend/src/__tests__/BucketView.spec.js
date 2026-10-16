import { describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import { reactive } from 'vue'
import BucketView from '@/views/BucketView.vue'
import { useBudgetStore } from '@/stores/budget'
import { useExpensesStore } from '@/stores/expenses'
import { sampleExpense, sampleMonth, testingPinia } from './helpers'

const route = reactive({ params: { id: '42' } })
vi.mock('vue-router', async (importOriginal) => ({
  ...(await importOriginal()),
  useRoute: () => route,
}))

async function mountBucket(list = []) {
  const pinia = testingPinia({ budget: { month: sampleMonth() }, expenses: { list } })
  const wrapper = mount(BucketView, {
    global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
  })
  await flushPromises()
  return { wrapper, budget: useBudgetStore(), expenses: useExpensesStore() }
}

describe('BucketView', () => {
  it("loads the month and the bucket's expenses", async () => {
    route.params.id = '42'
    const { wrapper, budget, expenses } = await mountBucket()
    expect(budget.loadCurrentMonth).toHaveBeenCalled()
    expect(expenses.load).toHaveBeenCalledWith({ bucket_id: 42 })
    expect(wrapper.get('h1').text()).toBe('Day to day')
    expect(wrapper.get('h1').classes()).toContain('bucket-violet')
    expect(wrapper.find('.meter-card').exists()).toBe(true)
    const targets = wrapper.findAllComponents(RouterLinkStub).map((l) => l.props('to'))
    expect(targets).toContain('/expenses/new?bucket=42')
  })

  it('separates expected from spent expenses', async () => {
    route.params.id = '42'
    const { wrapper } = await mountBucket([
      sampleExpense({ id: 1, status: 'expected', spent_on: null, description: 'Netflix' }),
      sampleExpense({ id: 2, description: 'Mercadona' }),
    ])
    expect(wrapper.get('[aria-labelledby="expected-title"]').text()).toContain('Netflix')
    expect(wrapper.get('[aria-labelledby="spent-title"]').text()).toContain('Mercadona')
  })

  it('has empty states', async () => {
    route.params.id = '42'
    const { wrapper } = await mountBucket()
    expect(wrapper.find('[aria-labelledby="expected-title"]').exists()).toBe(false)
    expect(wrapper.text()).toContain('Nothing spent from this bucket yet.')
  })

  it("explains when the bucket isn't in this month", async () => {
    route.params.id = '999'
    const { wrapper } = await mountBucket()
    expect(wrapper.text()).toContain("This bucket isn't part of the current month.")
  })

  it('reloads when switching buckets', async () => {
    route.params.id = '42'
    const { expenses } = await mountBucket()
    route.params.id = '41'
    await flushPromises()
    expect(expenses.load).toHaveBeenLastCalledWith({ bucket_id: 41 })
  })

  it('shows loading and errors', async () => {
    route.params.id = '42'
    const pinia = testingPinia()
    useBudgetStore(pinia).loadCurrentMonth.mockRejectedValue(new Error('Network down'))
    const wrapper = mount(BucketView, {
      global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
    })
    expect(wrapper.text()).toContain('Loading…')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe('Network down')
  })
})
