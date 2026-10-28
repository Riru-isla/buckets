import { beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import CloseMonthView from '@/views/CloseMonthView.vue'
import { useBudgetStore } from '@/stores/budget'
import { useExpensesStore } from '@/stores/expenses'
import { todayISO } from '@/utils/dates'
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

// What the server answers for November (step 2).
const novemberPreview = () => ({
  month: sampleMonth({
    id: 999,
    month: 11,
    starts_on: '2026-11-01',
    ends_on: '2026-11-30',
    allocations: [savings, dayToDay].map((a) => ({ ...a, spent: '0.00', remaining: '1000.00' })),
  }),
  savings_balance: '1250.00',
})

async function mountReview({ allocations = [savings, dayToDay, fixed], unpaid = [] } = {}) {
  const pinia = testingPinia({
    budget: { month: sampleMonth({ allocations }) },
    expenses: { list: unpaid },
  })
  useBudgetStore(pinia).previewClose.mockResolvedValue(novemberPreview())
  const wrapper = mount(CloseMonthView, {
    global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
  })
  await flushPromises()
  return { wrapper, budget: useBudgetStore(), expenses: useExpensesStore() }
}

const emptyPlan = { buckets: [], incomes: [], new_incomes: [] }
const section = (wrapper, name) => wrapper.get(`section[aria-label="${name}"]`)
const radios = (wrapper, name) => section(wrapper, name).findAll('input[type="radio"]')
const choices = (wrapper, name) =>
  section(wrapper, name)
    .findAll('label')
    .map((l) => [l.text(), l.get('input').element.checked])

describe('CloseMonthView', () => {
  beforeEach(() => {
    route = { params: { id: '7' } }
    push.mockReset()
  })

  describe('step 1: leftovers', () => {
    it('loads the month and its unpaid expenses', async () => {
      const { wrapper, budget, expenses } = await mountReview()
      expect(budget.loadCurrentMonth).toHaveBeenCalled()
      expect(expenses.load).toHaveBeenCalledWith({ status: 'expected' })
      expect(wrapper.get('h1').text()).toBe('Close October 2026')
      expect(section(wrapper, 'Day to day').classes()).toContain('bucket-violet')
    })

    it('sends leftovers to the savings fund and takes overspending from next month by default', async () => {
      const { wrapper } = await mountReview()

      expect(section(wrapper, 'Savings').text()).toContain('Spent exactly as planned.')
      expect(section(wrapper, 'Savings').find('fieldset').exists()).toBe(false)

      expect(section(wrapper, 'Day to day').get('.leftover').text()).toBe('300,00 € left over')
      expect(choices(wrapper, 'Day to day')).toEqual([
        ["Carry it over to November's Day to day", false],
        ['Move it to your savings fund', true],
        ['Leave it', false],
      ])

      expect(section(wrapper, 'Fixed').get('.leftover').text()).toBe('50,00 € over budget')
      expect(section(wrapper, 'Fixed').get('.leftover').classes()).toContain('over')
      expect(choices(wrapper, 'Fixed')).toEqual([
        ["Take it from November's Fixed", true],
        ['Cover it from your savings fund', false],
        ['Leave it', false],
      ])
    })

    it("offers the fund for any bucket, including a savings bucket's own leftover", async () => {
      const { wrapper } = await mountReview({
        allocations: [{ ...savings, spent: '600.00', remaining: '400.00', free: '400.00' }],
      })
      expect(choices(wrapper, 'Savings')[1]).toEqual(['Move it to your savings fund', true])
    })

    it("groups each bucket's options and tells the browser not to restore them", async () => {
      const { wrapper } = await mountReview()
      expect(wrapper.get('form').attributes('autocomplete')).toBe('off')
      expect(radios(wrapper, 'Fixed').map((r) => r.attributes('name'))).toEqual([
        'action-43',
        'action-43',
        'action-43',
      ])
    })

    it('asks for a preview with the decisions, skipping buckets with nothing left', async () => {
      const { wrapper, budget } = await mountReview()
      await radios(wrapper, 'Day to day')[2].setValue(true) // Leave it
      await radios(wrapper, 'Fixed')[1].setValue(true) // Cover from the fund
      await wrapper.get('form').trigger('submit')

      expect(budget.previewClose).toHaveBeenCalledWith({
        buckets: [
          { bucket_id: 42, action: 'none' },
          { bucket_id: 43, action: 'to_savings' },
        ],
        move_expected_expense_ids: [],
        paid_on: todayISO(),
        plan: emptyPlan,
      })
    })

    // Regression: after a reload the browser showed the user's earlier choices
    // (restored without any input event) but the defaults were sent.
    it('sends what is checked on screen, even if the browser changed it silently', async () => {
      const { wrapper, budget } = await mountReview({
        unpaid: [sampleExpense({ id: 1, status: 'expected', description: 'Car repair' })],
      })
      radios(wrapper, 'Fixed')[1].element.checked = true
      radios(wrapper, 'Day to day')[2].element.checked = true
      wrapper.get('input[name="move"]').element.checked = false

      await wrapper.get('form').trigger('submit')

      expect(budget.previewClose).toHaveBeenCalledWith({
        buckets: [
          { bucket_id: 42, action: 'none' },
          { bucket_id: 43, action: 'to_savings' },
        ],
        move_expected_expense_ids: [],
        paid_on: todayISO(),
        plan: emptyPlan,
      })
    })

    it('treats a bucket with nothing checked as "leave it"', async () => {
      const { wrapper, budget } = await mountReview({ allocations: [dayToDay] })
      radios(wrapper, 'Day to day').forEach((r) => (r.element.checked = false))
      await wrapper.get('form').trigger('submit')
      expect(budget.previewClose.mock.lastCall[0].buckets).toEqual([
        { bucket_id: 42, action: 'none' },
      ])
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
      expect(budget.previewClose.mock.lastCall[0].move_expected_expense_ids).toEqual([1, 2])
    })

    it('hides the unpaid section when everything was paid', async () => {
      const { wrapper } = await mountReview()
      expect(wrapper.find('[aria-labelledby="unpaid-title"]').exists()).toBe(false)
    })

    it('stays on step 1 and shows errors when the preview fails', async () => {
      const { wrapper, budget } = await mountReview()
      budget.previewClose.mockRejectedValue(
        new Error('Not enough savings to cover the overspending.'),
      )
      await wrapper.get('form').trigger('submit')
      await flushPromises()
      expect(wrapper.findComponent({ name: 'NextMonthPlan' }).exists()).toBe(false)
      expect(wrapper.get('[role="alert"]').text()).toBe(
        'Not enough savings to cover the overspending.',
      )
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

  describe('step 2: planning the next month', () => {
    async function toPlan(options) {
      const mounted = await mountReview(options)
      await mounted.wrapper.get('form').trigger('submit')
      await flushPromises()
      return mounted
    }
    const lastPlan = (budget) => budget.previewClose.mock.lastCall[0].plan
    const planStep = (wrapper) => wrapper.findComponent({ name: 'NextMonthPlan' })

    it('shows the preview and the savings fund after closing, keeping step 1 out of sight', async () => {
      const { wrapper } = await toPlan()
      expect(planStep(wrapper).props()).toMatchObject({
        existingSourceIds: [21],
        previousName: 'October 2026',
        savingsAfter: '1250.00',
      })
      expect(planStep(wrapper).props('preview').id).toBe(999)
      expect(wrapper.get('form.close-review').attributes('style')).toContain('display: none')
      expect(wrapper.text()).toContain('Start November 2026')
    })

    it('refreshes the preview with each change', async () => {
      const { wrapper, budget } = await toPlan()
      planStep(wrapper).vm.$emit('set-bucket', 42, '900.00')
      await flushPromises()
      planStep(wrapper).vm.$emit('set-income', 21, '3200.00')
      await flushPromises()
      planStep(wrapper).vm.$emit('add-income', { name: 'Freelance', amount: '400.00' })
      await flushPromises()
      planStep(wrapper).vm.$emit('set-new-income', 0, '450.00')
      await flushPromises()

      expect(lastPlan(budget)).toEqual({
        buckets: [{ bucket_id: 42, amount: '900.00' }],
        incomes: [{ income_source_id: 21, expected_amount: '3200.00' }],
        new_incomes: [{ name: 'Freelance', expected_amount: '450.00' }],
      })
      expect(planStep(wrapper).props('newIncomes')).toEqual([
        { name: 'Freelance', amount: '450.00' },
      ])

      planStep(wrapper).vm.$emit('remove-income', 0)
      await flushPromises()
      expect(lastPlan(budget).new_incomes).toEqual([])
    })

    it('undoes a change the server refuses, back to the previous value', async () => {
      const { wrapper, budget } = await toPlan()
      planStep(wrapper).vm.$emit('set-bucket', 42, '900.00')
      planStep(wrapper).vm.$emit('set-income', 21, '3200.00')
      planStep(wrapper).vm.$emit('add-income', { name: 'Freelance', amount: '400.00' })
      await flushPromises()

      budget.previewClose.mockRejectedValue(new Error('Amount must be greater than or equal to 0'))
      for (const [event, ...args] of [
        ['set-bucket', 42, '1.00'],
        ['set-bucket', 43, '1.00'],
        ['set-income', 21, '1.00'],
        ['set-income', 22, '1.00'],
        ['set-new-income', 0, '1.00'],
        ['add-income', { name: 'Bad', amount: '1.00' }],
        ['remove-income', 0],
      ]) {
        planStep(wrapper).vm.$emit(event, ...args)
        await flushPromises()
      }
      expect(wrapper.get('[role="alert"]').text()).toBe('Amount must be greater than or equal to 0')

      budget.previewClose.mockResolvedValue(novemberPreview())
      planStep(wrapper).vm.$emit('set-bucket', 41, '1300.00')
      await flushPromises()
      expect(lastPlan(budget)).toEqual({
        buckets: [
          { bucket_id: 41, amount: '1300.00' },
          { bucket_id: 42, amount: '900.00' },
        ],
        incomes: [{ income_source_id: 21, expected_amount: '3200.00' }],
        new_incomes: [{ name: 'Freelance', expected_amount: '400.00' }],
      })
    })

    it('goes back to the leftover step with the choices kept', async () => {
      const { wrapper } = await toPlan()
      await wrapper.get('.step-actions button.secondary').trigger('click')
      expect(planStep(wrapper).exists()).toBe(false)
      expect(wrapper.get('form.close-review').attributes('style') ?? '').not.toContain(
        'display: none',
      )
      expect(choices(wrapper, 'Day to day')[1]).toEqual(['Move it to your savings fund', true])
    })

    it('starts the month with the decisions and the plan, then goes home', async () => {
      const { wrapper, budget } = await toPlan()
      planStep(wrapper).vm.$emit('set-bucket', 42, '900.00')
      await flushPromises()
      await wrapper.get('.step-actions button:not(.secondary)').trigger('click')
      await flushPromises()

      expect(budget.closeMonth).toHaveBeenCalledWith({
        buckets: [
          { bucket_id: 42, action: 'to_savings' },
          { bucket_id: 43, action: 'carry_over' },
        ],
        move_expected_expense_ids: [],
        paid_on: todayISO(),
        plan: { buckets: [{ bucket_id: 42, amount: '900.00' }], incomes: [], new_incomes: [] },
      })
      expect(push).toHaveBeenCalledWith('/')
    })

    it('starts the next month on the day its paycheck arrived', async () => {
      const { wrapper, budget } = await toPlan()
      const date = wrapper.get('.paycheck-date input')
      expect(wrapper.get('.paycheck-date').text()).toContain('When did the paycheck for')
      expect(date.attributes()).toMatchObject({ type: 'date', max: todayISO() })
      expect(date.element.value).toBe(todayISO())

      await date.setValue('2026-10-28')
      await wrapper.get('.step-actions button:not(.secondary)').trigger('click')
      await flushPromises()

      expect(budget.closeMonth).toHaveBeenCalledWith(
        expect.objectContaining({ paid_on: '2026-10-28' }),
      )
    })

    it('stays on step 2 and shows errors when starting fails', async () => {
      const { wrapper, budget } = await toPlan()
      budget.closeMonth.mockRejectedValue(new Error('Month is already closed'))
      await wrapper.get('.step-actions button:not(.secondary)').trigger('click')
      await flushPromises()
      expect(push).not.toHaveBeenCalled()
      expect(wrapper.get('[role="alert"]').text()).toBe('Month is already closed')
    })
  })
})
