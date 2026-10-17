import { beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import CloseMonthView from '@/views/CloseMonthView.vue'
import { useBudgetStore } from '@/stores/budget'
import { useExpensesStore } from '@/stores/expenses'
import { allocation, sampleExpense, sampleMonth, testingPinia } from './helpers'

const push = vi.fn()
let route = { params: { id: '7' } }
vi.mock('vue-router', async (importOriginal) => ({
  ...(await importOriginal()),
  useRoute: () => route,
  useRouter: () => ({ push }),
}))

const savings = allocation({
  id: 31,
  bucket_id: 41,
  bucket_name: 'Savings',
  kind: 'savings',
  spent: '1000.00',
})
const dayToDay = allocation({
  id: 32,
  bucket_id: 42,
  bucket_name: 'Day to day',
  bucket_color: 'violet',
  spent: '700.00',
})
const fixed = allocation({ id: 33, bucket_id: 43, bucket_name: 'Fixed', spent: '1050.00' })

async function mountReview({ allocations = [savings, dayToDay, fixed], unpaid = [] } = {}) {
  const pinia = testingPinia({
    budget: { month: sampleMonth({ allocations }) },
    expenses: { list: unpaid },
  })
  const wrapper = mount(CloseMonthView, {
    global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
  })
  await flushPromises()
  return { wrapper, budget: useBudgetStore(), expenses: useExpensesStore() }
}

const section = (wrapper, name) => wrapper.get(`section[aria-label="${name}"]`)
const choices = (wrapper, name) =>
  section(wrapper, name)
    .findAll('label')
    .map((l) => [l.text(), l.get('input').element.checked])

describe('CloseMonthView', () => {
  beforeEach(() => {
    route = { params: { id: '7' } }
    push.mockReset()
  })

  it('loads the month and its unpaid expenses', async () => {
    const { wrapper, budget, expenses } = await mountReview()
    expect(budget.loadCurrentMonth).toHaveBeenCalled()
    expect(expenses.load).toHaveBeenCalledWith({ status: 'expected' })
    expect(wrapper.get('h1').text()).toBe('Close October 2026')
    expect(section(wrapper, 'Day to day').classes()).toContain('bucket-violet')
  })

  it('shows each bucket with a sensible default', async () => {
    const { wrapper } = await mountReview()

    expect(section(wrapper, 'Savings').text()).toContain('Spent exactly as planned.')
    expect(section(wrapper, 'Savings').find('fieldset').exists()).toBe(false)

    expect(section(wrapper, 'Day to day').get('.leftover').text()).toBe('300,00 € left over')
    expect(choices(wrapper, 'Day to day')).toEqual([
      ["Carry it over to November's Day to day", false],
      ['Move it to Savings', true],
      ['Leave it', false],
    ])

    expect(section(wrapper, 'Fixed').get('.leftover').text()).toBe('50,00 € over budget')
    expect(section(wrapper, 'Fixed').get('.leftover').classes()).toContain('over')
    expect(choices(wrapper, 'Fixed')).toEqual([
      ["Take it from November's Fixed", true],
      ['Cover it from Savings', false],
      ['Leave it', false],
    ])
  })

  it("carries a savings bucket's own leftover over and offers no savings move without other savings", async () => {
    const { wrapper } = await mountReview({
      allocations: [{ ...savings, spent: '600.00', remaining: '400.00', free: '400.00' }, dayToDay],
    })
    expect(choices(wrapper, 'Savings')).toEqual([
      ["Carry it over to November's Savings", true],
      ['Leave it', false],
    ])
  })

  it('carries over by default when there is no savings bucket', async () => {
    const { wrapper } = await mountReview({ allocations: [dayToDay] })
    expect(choices(wrapper, 'Day to day')).toEqual([
      ["Carry it over to November's Day to day", true],
      ['Leave it', false],
    ])
  })

  it('lets you pick which savings bucket when there are several', async () => {
    const emergency = allocation({
      id: 34,
      bucket_id: 44,
      bucket_name: 'Emergency',
      kind: 'savings',
      spent: '1000.00',
    })
    const { wrapper, budget } = await mountReview({ allocations: [savings, emergency, dayToDay] })

    expect(choices(wrapper, 'Day to day')[1][0]).toBe('Move it to savings')
    await section(wrapper, 'Day to day').get('[aria-label="Savings bucket"]').setValue(44)
    await wrapper.get('form').trigger('submit')

    expect(budget.closeMonth).toHaveBeenCalledWith({
      buckets: [{ bucket_id: 42, action: 'to_savings', target_bucket_id: 44 }],
      move_expected_expense_ids: [],
    })
  })

  it('sends the decisions, skipping buckets with nothing left, and goes home', async () => {
    const { wrapper, budget } = await mountReview()
    await section(wrapper, 'Day to day').findAll('input')[2].setValue(true) // Leave it
    await section(wrapper, 'Fixed').findAll('input')[1].setValue(true) // Cover from savings
    expect(section(wrapper, 'Fixed').find('select').exists()).toBe(false)
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(budget.closeMonth).toHaveBeenCalledWith({
      buckets: [
        { bucket_id: 42, action: 'none', target_bucket_id: null },
        { bucket_id: 43, action: 'to_savings', target_bucket_id: 41 },
      ],
      move_expected_expense_ids: [],
    })
    expect(push).toHaveBeenCalledWith('/')
  })

  it('moves one-off unpaid expenses by default, not repeating ones', async () => {
    const { wrapper, budget } = await mountReview({
      unpaid: [
        sampleExpense({ id: 1, status: 'expected', description: 'Car repair', amount: '120.00' }),
        sampleExpense({
          id: 2,
          status: 'expected',
          description: 'Electricity',
          repeats_monthly: true,
        }),
      ],
    })
    const boxes = wrapper.get('[aria-labelledby="unpaid-title"]').findAll('label')
    expect(boxes.map((b) => [b.text(), b.get('input').element.checked])).toEqual([
      ['Car repair · 120,00 €', true],
      ['Electricity · 40,50 € (monthly)', false],
    ])

    await boxes[1].get('input').setValue(true)
    await wrapper.get('form').trigger('submit')
    expect(budget.closeMonth.mock.calls[0][0].move_expected_expense_ids).toEqual([1, 2])
  })

  it('hides the unpaid section when everything was paid', async () => {
    const { wrapper } = await mountReview()
    expect(wrapper.find('[aria-labelledby="unpaid-title"]').exists()).toBe(false)
  })

  // Regression: after a reload the browser showed the user's earlier choices
  // (restored without any input event) but the defaults were sent.
  it('sends what is checked on screen, even if the browser changed it silently', async () => {
    const { wrapper, budget } = await mountReview({
      unpaid: [sampleExpense({ id: 1, status: 'expected', description: 'Car repair' })],
    })
    const radios = (name) => section(wrapper, name).findAll('input[type="radio"]')
    radios('Fixed')[1].element.checked = true // Cover it from Savings
    radios('Day to day')[2].element.checked = true // Leave it
    wrapper.get('input[name="move"]').element.checked = false

    await wrapper.get('form').trigger('submit')

    expect(budget.closeMonth).toHaveBeenCalledWith({
      buckets: [
        { bucket_id: 42, action: 'none', target_bucket_id: null },
        { bucket_id: 43, action: 'to_savings', target_bucket_id: 41 },
      ],
      move_expected_expense_ids: [],
    })
  })

  it("groups each bucket's options and tells the browser not to restore them", async () => {
    const { wrapper } = await mountReview()
    expect(wrapper.get('form').attributes('autocomplete')).toBe('off')
    const names = section(wrapper, 'Fixed')
      .findAll('input[type="radio"]')
      .map((r) => r.attributes('name'))
    expect(names).toEqual(['action-43', 'action-43', 'action-43'])
  })

  it('treats a bucket with nothing checked as "leave it"', async () => {
    const { wrapper, budget } = await mountReview({ allocations: [dayToDay] })
    section(wrapper, 'Day to day')
      .findAll('input[type="radio"]')
      .forEach((r) => (r.element.checked = false))
    await wrapper.get('form').trigger('submit')
    expect(budget.closeMonth).toHaveBeenCalledWith({
      buckets: [{ bucket_id: 42, action: 'none', target_bucket_id: null }],
      move_expected_expense_ids: [],
    })
  })

  it('stays and shows errors when closing fails', async () => {
    const { wrapper, budget } = await mountReview()
    budget.closeMonth.mockRejectedValue(new Error('Month is already closed'))
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe('Month is already closed')
    expect(push).not.toHaveBeenCalled()
  })

  it('says so when the month in the link is not the open one', async () => {
    route = { params: { id: '3' } }
    const { wrapper } = await mountReview()
    expect(wrapper.find('form').exists()).toBe(false)
    expect(wrapper.text()).toContain('This month is already closed.')
  })

  it('shows loading, then load errors', async () => {
    const pinia = testingPinia()
    useBudgetStore(pinia).loadCurrentMonth.mockRejectedValue(new Error('Network down'))
    const wrapper = mount(CloseMonthView, {
      global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
    })
    expect(wrapper.text()).toContain('Loading…')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe("Couldn't load this month: Network down")
  })
})
