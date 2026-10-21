import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import ExpenseFormView from '@/views/ExpenseFormView.vue'
import { useBudgetStore } from '@/stores/budget'
import { useCatalogStore } from '@/stores/catalog'
import { useExpensesStore } from '@/stores/expenses'
import { useReceiptsStore } from '@/stores/receipts'
import { useAssistantStore } from '@/stores/assistant'
import { rememberBucket } from '@/utils/preferences'
import { todayISO } from '@/utils/dates'
import {
  sampleCategories,
  sampleExpense,
  sampleMonth,
  samplePurchase,
  testingPinia,
} from './helpers'

const push = vi.fn()
let route = { params: {}, query: {} }
vi.mock('vue-router', async (importOriginal) => ({
  ...(await importOriginal()),
  useRoute: () => route,
  useRouter: () => ({ push }),
}))

async function mountForm({
  month = sampleMonth(),
  categories = sampleCategories(),
  expense,
  purchases = [],
} = {}) {
  const pinia = testingPinia({
    budget: { month },
    catalog: { categories, tags: [{ id: 1, name: 'food', expenses_count: 3 }] },
    purchases: { list: purchases },
  })
  const expenses = useExpensesStore(pinia)
  expenses.suggestion.mockResolvedValue(null)
  if (expense) expenses.fetch.mockResolvedValue(expense)
  const wrapper = mount(ExpenseFormView, {
    global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
  })
  await flushPromises()
  return { wrapper, expenses, budget: useBudgetStore(pinia), catalog: useCatalogStore(pinia) }
}

const chipLabels = (wrapper) =>
  wrapper.findAll('.chip-remove').map((b) => b.attributes('aria-label'))
const field = (wrapper, label) => wrapper.findAll('label').find((l) => l.text().startsWith(label))
const input = (wrapper, label) => field(wrapper, label).get('input, select, textarea')

async function fillBasics(wrapper, { amount = '12,5', description = 'Mercadona' } = {}) {
  await input(wrapper, 'Amount').setValue(amount)
  await input(wrapper, 'What was it?').setValue(description)
}

describe('ExpenseFormView', () => {
  beforeEach(() => {
    route = { params: {}, query: {} }
    push.mockReset()
  })
  afterEach(() => localStorage.clear())

  describe('new expense', () => {
    it('loads what it needs and picks sensible defaults', async () => {
      const { wrapper, budget, catalog } = await mountForm()

      expect(budget.loadCurrentMonth).toHaveBeenCalled()
      expect(catalog.loadCategories).toHaveBeenCalled()
      expect(catalog.loadTags).toHaveBeenCalled()
      expect(wrapper.get('h1').text()).toBe('New expense')
      expect(input(wrapper, 'Bucket').element.value).toBe('41')
      expect(input(wrapper, 'Category').element.value).toBe('63') // "Other"
      expect(input(wrapper, 'Date').element.value).toBe(todayISO())
      expect(wrapper.text()).toContain('Repeats every month')
      expect(wrapper.find('.confirm-button').exists()).toBe(false)
    })

    it('prefers the bucket from the link, then the last one used', async () => {
      route.query = { bucket: '42' }
      expect(input((await mountForm()).wrapper, 'Bucket').element.value).toBe('42')

      route.query = {}
      rememberBucket(42)
      expect(input((await mountForm()).wrapper, 'Bucket').element.value).toBe('42')

      rememberBucket(999)
      expect(input((await mountForm()).wrapper, 'Bucket').element.value).toBe('41')
    })

    it('falls back to the first category when there is no "Other"', async () => {
      const { wrapper } = await mountForm({ categories: sampleCategories().slice(0, 2) })
      expect(input(wrapper, 'Category').element.value).toBe('61')
    })

    it('asks to create a bucket first when there are none', async () => {
      const { wrapper } = await mountForm({
        month: sampleMonth({ allocations: [] }),
        categories: [],
      })
      expect(wrapper.find('form').exists()).toBe(false)
      expect(wrapper.text()).toContain('You need a bucket first.')
    })

    it('adds a paid expense, remembers the bucket and goes back to the dashboard', async () => {
      const { wrapper, expenses } = await mountForm()
      await fillBasics(wrapper)
      await input(wrapper, 'Bucket').setValue('42')
      await input(wrapper, 'Category').setValue('61')
      await wrapper.get('[aria-label="Add tag"]').setValue('weekly')
      await wrapper.get('[aria-label="Add tag"]').trigger('keydown', { key: 'Enter' })
      await input(wrapper, 'Date').setValue('2026-10-03')
      await input(wrapper, 'Note').setValue('  big shop ')
      await wrapper.get('form').trigger('submit')
      await flushPromises()

      expect(expenses.create).toHaveBeenCalledWith({
        amount: '12.50',
        description: 'Mercadona',
        bucket_id: 42,
        category_id: 61,
        tags: ['weekly'],
        purchase_id: null,
        note: 'big shop',
        status: 'confirmed',
        spent_on: '2026-10-03',
        repeats_monthly: false,
      })
      expect(localStorage.getItem('buckets.lastBucket')).toBe('42')
      expect(push).toHaveBeenCalledWith('/')
    })

    it('adds a repeating expense that is still expected', async () => {
      const { wrapper, expenses } = await mountForm()
      await fillBasics(wrapper, { amount: '10', description: 'Netflix' })
      await field(wrapper, 'Already paid').get('input').setValue(false)
      expect(wrapper.find('input[type="date"]').exists()).toBe(false)
      expect(wrapper.text()).toContain('It will show as expected')
      await field(wrapper, 'Repeats every month').get('input').setValue(true)
      await wrapper.get('form').trigger('submit')

      expect(expenses.create).toHaveBeenCalledWith(
        expect.objectContaining({
          status: 'expected',
          spent_on: null,
          note: null,
          repeats_monthly: true,
        }),
      )
    })

    it('validates amount and description before sending', async () => {
      const { wrapper, expenses } = await mountForm()
      await wrapper.get('form').trigger('submit')
      expect(wrapper.get('[role="alert"]').text()).toBe('Enter the amount, e.g. 12,50')

      await input(wrapper, 'Amount').setValue('0')
      await wrapper.get('form').trigger('submit')
      expect(wrapper.get('[role="alert"]').text()).toBe('Enter the amount, e.g. 12,50')

      await input(wrapper, 'Amount').setValue('5')
      await input(wrapper, 'What was it?').setValue('   ')
      await wrapper.get('form').trigger('submit')
      expect(wrapper.get('[role="alert"]').text()).toBe('What was it for?')
      expect(expenses.create).not.toHaveBeenCalled()
    })

    it('shows server errors and stays', async () => {
      const { wrapper, expenses } = await mountForm()
      expenses.create.mockRejectedValue(new Error('Bucket has been removed'))
      await fillBasics(wrapper)
      await wrapper.get('form').trigger('submit')
      await flushPromises()
      expect(wrapper.get('[role="alert"]').text()).toBe('Bucket has been removed')
      expect(push).not.toHaveBeenCalled()
    })

    describe('suggestions from earlier expenses', () => {
      it('fills bucket, category and tags from last time', async () => {
        const { wrapper, expenses } = await mountForm()
        expenses.suggestion.mockResolvedValue({ bucket_id: 42, category_id: 61, tags: ['food'] })
        await input(wrapper, 'What was it?').setValue(' Mercadona ')
        await input(wrapper, 'What was it?').trigger('change')
        await flushPromises()

        expect(expenses.suggestion).toHaveBeenCalledWith('Mercadona')
        expect(input(wrapper, 'Bucket').element.value).toBe('42')
        expect(input(wrapper, 'Category').element.value).toBe('61')
        expect(chipLabels(wrapper)).toEqual(['Remove tag food'])
      })

      it('never overrides choices the user made', async () => {
        const { wrapper, expenses } = await mountForm()
        expenses.suggestion.mockResolvedValue({ bucket_id: 42, category_id: 61, tags: ['food'] })
        await input(wrapper, 'Bucket').setValue('41')
        await input(wrapper, 'Bucket').trigger('change')
        await input(wrapper, 'Category').setValue('62')
        await input(wrapper, 'Category').trigger('change')
        await wrapper.get('[aria-label="Add tag"]').setValue('mine')
        await wrapper.get('[aria-label="Add tag"]').trigger('blur')
        await input(wrapper, 'What was it?').setValue('Mercadona')
        await input(wrapper, 'What was it?').trigger('change')
        await flushPromises()

        expect(input(wrapper, 'Bucket').element.value).toBe('41')
        expect(input(wrapper, 'Category').element.value).toBe('62')
        expect(chipLabels(wrapper)).toEqual(['Remove tag mine'])
      })

      it('ignores suggestions for buckets or categories that no longer exist', async () => {
        const { wrapper, expenses } = await mountForm()
        expenses.suggestion.mockResolvedValue({ bucket_id: 999, category_id: 999, tags: [] })
        await input(wrapper, 'What was it?').setValue('Old shop')
        await input(wrapper, 'What was it?').trigger('change')
        await flushPromises()
        expect(input(wrapper, 'Bucket').element.value).toBe('41')
        expect(input(wrapper, 'Category').element.value).toBe('63')
      })

      it('does nothing without a description, a suggestion, or when the request fails', async () => {
        const { wrapper, expenses } = await mountForm()
        await input(wrapper, 'What was it?').trigger('change')
        expect(expenses.suggestion).not.toHaveBeenCalled()

        expenses.suggestion.mockResolvedValue(null)
        await input(wrapper, 'What was it?').setValue('New place')
        await input(wrapper, 'What was it?').trigger('change')
        await flushPromises()

        expenses.suggestion.mockRejectedValue(new Error('offline'))
        await input(wrapper, 'What was it?').trigger('change')
        await flushPromises()
        expect(input(wrapper, 'Category').element.value).toBe('63')
      })
    })
  })

  describe('part of a purchase', () => {
    const iphone = samplePurchase()
    const drums = samplePurchase({ id: 2, name: 'E-drum kit', paid_off: true })

    it('offers purchases still being paid, and links the expense to one', async () => {
      const { wrapper, expenses } = await mountForm({ purchases: [iphone, drums] })
      const options = input(wrapper, 'Part of a purchase')
        .findAll('option')
        .map((o) => o.text())
      expect(options).toEqual(['No', 'iPhone'])

      await fillBasics(wrapper)
      await input(wrapper, 'Part of a purchase').setValue(1)
      await wrapper.get('form').trigger('submit')
      expect(expenses.create).toHaveBeenCalledWith(expect.objectContaining({ purchase_id: 1 }))
    })

    it('is hidden when there is nothing to pay off', async () => {
      const { wrapper } = await mountForm({ purchases: [drums] })
      expect(field(wrapper, 'Part of a purchase')).toBeUndefined()
    })

    it('keeps showing the paid off purchase an existing expense belongs to', async () => {
      route = { params: { id: '51' }, query: {} }
      const { wrapper } = await mountForm({
        purchases: [iphone, drums],
        expense: sampleExpense({ purchase_id: 2 }),
      })
      expect(input(wrapper, 'Part of a purchase').element.value).toBe('2')
      expect(input(wrapper, 'Part of a purchase').findAll('option')).toHaveLength(3)
    })
  })

  describe('editing', () => {
    beforeEach(() => {
      route = { params: { id: '51' }, query: {} }
    })

    it('loads the expense into the form', async () => {
      const { wrapper, expenses } = await mountForm({
        expense: sampleExpense({ tags: ['food'], note: 'weekly shop', repeats_monthly: true }),
      })

      expect(expenses.fetch).toHaveBeenCalledWith(51)
      expect(wrapper.get('h1').text()).toBe('Edit expense')
      expect(input(wrapper, 'Amount').element.value).toBe('40.50')
      expect(input(wrapper, 'Bucket').element.value).toBe('42')
      expect(input(wrapper, 'Date').element.value).toBe('2026-10-16')
      expect(input(wrapper, 'Note').element.value).toBe('weekly shop')
      expect(field(wrapper, 'Repeats every month').get('input').element.checked).toBe(true)
      expect(wrapper.text()).not.toContain("won't expect it")
    })

    it('stops repeating by unticking "Repeats every month"', async () => {
      const { wrapper, expenses } = await mountForm({
        expense: sampleExpense({ repeats_monthly: true }),
      })
      await field(wrapper, 'Repeats every month').get('input').setValue(false)
      expect(wrapper.text()).toContain(
        "Next months won't expect it anymore. This month stays as it is.",
      )

      await wrapper.get('form').trigger('submit')
      expect(expenses.update).toHaveBeenCalledWith(
        51,
        expect.objectContaining({ repeats_monthly: false }),
      )
    })

    it('starts repeating an existing expense', async () => {
      const { wrapper, expenses } = await mountForm({ expense: sampleExpense() })
      await field(wrapper, 'Repeats every month').get('input').setValue(true)
      expect(wrapper.text()).toContain('From next month it will show up as expected.')

      await wrapper.get('form').trigger('submit')
      expect(expenses.update).toHaveBeenCalledWith(
        51,
        expect.objectContaining({ repeats_monthly: true }),
      )
    })

    it('does not use suggestions while editing', async () => {
      const { wrapper, expenses } = await mountForm({ expense: sampleExpense() })
      await input(wrapper, 'What was it?').trigger('change')
      expect(expenses.suggestion).not.toHaveBeenCalled()
    })

    it('saves changes and returns to the bucket', async () => {
      const { wrapper, expenses } = await mountForm({ expense: sampleExpense() })
      await input(wrapper, 'Amount').setValue('41')
      await wrapper.get('form').trigger('submit')
      await flushPromises()

      expect(expenses.update).toHaveBeenCalledWith(
        51,
        expect.objectContaining({ amount: '41.00', status: 'confirmed' }),
      )
      expect(expenses.create).not.toHaveBeenCalled()
      expect(push).toHaveBeenCalledWith('/buckets/42')
    })

    it('marks an expected expense as paid today', async () => {
      const { wrapper, expenses } = await mountForm({
        expense: sampleExpense({ status: 'expected', spent_on: null, note: null }),
      })
      expect(wrapper.text()).toContain('It will show as expected')
      await field(wrapper, 'Already paid').get('input').setValue(true)
      expect(input(wrapper, 'Date').element.value).toBe(todayISO())
      await wrapper.get('form').trigger('submit')
      expect(expenses.update).toHaveBeenCalledWith(
        51,
        expect.objectContaining({ status: 'confirmed', spent_on: todayISO() }),
      )
    })

    it('deletes after confirmation and returns to the bucket', async () => {
      const { wrapper, expenses } = await mountForm({ expense: sampleExpense() })
      await wrapper.get('.confirm-button button').trigger('click')
      await wrapper.get('.confirm-prompt button').trigger('click')
      await flushPromises()

      expect(expenses.remove).toHaveBeenCalledWith(51)
      expect(push).toHaveBeenCalledWith('/buckets/42')
    })

    it('stays when deleting fails', async () => {
      const { wrapper, expenses } = await mountForm({ expense: sampleExpense() })
      expenses.remove.mockRejectedValue(new Error('Month is closed'))
      await wrapper.get('.confirm-button button').trigger('click')
      await wrapper.get('.confirm-prompt button').trigger('click')
      await flushPromises()
      expect(push).not.toHaveBeenCalled()
      expect(wrapper.get('[role="alert"]').text()).toBe('Month is closed')
    })
  })

  it('shows an error instead of the form when loading fails', async () => {
    const pinia = testingPinia()
    useBudgetStore(pinia).loadCurrentMonth.mockRejectedValue(new Error('Network down'))
    const wrapper = mount(ExpenseFormView, {
      global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
    })
    await flushPromises()

    expect(wrapper.get('[role="alert"]').text()).toBe("Couldn't load the form: Network down")
    expect(wrapper.find('form').exists()).toBe(false)
    expect(wrapper.text()).not.toContain('You need a bucket first')
  })

  it('shows loading until data arrives', () => {
    const pinia = testingPinia({ budget: { month: sampleMonth() } })
    const wrapper = mount(ExpenseFormView, {
      global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
    })
    expect(wrapper.text()).toContain('Loading…')
  })

  describe('from a receipt photo', () => {
    const receipt = (proposal) => ({
      id: 8,
      status: proposal ? 'to_review' : 'failed',
      proposal,
      model: 'buckets-qwen35-9b',
      error: proposal ? null : "Couldn't read it: blurry",
    })

    async function mountFromReceipt(found) {
      route = { params: {}, query: { receipt: '8' } }
      const pinia = testingPinia({
        budget: { month: sampleMonth() },
        catalog: { categories: sampleCategories(), tags: [] },
      })
      const receipts = useReceiptsStore(pinia)
      receipts.fetch.mockResolvedValue(found)
      const expenses = useExpensesStore(pinia)
      expenses.suggestion.mockResolvedValue({ bucket_id: 41, category_id: 63, tags: ['x'] })
      const wrapper = mount(ExpenseFormView, {
        global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub, ReceiptPhoto: true } },
      })
      await flushPromises()
      return { wrapper, receipts, expenses }
    }

    it('shows the photo, fills in what the model read, and accepts the receipt on save', async () => {
      const { wrapper, receipts, expenses } = await mountFromReceipt(
        receipt({
          description: 'Supermercado Ejemplo',
          amount: '15.25',
          spent_on: '2026-10-14',
          bucket_id: 42,
          category_id: 61,
          tags: ['food'],
          note: 'milk',
        }),
      )

      expect(receipts.fetch).toHaveBeenCalledWith(8)
      expect(wrapper.find('receipt-photo-stub').exists()).toBe(true)
      expect(wrapper.get('.prefill-note').text()).toContain(
        'Filled in from this receipt by buckets-qwen35-9b',
      )
      expect(input(wrapper, 'Amount').element.value).toBe('15,25')
      expect(input(wrapper, 'What was it?').element.value).toBe('Supermercado Ejemplo')

      await input(wrapper, 'What was it?').trigger('blur')
      await flushPromises()
      await wrapper.get('form').trigger('submit')
      await flushPromises()

      expect(expenses.create).toHaveBeenCalledWith(
        expect.objectContaining({
          amount: '15.25',
          description: 'Supermercado Ejemplo',
          bucket_id: 42,
          category_id: 61,
          tags: ['food'],
          note: 'milk',
          spent_on: '2026-10-14',
          receipt_id: 8,
        }),
      )
      expect(push).toHaveBeenCalledWith('/receipts')
    })

    it('keeps the defaults for unknown choices and missing values', async () => {
      const { wrapper, expenses } = await mountFromReceipt(
        receipt({ description: 'Bar', bucket_id: 999, category_id: 999 }),
      )
      expect(input(wrapper, 'Amount').element.value).toBe('')
      await input(wrapper, 'Amount').setValue('3,5')
      await wrapper.get('form').trigger('submit')
      expect(expenses.create).toHaveBeenCalledWith(
        expect.objectContaining({
          bucket_id: 41,
          category_id: 63,
          note: null,
          spent_on: todayISO(),
        }),
      )
    })

    it('says when the model could not read it, to fill it in by hand', async () => {
      const { wrapper } = await mountFromReceipt(receipt(null))
      expect(wrapper.get('.prefill-note').text()).toBe(
        "The model couldn't read it (Couldn't read it: blurry): fill it in by hand.",
      )
      expect(input(wrapper, 'Amount').element.value).toBe('')
    })
  })

  describe('filled in by the assistant', () => {
    const rent = {
      type: 'prefill',
      form: 'expense',
      values: {
        description: 'Rent',
        amount: '650.00',
        bucket_name: 'fixed',
        category_name: 'HOBBIES',
        paid: false,
        repeats_monthly: true,
        note: 'flat',
      },
    }

    async function mountWithPrefill(prefill, setup = null) {
      route = { params: {}, query: {} }
      const month = sampleMonth()
      month.allocations[1].bucket_name = 'Fixed'
      const pinia = testingPinia({
        budget: { month },
        catalog: { categories: sampleCategories(), tags: [] },
        assistant: { setup },
      })
      const assistant = useAssistantStore(pinia)
      assistant.takePrefill.mockImplementation(() => prefill)
      const expenses = useExpensesStore(pinia)
      expenses.suggestion.mockResolvedValue(null)
      const wrapper = mount(ExpenseFormView, {
        global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
      })
      await flushPromises()
      return { wrapper, assistant, expenses }
    }

    it('fills in a repeating expense, matching bucket and category by name', async () => {
      const { wrapper, expenses } = await mountWithPrefill(rent)

      expect(wrapper.get('.prefill-note').text()).toContain('click “Add expense”')
      expect(input(wrapper, 'Amount').element.value).toBe('650,00')
      await wrapper.get('form').trigger('submit')
      await flushPromises()

      expect(expenses.create).toHaveBeenCalledWith(
        expect.objectContaining({
          description: 'Rent',
          amount: '650.00',
          bucket_id: 42,
          category_id: 62,
          status: 'expected',
          spent_on: null,
          repeats_monthly: true,
          note: 'flat',
        }),
      )
      expect(push).toHaveBeenCalledWith('/')
    })

    it('keeps the defaults for names it does not know, paid by default', async () => {
      const { wrapper, expenses } = await mountWithPrefill({
        form: 'expense',
        values: { description: 'Gym', amount: '35.00', bucket_name: 'Nope', tags: ['sport'] },
      })
      await wrapper.get('form').trigger('submit')
      expect(expenses.create).toHaveBeenCalledWith(
        expect.objectContaining({
          bucket_id: 41,
          category_id: 63,
          status: 'confirmed',
          tags: ['sport'],
          repeats_monthly: false,
        }),
      )
    })

    it('stays for the next setup step, and goes home after the last', async () => {
      const setup = {
        steps: [{ form: 'expense' }, { form: 'expense' }],
        index: 0,
        statuses: ['pending', 'pending'],
      }
      const { wrapper, assistant } = await mountWithPrefill(rent, setup)
      assistant.stepSaved.mockImplementation(() => (assistant.setup.index += 1))

      await wrapper.get('form').trigger('submit')
      await flushPromises()
      expect(assistant.stepSaved).toHaveBeenCalledWith('expense')
      expect(push).not.toHaveBeenCalled()

      assistant.prefill = { ...rent }
      await flushPromises()
      expect(wrapper.find('.prefill-note').exists()).toBe(true)
      await wrapper.get('form').trigger('submit')
      await flushPromises()
      expect(push).toHaveBeenCalledWith('/')
    })

    it('ignores prefills while editing, from a receipt, or when loading failed', async () => {
      route = { params: { id: '51' }, query: {} }
      const pinia = testingPinia({
        budget: { month: sampleMonth() },
        catalog: { categories: sampleCategories(), tags: [] },
      })
      const assistant = useAssistantStore(pinia)
      useExpensesStore(pinia).fetch.mockResolvedValue(sampleExpense())
      mount(ExpenseFormView, {
        global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
      })
      await flushPromises()
      expect(assistant.takePrefill).not.toHaveBeenCalled()

      route = { params: {}, query: {} }
      const failing = testingPinia()
      useBudgetStore(failing).loadCurrentMonth.mockRejectedValue(new Error('down'))
      mount(ExpenseFormView, {
        global: { plugins: [failing], stubs: { RouterLink: RouterLinkStub } },
      })
      await flushPromises()
      expect(useAssistantStore(failing).takePrefill).not.toHaveBeenCalled()
    })
  })
})
