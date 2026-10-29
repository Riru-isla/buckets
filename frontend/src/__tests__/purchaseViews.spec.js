import { beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import { nextTick } from 'vue'
import PurchaseProgress from '@/components/PurchaseProgress.vue'
import PurchasesView from '@/views/PurchasesView.vue'
import PurchaseFormView from '@/views/PurchaseFormView.vue'
import PurchaseView from '@/views/PurchaseView.vue'
import { usePurchasesStore } from '@/stores/purchases'
import { useSavingsStore } from '@/stores/savings'
import { useAssistantStore } from '@/stores/assistant'
import { useBudgetStore } from '@/stores/budget'
import { samplePurchase, sampleMonth, testingPinia } from './helpers'

const push = vi.fn()
vi.mock('vue-router', async (importOriginal) => ({
  ...(await importOriginal()),
  useRoute: () => ({ params: { id: '1' } }),
  useRouter: () => ({ push }),
}))

const stubs = { RouterLink: RouterLinkStub }

describe('PurchaseProgress', () => {
  const mountProgress = (overrides) =>
    mount(PurchaseProgress, {
      props: { purchase: samplePurchase(overrides) },
      global: { plugins: [testingPinia()] },
    })

  it('shows what is paid, left and the payoff month', () => {
    const wrapper = mountProgress()
    expect(wrapper.get('[role="progressbar"]').attributes('aria-valuenow')).toBe('23')
    const figures = wrapper
      .findAll('.purchase-figures > *')
      .map((part) => part.text().replace(/\s+/g, ' '))
    expect(figures).toEqual(['300,00 € of 1.300,00 € paid', '1.000,00 € left'])
    expect(wrapper.get('.muted').text().replace(/\s+/g, ' ')).toBe(
      '200,00 € a month from Savings · 5 payments left, the last in March 2027',
    )
  })

  it('says "payment" for the last one and hides the payoff without a date', () => {
    expect(mountProgress({ payments_left: 1 }).get('.muted').text()).toContain('1 payment left')
    const noEstimate = mountProgress({ payments_left: 0, last_payment_month: null })
    expect(noEstimate.get('.muted').text().replace(/\s+/g, ' ')).toBe(
      '200,00 € a month from Savings',
    )
  })

  it('shows paid off purchases without a monthly line', () => {
    const wrapper = mountProgress({ paid_off: true, paid_amount: '1300.00', remaining: '0.00' })
    expect(wrapper.get('.purchase-figures strong').text()).toBe('Paid off')
    expect(wrapper.get('.bar-fill').classes()).toContain('done')
    expect(wrapper.find('.muted').exists()).toBe(false)
  })
})

describe('PurchasesView', () => {
  async function mountList(list = []) {
    const wrapper = mount(PurchasesView, {
      global: { plugins: [testingPinia({ purchases: { list } })], stubs },
    })
    await flushPromises()
    return { wrapper, purchases: usePurchasesStore() }
  }

  it('lists purchases being paid and paid off separately', async () => {
    const { wrapper, purchases } = await mountList([
      samplePurchase(),
      samplePurchase({ id: 2, name: 'E-drum kit', paid_off: true, monthly_amount: null }),
    ])
    expect(purchases.load).toHaveBeenCalled()
    expect(wrapper.get('[aria-labelledby="paying-title"]').text()).toContain('iPhone')
    expect(wrapper.get('[aria-labelledby="paid-off-title"]').text()).toContain('E-drum kit')
    const links = wrapper.findAllComponents(RouterLinkStub).map((l) => l.props('to'))
    expect(links).toEqual(['/purchases/new', '/purchases/1', '/purchases/2'])
  })

  it('has an empty state', async () => {
    const { wrapper } = await mountList()
    expect(wrapper.text()).toContain('Nothing yet.')
    expect(wrapper.find('[aria-labelledby="paying-title"]').exists()).toBe(false)
  })

  it('shows load errors', async () => {
    const pinia = testingPinia()
    usePurchasesStore(pinia).load.mockRejectedValue(new Error('Network down'))
    const wrapper = mount(PurchasesView, { global: { plugins: [pinia], stubs } })
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe("Couldn't load your purchases: Network down")
  })
})

describe('PurchaseFormView', () => {
  beforeEach(() => push.mockReset())

  const categories = [
    { id: 63, name: 'Other' },
    { id: 64, name: 'Shopping' },
  ]

  async function mountForm({ catalog = { categories }, month = sampleMonth() } = {}) {
    const pinia = testingPinia({
      budget: { month },
      catalog,
      savings: { balance: '1200.00', free: '1200.00' },
    })
    const purchases = usePurchasesStore(pinia)
    purchases.create.mockResolvedValue(samplePurchase({ id: 9 }))
    const wrapper = mount(PurchaseFormView, { global: { plugins: [pinia], stubs } })
    await flushPromises()
    return { wrapper, purchases }
  }

  const field = (wrapper, text) => wrapper.findAll('label').find((l) => l.text().startsWith(text))
  const input = (wrapper, text) => field(wrapper, text).get('input, select, textarea')

  async function basics(wrapper, { name = ' iPhone ', total = '1.300' } = {}) {
    await input(wrapper, 'What is it?').setValue(name)
    await input(wrapper, 'Total you will pay').setValue(total)
  }

  it('defaults to Shopping, the first bucket and monthly payments starting next month', async () => {
    const { wrapper } = await mountForm()
    expect(input(wrapper, 'Category').element.value).toBe('64')
    expect(input(wrapper, 'Paid from bucket').element.value).toBe('41')
    expect(input(wrapper, 'First monthly payment').element.value).toBe('next_month')
    expect(wrapper.get('input[value="parts"]').element.checked).toBe(true)
  })

  it('falls back to the first category and works without buckets', async () => {
    const { wrapper } = await mountForm({
      catalog: { categories: [{ id: 63, name: 'Other' }] },
      month: sampleMonth({ allocations: [] }),
    })
    expect(input(wrapper, 'Category').element.value).toBe('63')
    const empty = await mountForm({ catalog: { categories: [] } })
    expect(empty.wrapper.find('form').exists()).toBe(true)
  })

  it('buys outright from savings', async () => {
    const { wrapper, purchases } = await mountForm()
    await wrapper.get('input[value="outright"]').setValue(true)
    expect(wrapper.text()).toContain('Taken from your savings fund (1.200,00 € free right now).')
    expect(field(wrapper, 'Monthly payment')).toBeUndefined()
    await basics(wrapper, { name: 'E-drum kit', total: '800' })
    await input(wrapper, 'Note').setValue(' for the flat ')
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(purchases.create).toHaveBeenCalledWith({
      name: 'E-drum kit',
      category_id: 64,
      total_amount: '800.00',
      note: 'for the flat',
      upfront: { amount: '800.00', source: 'savings' },
    })
    expect(push).toHaveBeenCalledWith('/purchases/9')
    expect(useAssistantStore().stepSaved).toHaveBeenCalledWith('purchase')
  })

  it('pays from a savings goal, outright or upfront', async () => {
    const pinia = testingPinia({
      budget: { month: sampleMonth() },
      catalog: { categories },
      savings: { balance: '1200.00', free: '400.00', goals: [{ id: 5, name: 'E-drums' }] },
    })
    const purchases = usePurchasesStore(pinia)
    purchases.create.mockResolvedValue({ id: 9 })
    const wrapper = mount(PurchaseFormView, { global: { plugins: [pinia], stubs } })
    await flushPromises()

    expect(
      input(wrapper, 'Upfront paid from')
        .findAll('option')
        .map((o) => o.text()),
    ).toEqual(['My free savings', 'Goal: E-drums', 'Somewhere else'])
    await input(wrapper, 'Upfront paid from').setValue('other')
    await wrapper.get('input[value="outright"]').setValue(true)
    await basics(wrapper, { name: 'E-drum kit', total: '800' })
    await wrapper.get('form').trigger('submit')
    expect(purchases.create).toHaveBeenLastCalledWith(
      expect.objectContaining({ upfront: { amount: '800.00', source: 'savings' } }),
    )

    await input(wrapper, 'Paid from').setValue('goal:5')
    await wrapper.get('form').trigger('submit')
    expect(purchases.create).toHaveBeenLastCalledWith(
      expect.objectContaining({
        upfront: { amount: '800.00', source: 'savings', savings_goal_id: 5 },
      }),
    )

    await wrapper.get('input[value="parts"]').setValue(true)
    await input(wrapper, 'Paid upfront').setValue('300')
    await input(wrapper, 'Monthly payment').setValue('100')
    await wrapper.get('form').trigger('submit')
    expect(purchases.create).toHaveBeenLastCalledWith(
      expect.objectContaining({
        upfront: { amount: '300.00', source: 'savings', savings_goal_id: 5 },
      }),
    )
  })

  it('finances with an upfront from savings and a monthly payment', async () => {
    const { wrapper, purchases } = await mountForm()
    await basics(wrapper)
    await input(wrapper, 'Paid upfront').setValue('300')
    await input(wrapper, 'Upfront paid from').setValue('other')
    await input(wrapper, 'Monthly payment').setValue('200')
    await input(wrapper, 'Paid from bucket').setValue(42)
    await input(wrapper, 'First monthly payment').setValue('this_month')
    await wrapper.get('form').trigger('submit')

    expect(purchases.create).toHaveBeenCalledWith({
      name: 'iPhone',
      category_id: 64,
      total_amount: '1300.00',
      note: null,
      monthly_amount: '200.00',
      bucket_id: 42,
      first_payment: 'this_month',
      upfront: { amount: '300.00', source: 'other' },
    })
  })

  it('records something already being paid off, without an upfront when left empty', async () => {
    const { wrapper, purchases } = await mountForm()
    await wrapper.get('input[value="existing"]').setValue(true)
    expect(field(wrapper, 'Upfront paid from')).toBeUndefined()
    await basics(wrapper, { name: 'Revolut loan', total: '3000' })
    await input(wrapper, 'Already paid before using Buckets').setValue('1200')
    await input(wrapper, 'Monthly payment').setValue('300')
    await wrapper.get('form').trigger('submit')
    expect(purchases.create.mock.lastCall[0].upfront).toEqual({
      amount: '1200.00',
      source: 'before_tracking',
    })

    await input(wrapper, 'Already paid before using Buckets').setValue('  ')
    await wrapper.get('form').trigger('submit')
    expect(purchases.create.mock.lastCall[0].upfront).toBeNull()

    await wrapper.get('input[value="parts"]').setValue(true)
    expect(field(wrapper, 'Paid upfront')).toBeDefined()
  })

  it('validates before sending', async () => {
    const { wrapper, purchases } = await mountForm()
    const alert = async () => {
      await wrapper.get('form').trigger('submit')
      return wrapper.get('[role="alert"]').text()
    }
    expect(await alert()).toBe('Give the purchase a name.')
    await input(wrapper, 'What is it?').setValue('Bike')
    expect(await alert()).toBe('Enter the total you will pay, e.g. 1300')
    await input(wrapper, 'Total you will pay').setValue('0')
    expect(await alert()).toBe('Enter the total you will pay, e.g. 1300')
    await input(wrapper, 'Total you will pay').setValue('5000')
    expect(await alert()).toBe('Enter the monthly payment, e.g. 200')
    await input(wrapper, 'Monthly payment').setValue('0')
    expect(await alert()).toBe('Enter the monthly payment, e.g. 200')
    await input(wrapper, 'Monthly payment').setValue('100')
    await input(wrapper, 'Paid upfront').setValue('lots')
    expect(await alert()).toBe('Enter the amount already paid, e.g. 300')
    expect(purchases.create).not.toHaveBeenCalled()
  })

  it('shows server errors and stays', async () => {
    const { wrapper, purchases } = await mountForm()
    purchases.create.mockRejectedValue(
      new Error('Your savings fund has 1200.00, not enough for 1300.00'),
    )
    await wrapper.get('input[value="outright"]').setValue(true)
    await basics(wrapper)
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe(
      'Your savings fund has 1200.00, not enough for 1300.00',
    )
    expect(push).not.toHaveBeenCalled()
  })

  it('lets you pick another category', async () => {
    const { wrapper, purchases } = await mountForm()
    await input(wrapper, 'Category').setValue(63)
    await wrapper.get('input[value="outright"]').setValue(true)
    await basics(wrapper)
    await wrapper.get('form').trigger('submit')
    expect(purchases.create.mock.lastCall[0].category_id).toBe(63)
  })

  describe('filled in by the assistant', () => {
    const xbox = {
      type: 'prefill',
      form: 'purchase',
      path: '/purchases/new',
      values: {
        name: 'Xbox',
        total_amount: '1500.00',
        how: 'parts',
        upfront_amount: '500.00',
        upfront_source: 'goal:5',
        monthly_amount: '100.00',
        bucket_id: 42,
        category_id: 63,
        first_payment: 'this_month',
        note: 'Birthday',
      },
    }

    function setup(prefill) {
      const pinia = testingPinia({
        budget: { month: sampleMonth() },
        catalog: { categories },
        savings: { balance: '1200.00', free: '400.00', goals: [{ id: 5, name: 'BMW' }] },
      })
      const assistant = useAssistantStore(pinia)
      if (prefill) assistant.takePrefill.mockReturnValueOnce(prefill)
      const purchases = usePurchasesStore(pinia)
      purchases.create.mockResolvedValue(samplePurchase({ id: 9 }))
      const wrapper = mount(PurchaseFormView, { global: { plugins: [pinia], stubs } })
      return { wrapper, assistant, purchases }
    }

    it('opens with the values, for the user to check and save', async () => {
      const { wrapper, assistant, purchases } = setup(xbox)
      await flushPromises()

      expect(assistant.takePrefill).toHaveBeenCalledWith('purchase')
      expect(wrapper.get('.prefill-note').text()).toContain('Filled in by the assistant')
      expect(input(wrapper, 'What is it?').element.value).toBe('Xbox')
      expect(input(wrapper, 'Total you will pay').element.value).toBe('1500,00')
      expect(wrapper.get('input[value="parts"]').element.checked).toBe(true)
      expect(input(wrapper, 'Paid upfront').element.value).toBe('500,00')
      expect(input(wrapper, 'Upfront paid from').element.value).toBe('goal:5')
      expect(input(wrapper, 'Monthly payment').element.value).toBe('100,00')
      expect(purchases.create).not.toHaveBeenCalled()

      await wrapper.get('form').trigger('submit')
      expect(purchases.create).toHaveBeenCalledWith({
        name: 'Xbox',
        category_id: 63,
        total_amount: '1500.00',
        note: 'Birthday',
        monthly_amount: '100.00',
        bucket_id: 42,
        first_payment: 'this_month',
        upfront: { amount: '500.00', source: 'savings', savings_goal_id: 5 },
      })
    })

    it('keeps the defaults for choices that do not exist and values left out', async () => {
      const { wrapper, purchases } = setup({
        ...xbox,
        values: {
          name: 'Xbox',
          total_amount: '1500.00',
          how: 'sideways',
          monthly_amount: '100.00',
          upfront_source: 'goal:77',
          bucket_id: 999,
          category_id: 999,
        },
      })
      await flushPromises()
      expect(input(wrapper, 'Paid upfront').element.value).toBe('')
      await wrapper.get('form').trigger('submit')

      expect(purchases.create).toHaveBeenCalledWith(
        expect.objectContaining({
          category_id: 64,
          bucket_id: 41,
          first_payment: 'next_month',
          note: null,
          upfront: null,
        }),
      )
    })

    it('fills in an outright purchase and a form left with no name', async () => {
      const { wrapper } = setup({
        ...xbox,
        values: { how: 'outright', total_amount: '800.00', upfront_source: 'savings' },
      })
      await flushPromises()
      expect(wrapper.get('input[value="outright"]').element.checked).toBe(true)
      expect(input(wrapper, 'What is it?').element.value).toBe('')
    })

    it('fills in a form that is already open, once it has loaded', async () => {
      const { wrapper, assistant } = setup()
      assistant.prefill = { ...xbox }
      await nextTick()
      expect(assistant.takePrefill).not.toHaveBeenCalled() // still loading

      await flushPromises()
      expect(wrapper.find('.prefill-note').exists()).toBe(false)

      assistant.takePrefill.mockReturnValueOnce(xbox)
      assistant.prefill = { ...xbox, values: { ...xbox.values } }
      await flushPromises()
      expect(input(wrapper, 'What is it?').element.value).toBe('Xbox')
      expect(wrapper.find('.prefill-note').exists()).toBe(true)
    })
  })

  it('ignores the assistant when the form could not load', async () => {
    const pinia = testingPinia()
    useBudgetStore(pinia).loadCurrentMonth.mockRejectedValue(new Error('Network down'))
    const assistant = useAssistantStore(pinia)
    mount(PurchaseFormView, { global: { plugins: [pinia], stubs } })
    await flushPromises()
    assistant.prefill = { form: 'purchase', values: {} }
    await flushPromises()
    expect(assistant.takePrefill).not.toHaveBeenCalled()
  })

  it('shows an error instead of the form when loading fails', async () => {
    const pinia = testingPinia()
    useBudgetStore(pinia).loadCurrentMonth.mockRejectedValue(new Error('Network down'))
    const wrapper = mount(PurchaseFormView, { global: { plugins: [pinia], stubs } })
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe("Couldn't load the form: Network down")
    expect(wrapper.find('form').exists()).toBe(false)
  })

  it('shows loading first and works with an unknown savings balance', async () => {
    const pinia = testingPinia({ budget: { month: sampleMonth() }, catalog: { categories } })
    const wrapper = mount(PurchaseFormView, { global: { plugins: [pinia], stubs } })
    expect(wrapper.text()).toContain('Loading…')
    await flushPromises()
    await wrapper.get('input[value="outright"]').setValue(true)
    expect(wrapper.text()).toContain('(0,00 € free right now)')
  })
})

describe('PurchaseView', () => {
  beforeEach(() => push.mockReset())

  async function mountDetail(purchase = samplePurchase()) {
    const pinia = testingPinia({ purchases: { current: purchase } })
    const purchases = usePurchasesStore(pinia)
    const wrapper = mount(PurchaseView, { global: { plugins: [pinia], stubs } })
    await flushPromises()
    return { wrapper, purchases }
  }

  describe('note', () => {
    const note = (wrapper) => wrapper.get('[aria-labelledby="note-title"]')
    const button = (wrapper, label) =>
      note(wrapper)
        .findAll('button')
        .find((b) => b.text() === label)

    it('shows the note as written, and edits it in place', async () => {
      const { wrapper, purchases } = await mountDetail(
        samplePurchase({ note: 'Price 1.200 €\nThe loan adds 100 €' }),
      )
      expect(note(wrapper).get('.purchase-note').text()).toBe('Price 1.200 €\nThe loan adds 100 €')

      await button(wrapper, 'Edit').trigger('click')
      const box = note(wrapper).get('textarea')
      expect(box.element.value).toBe('Price 1.200 €\nThe loan adds 100 €')
      await box.setValue('  Paid off in December  ')
      await note(wrapper).get('form').trigger('submit')
      await flushPromises()

      expect(purchases.update).toHaveBeenCalledWith(1, { note: 'Paid off in December' })
      expect(note(wrapper).find('form').exists()).toBe(false)
    })

    it('adds a note, removes it when saved empty, and can cancel', async () => {
      const { wrapper, purchases } = await mountDetail(samplePurchase({ note: null }))
      expect(note(wrapper).text()).toContain('No note yet.')

      await button(wrapper, 'Add a note').trigger('click')
      expect(note(wrapper).get('textarea').element.value).toBe('')
      await button(wrapper, 'Cancel').trigger('click')
      expect(note(wrapper).find('form').exists()).toBe(false)

      await button(wrapper, 'Add a note').trigger('click')
      await note(wrapper).get('textarea').setValue('   ')
      await note(wrapper).get('form').trigger('submit')
      await flushPromises()
      expect(purchases.update).toHaveBeenCalledWith(1, { note: null })
    })

    it('keeps the note open and says why when saving fails', async () => {
      const { wrapper, purchases } = await mountDetail(samplePurchase({ note: 'x' }))
      purchases.update.mockRejectedValue(new Error('Note is too long'))
      await button(wrapper, 'Edit').trigger('click')
      await note(wrapper).get('form').trigger('submit')
      await flushPromises()

      expect(note(wrapper).get('[role="alert"]').text()).toBe('Note is too long')
      expect(note(wrapper).find('form').exists()).toBe(true)
    })
  })

  it('loads and shows the purchase with every payment', async () => {
    const { wrapper, purchases } = await mountDetail(samplePurchase({ note: 'For work' }))
    expect(purchases.fetch).toHaveBeenCalledWith(1)
    expect(wrapper.get('h1').text()).toBe('iPhone')
    expect(wrapper.text()).toContain('For work')
    const rows = wrapper.findAll('[aria-labelledby="payments-title"] .expense-row')
    expect(rows.map((r) => r.get('.expense-meta').text().replace(/\s+/g, ' '))).toEqual([
      'Savings · expected this month',
      'From savings · 17 Oct',
    ])
    expect(rows[0].classes()).toEqual(
      expect.arrayContaining(['expected', 'colored-row', 'bucket-teal']),
    )
    expect(rows[1].classes()).not.toContain('colored-row')
    expect(wrapper.find('.confirm-button').exists()).toBe(false)
  })

  it('changes the monthly payment', async () => {
    const { wrapper, purchases } = await mountDetail()
    await wrapper.get('[aria-label="Edit Monthly payment"]').trigger('click')
    await wrapper.get('input[aria-label="Monthly payment"]').setValue('250')
    await wrapper.get('input[aria-label="Monthly payment"]').trigger('keydown.enter')
    expect(purchases.update).toHaveBeenCalledWith(1, { monthly_amount: '250.00' })

    purchases.update.mockRejectedValue(new Error('Monthly amount must be greater than 0'))
    await wrapper.get('[aria-label="Edit Monthly payment"]').trigger('click')
    await wrapper.get('input[aria-label="Monthly payment"]').setValue('1')
    await wrapper.get('input[aria-label="Monthly payment"]').trigger('keydown.enter')
    await flushPromises()
    expect(wrapper.get('[aria-label="Progress"] [role="alert"]').text()).toBe(
      'Monthly amount must be greater than 0',
    )
  })

  describe('paying extra', () => {
    it('previews what changes, then pays and clears the form', async () => {
      const { wrapper, purchases } = await mountDetail()
      purchases.simulate.mockResolvedValue({
        payments_left: 5,
        payments_left_after: 4,
        months_saved: 1,
        remaining_after: '700.00',
        last_payment_month: '2027-03-01',
        last_payment_month_after: '2027-02-01',
      })
      await wrapper.get('[aria-label="Extra amount"]').setValue('300')
      await wrapper.get('.step-actions button.secondary').trigger('click')
      await flushPromises()

      expect(purchases.simulate).toHaveBeenCalledWith(1, '300.00')
      expect(wrapper.get('.simulation').text().replace(/\s+/g, ' ')).toBe(
        '4 payments left instead of 5: done in February 2027 instead of March 2027.',
      )

      await wrapper.get('[aria-label="Paid from"]').setValue('other')
      await wrapper.get('form').trigger('submit')
      await flushPromises()
      expect(purchases.pay).toHaveBeenCalledWith(1, {
        amount: '300.00',
        source: 'other',
        description: 'Extra payment',
      })
      expect(wrapper.get('[aria-label="Extra amount"]').element.value).toBe('')
      expect(wrapper.find('.simulation').exists()).toBe(false)
    })

    it('explains payoffs and amounts that change no payment count', async () => {
      const { wrapper, purchases } = await mountDetail()
      await wrapper.get('[aria-label="Extra amount"]').setValue('1000')
      purchases.simulate.mockResolvedValue({
        payments_left: 5,
        payments_left_after: 0,
        months_saved: 5,
      })
      await wrapper.get('.step-actions button.secondary').trigger('click')
      await flushPromises()
      expect(wrapper.get('.simulation').text()).toBe('That pays it off completely.')

      await wrapper.get('[aria-label="Extra amount"]').setValue('50')
      expect(wrapper.find('.simulation').exists()).toBe(false)
      purchases.simulate.mockResolvedValue({
        payments_left: 5,
        payments_left_after: 5,
        months_saved: 0,
        remaining_after: '950.00',
      })
      await wrapper.get('.step-actions button.secondary').trigger('click')
      await flushPromises()
      expect(wrapper.get('.simulation').text()).toBe(
        '950,00 € left afterwards, same number of payments.',
      )
    })

    it('validates the amount and shows payment errors', async () => {
      const { wrapper, purchases } = await mountDetail()
      await wrapper.get('.step-actions button.secondary').trigger('click')
      expect(wrapper.get('[aria-labelledby="extra-title"] [role="alert"]').text()).toBe(
        'Enter an amount, e.g. 300',
      )
      await wrapper.get('form').trigger('submit')
      expect(purchases.simulate).not.toHaveBeenCalled()
      expect(purchases.pay).not.toHaveBeenCalled()

      purchases.pay.mockRejectedValue(
        new Error('Your savings fund has 100.00, not enough for 300.00'),
      )
      await wrapper.get('[aria-label="Extra amount"]').setValue('300')
      await wrapper.get('form').trigger('submit')
      await flushPromises()
      expect(wrapper.get('[aria-labelledby="extra-title"] [role="alert"]').text()).toBe(
        'Your savings fund has 100.00, not enough for 300.00',
      )
      expect(wrapper.get('[aria-label="Extra amount"]').element.value).toBe('300')
    })
  })

  it('hides paying and editing for paid off purchases', async () => {
    const { wrapper } = await mountDetail(samplePurchase({ paid_off: true }))
    expect(wrapper.find('[aria-labelledby="extra-title"]').exists()).toBe(false)
    expect(wrapper.find('[aria-label="Edit Monthly payment"]').exists()).toBe(false)
  })

  it('deletes a purchase without payments, after confirmation', async () => {
    const { wrapper, purchases } = await mountDetail(
      samplePurchase({ payments: [], monthly_amount: null }),
    )
    expect(wrapper.text()).toContain('No payments yet.')
    await wrapper.get('.confirm-button button').trigger('click')
    await wrapper.get('.confirm-prompt button').trigger('click')
    await flushPromises()
    expect(purchases.remove).toHaveBeenCalledWith(1)
    expect(push).toHaveBeenCalledWith('/purchases')

    purchases.remove.mockRejectedValue(new Error('This purchase has payments'))
    push.mockReset()
    await wrapper.get('.confirm-button button').trigger('click')
    await wrapper.get('.confirm-prompt button').trigger('click')
    await flushPromises()
    expect(push).not.toHaveBeenCalled()
  })

  it('can pay extra from a savings goal', async () => {
    const pinia = testingPinia({
      purchases: { current: samplePurchase() },
      savings: { goals: [{ id: 5, name: 'Phone' }] },
    })
    const purchases = usePurchasesStore(pinia)
    const wrapper = mount(PurchaseView, { global: { plugins: [pinia], stubs } })
    await flushPromises()

    expect(useSavingsStore(pinia).load).toHaveBeenCalled()
    const from = wrapper.get('[aria-label="Paid from"]')
    expect(from.findAll('option').map((o) => o.text())).toEqual([
      'From my free savings',
      'From goal: Phone',
      'From somewhere else',
    ])
    await wrapper.get('[aria-label="Extra amount"]').setValue('300')
    await from.setValue('goal:5')
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(purchases.pay).toHaveBeenCalledWith(1, {
      amount: '300.00',
      source: 'savings',
      savings_goal_id: 5,
      description: 'Extra payment',
    })
  })

  it('works when the savings goals fail to load', async () => {
    const pinia = testingPinia({ purchases: { current: samplePurchase() } })
    useSavingsStore(pinia).load.mockRejectedValue(new Error('offline'))
    const wrapper = mount(PurchaseView, { global: { plugins: [pinia], stubs } })
    await flushPromises()

    expect(wrapper.get('[aria-label="Paid from"]').findAll('option')).toHaveLength(2)
    expect(wrapper.find('[role="alert"]').exists()).toBe(false)
  })

  it('shows loading, then load errors', async () => {
    const pinia = testingPinia()
    usePurchasesStore(pinia).fetch.mockRejectedValue(new Error('Resource not found'))
    const wrapper = mount(PurchaseView, { global: { plugins: [pinia], stubs } })
    expect(wrapper.text()).toContain('Loading…')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe(
      "Couldn't load this purchase: Resource not found",
    )
  })
})
