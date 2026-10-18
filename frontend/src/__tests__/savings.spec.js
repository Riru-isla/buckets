import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { flushPromises, mount } from '@vue/test-utils'
import { api } from '@/api/client'
import { useSavingsStore } from '@/stores/savings'
import SavingsView from '@/views/SavingsView.vue'
import SavingsGoals from '@/components/SavingsGoals.vue'
import { paymentSource } from '@/utils/savings'
import { testingPinia } from './helpers'

vi.mock('@/api/client', () => ({
  api: { get: vi.fn(), post: vi.fn(), patch: vi.fn(), delete: vi.fn() },
}))

const fund = {
  balance: '250.00',
  set_aside: '0.00',
  free: '250.00',
  goals: [],
  movements: [
    {
      id: 2,
      kind: 'withdrawal',
      amount: '-50.00',
      balance_after: '250.00',
      description: 'Concert',
      occurred_on: '2026-11-03',
      bucket_color: null,
    },
    {
      id: 1,
      kind: 'month_leftover',
      amount: '300.00',
      balance_after: '300.00',
      description: 'Leftover from Day to day, October 2026',
      occurred_on: '2026-10-31',
      bucket_color: 'violet',
    },
  ],
}

const fundWithGoals = {
  ...fund,
  set_aside: '250.00',
  free: '0.00',
  goals: [
    {
      id: 5,
      name: 'BMW',
      amount: '200.00',
      target_amount: '800.00',
      remaining: '600.00',
      position: 0,
    },
    { id: 6, name: 'E-drums', amount: '50.00', target_amount: null, remaining: null, position: 1 },
  ],
  movements: [{ ...fund.movements[0], savings_goal_name: 'BMW', savings_goal_id: 5 }],
}

describe('savings store', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    vi.clearAllMocks()
  })

  it('loads the fund', async () => {
    api.get.mockResolvedValue(fund)
    const savings = useSavingsStore()
    expect(savings.balance).toBeNull()

    await savings.load()

    expect(api.get).toHaveBeenCalledWith('/savings')
    expect(savings.balance).toBe('250.00')
    expect(savings.movements).toHaveLength(2)
  })

  it('adds and takes out money', async () => {
    api.post.mockResolvedValue(fund)
    const savings = useSavingsStore()

    await savings.deposit('200.00', 'Gift')
    await savings.withdraw('50.00', 'Concert')

    expect(api.post).toHaveBeenNthCalledWith(1, '/savings/movements', {
      kind: 'deposit',
      amount: '200.00',
      description: 'Gift',
    })
    expect(api.post).toHaveBeenNthCalledWith(2, '/savings/movements', {
      kind: 'withdrawal',
      amount: '50.00',
      description: 'Concert',
    })
    expect(savings.balance).toBe('250.00')
  })

  it('adds to or takes from a goal', async () => {
    api.post.mockResolvedValue(fund)
    const savings = useSavingsStore()

    await savings.deposit('200.00', 'Gift', 5)
    await savings.withdraw('50.00', 'Helmet', 5)

    expect(api.post.mock.calls.map((c) => c[1].savings_goal_id)).toEqual([5, 5])
  })

  it('creates, changes and removes goals, keeping the fund in sync', async () => {
    const withGoal = { ...fundWithGoals }
    api.post.mockResolvedValue(withGoal)
    api.patch.mockResolvedValue(withGoal)
    api.delete.mockResolvedValue(fund)
    const savings = useSavingsStore()

    await savings.createGoal({ name: 'BMW', amount: '600.00', target_amount: '6000.00' })
    expect(api.post).toHaveBeenCalledWith('/savings/goals', {
      name: 'BMW',
      amount: '600.00',
      target_amount: '6000.00',
    })
    expect(savings).toMatchObject({ free: '0.00', setAside: '250.00', goals: withGoal.goals })

    await savings.updateGoal(5, { amount: '100.00' })
    expect(api.patch).toHaveBeenCalledWith('/savings/goals/5', { amount: '100.00' })

    api.post.mockResolvedValue({ ...withGoal, free: '50.00' })
    await savings.moveGoal(5, 'remove', '50.00')
    expect(api.post).toHaveBeenLastCalledWith('/savings/goals/5/move', {
      direction: 'remove',
      amount: '50.00',
    })
    expect(savings.free).toBe('50.00')

    await savings.removeGoal(5)
    expect(api.delete).toHaveBeenCalledWith('/savings/goals/5')
    expect(savings.goals).toEqual([])
  })
})

describe('paymentSource', () => {
  it('turns a "paid from" choice into payment fields', () => {
    expect(paymentSource('savings')).toEqual({ source: 'savings' })
    expect(paymentSource('other')).toEqual({ source: 'other' })
    expect(paymentSource('goal:12')).toEqual({ source: 'savings', savings_goal_id: 12 })
  })
})

describe('SavingsView', () => {
  async function mountView(state = fund) {
    const pinia = testingPinia({ savings: { ...state, setAside: state.set_aside } })
    const wrapper = mount(SavingsView, { global: { plugins: [pinia] } })
    await flushPromises()
    return { wrapper, savings: useSavingsStore() }
  }

  it('shows the balance and the history', async () => {
    const { wrapper, savings } = await mountView()
    expect(savings.load).toHaveBeenCalled()
    expect(wrapper.get('h1').text()).toBe('250,00 €')
    const rows = wrapper.findAll('.movement')
    expect(rows.map((r) => r.get('.expense-description').text())).toEqual([
      'Concert',
      'Leftover from Day to day, October 2026',
    ])
    expect(rows[0].get('.expense-side').text()).toBe('-50,00 €')
    expect(rows[1].get('.expense-side').text()).toBe('+300,00 €')
    expect(rows[1].get('.expense-meta').text()).toBe('31 Oct · balance 300,00 €')
    expect(rows[0].classes()).not.toContain('colored-row')
    expect(rows[1].classes()).toEqual(expect.arrayContaining(['colored-row', 'bucket-violet']))
  })

  it('shows the whole fund as one number without goals', async () => {
    const { wrapper } = await mountView({ ...fund, free: null })
    expect(wrapper.get('.eyebrow').text()).toBe('Savings fund')
    expect(wrapper.get('h1').text()).toBe('250,00 €')
    expect(wrapper.find('.fund-split').exists()).toBe(false)
  })

  it('has an empty state and no balance before loading', async () => {
    const { wrapper } = await mountView({ balance: null, movements: [] })
    expect(wrapper.find('h1').exists()).toBe(false)
    expect(wrapper.text()).toContain('Nothing yet.')
  })

  it('adds money and clears the form', async () => {
    const { wrapper, savings } = await mountView()
    expect(wrapper.get('button[type="submit"]').text()).toBe('Add to savings')
    await wrapper.get('[aria-label="Amount"]').setValue('200')
    await wrapper.get('[aria-label="What for"]').setValue('  Birthday money ')
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(savings.deposit).toHaveBeenCalledWith('200.00', 'Birthday money', null)
    expect(wrapper.get('[aria-label="Amount"]').element.value).toBe('')
  })

  it('takes money out', async () => {
    const { wrapper, savings } = await mountView()
    await wrapper.get('input[value="withdrawal"]').setValue(true)
    expect(wrapper.get('button[type="submit"]').text()).toBe('Take out of savings')
    expect(wrapper.get('[aria-label="What for"]').attributes('placeholder')).toBe(
      'e.g. Concert tickets',
    )
    await wrapper.get('[aria-label="Amount"]').setValue('50,5')
    await wrapper.get('form').trigger('submit')

    expect(savings.withdraw).toHaveBeenCalledWith('50.50', '', null)

    await wrapper.get('input[value="deposit"]').setValue(true)
    expect(wrapper.get('button[type="submit"]').text()).toBe('Add to savings')
  })

  it('validates the amount and shows server errors', async () => {
    const { wrapper, savings } = await mountView()
    await wrapper.get('form').trigger('submit')
    expect(wrapper.get('[role="alert"]').text()).toBe('Enter an amount, e.g. 200')

    await wrapper.get('[aria-label="Amount"]').setValue('0')
    await wrapper.get('form').trigger('submit')
    expect(savings.deposit).not.toHaveBeenCalled()

    savings.withdraw.mockRejectedValue(
      new Error('Your savings fund has 250.00, not enough for 300.00'),
    )
    await wrapper.get('input[value="withdrawal"]').setValue(true)
    await wrapper.get('[aria-label="Amount"]').setValue('300')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe(
      'Your savings fund has 250.00, not enough for 300.00',
    )
    expect(wrapper.get('[aria-label="Amount"]').element.value).toBe('300')
  })

  it('shows load errors', async () => {
    const pinia = testingPinia()
    useSavingsStore(pinia).load.mockRejectedValue(new Error('Network down'))
    const wrapper = mount(SavingsView, { global: { plugins: [pinia] } })
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe("Couldn't load your savings: Network down")
  })
})

describe('SavingsView with goals', () => {
  async function mountView() {
    const pinia = testingPinia({ savings: { ...fundWithGoals, setAside: '250.00' } })
    const wrapper = mount(SavingsView, { global: { plugins: [pinia] } })
    await flushPromises()
    return { wrapper, savings: useSavingsStore() }
  }

  it('shows free savings first, then what is set aside and the total, and names goals in the history', async () => {
    const { wrapper } = await mountView()
    expect(wrapper.get('.eyebrow').text()).toBe('Free savings')
    expect(wrapper.get('h1').text()).toBe('0,00 €')
    expect(wrapper.get('.fund-split').text().replace(/\s+/g, ' ')).toBe(
      'Free to use or set aside. You also have 250,00 € set aside for goals, for a total of 250,00 €.',
    )
    expect(wrapper.get('.movement .expense-meta').text()).toBe('3 Nov · BMW · balance 250,00 €')
  })

  it('adds to or takes from a goal', async () => {
    const { wrapper, savings } = await mountView()
    const which = wrapper.get('[aria-label="Which savings"]')
    expect(which.findAll('option').map((o) => o.text())).toEqual([
      'To free savings',
      'To BMW',
      'To E-drums',
    ])
    await which.setValue(5)
    await wrapper.get('[aria-label="Amount"]').setValue('100')
    await wrapper.get('form[aria-labelledby="move-title"]').trigger('submit')
    expect(savings.deposit).toHaveBeenCalledWith('100.00', '', 5)

    await wrapper.get('input[value="withdrawal"]').setValue(true)
    expect(which.findAll('option').map((o) => o.text())).toEqual([
      'From free savings',
      'From BMW',
      'From E-drums',
    ])
  })
})

describe('SavingsGoals', () => {
  async function mountGoals(state = fundWithGoals) {
    const pinia = testingPinia({ savings: { ...state, setAside: state.set_aside } })
    const wrapper = mount(SavingsGoals, { global: { plugins: [pinia] } })
    return { wrapper, savings: useSavingsStore() }
  }

  const button = (node, label) => node.findAll('button').find((b) => b.text() === label)
  // The input inside the label that starts with this text.
  const field = (node, label) =>
    node
      .findAll('label')
      .find((l) => l.text().startsWith(label))
      .get('input')
  const alert = (wrapper) => wrapper.get('[role="alert"]').text()

  it('explains goals when there are none', async () => {
    const { wrapper } = await mountGoals(fund)
    expect(wrapper.text()).toContain("what you don't set aside stays as free savings")
    expect(wrapper.find('.goal-list').exists()).toBe(false)
  })

  it('shows each goal with its progress when it has a target', async () => {
    const { wrapper } = await mountGoals()
    const [bmw, drums] = wrapper.findAll('.goal')
    expect(bmw.get('.goal-head').text()).toBe('BMW200,00 €')
    expect(bmw.get('[role="progressbar"]').attributes('aria-valuenow')).toBe('25')
    expect(bmw.get('.meter-spent').attributes('style')).toContain('width: 25%')
    expect(bmw.get('.goal-progress').text()).toBe('of 800,00 € · 600,00 € to go')
    expect(drums.find('[role="progressbar"]').exists()).toBe(false)
  })

  it('marks a reached target', async () => {
    const reached = {
      ...fundWithGoals,
      goals: [{ id: 5, name: 'BMW', amount: '900.00', target_amount: '800.00', remaining: '0.00' }],
    }
    const { wrapper } = await mountGoals(reached)
    expect(wrapper.get('.goal-progress').text()).toBe('of 800,00 € · reached')
  })

  it('creates a goal, with optional amount and target', async () => {
    const { wrapper, savings } = await mountGoals(fund)
    await button(wrapper, 'New goal').trigger('click')
    expect(wrapper.text()).toContain('Free to set aside: 250,00 €')
    await field(wrapper, 'Name').setValue('  BMW 1300 GSA ')
    await field(wrapper, 'Set aside now').setValue('200')
    await field(wrapper, 'Target').setValue('6.000')
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(savings.createGoal).toHaveBeenCalledWith({
      name: 'BMW 1300 GSA',
      amount: '200.00',
      target_amount: '6000.00',
    })
    expect(wrapper.find('form').exists()).toBe(false)

    await button(wrapper, 'New goal').trigger('click')
    await field(wrapper, 'Name').setValue('E-drums')
    await wrapper.get('form').trigger('submit')
    expect(savings.createGoal).toHaveBeenLastCalledWith({
      name: 'E-drums',
      amount: '0.00',
      target_amount: '',
    })
  })

  it('validates a new goal and shows server errors, keeping the form open', async () => {
    const { wrapper, savings } = await mountGoals({ ...fund, free: null })
    await button(wrapper, 'New goal').trigger('click')
    expect(wrapper.text()).toContain('Free to set aside: 0,00 €')

    await wrapper.get('form').trigger('submit')
    expect(alert(wrapper)).toBe('Give the goal a name')
    await field(wrapper, 'Name').setValue('BMW')
    await field(wrapper, 'Set aside now').setValue('lots')
    await wrapper.get('form').trigger('submit')
    expect(alert(wrapper)).toBe('Enter what to set aside, e.g. 500')
    await field(wrapper, 'Set aside now').setValue('')
    await field(wrapper, 'Target').setValue('far')
    await wrapper.get('form').trigger('submit')
    expect(alert(wrapper)).toBe('Enter a target, e.g. 6000, or leave it empty')
    expect(savings.createGoal).not.toHaveBeenCalled()

    savings.createGoal.mockRejectedValue(new Error('Your free savings are 250.00'))
    await field(wrapper, 'Target').setValue('')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(alert(wrapper)).toBe('Your free savings are 250.00')
    expect(wrapper.find('form').exists()).toBe(true)

    await button(wrapper, 'Cancel').trigger('click')
    expect(wrapper.find('form').exists()).toBe(false)
  })

  it('edits the name and target in place, with labelled fields', async () => {
    const { wrapper, savings } = await mountGoals()
    await button(wrapper.findAll('.goal')[0], 'Edit').trigger('click')

    expect(field(wrapper, 'Name').element.value).toBe('BMW')
    expect(field(wrapper, 'Target').element.value).toBe('800,00')
    expect(button(wrapper, 'New goal')).toBeUndefined()

    await field(wrapper, 'Name').setValue('BMW 1300 GSA')
    await field(wrapper, 'Target').setValue('')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(savings.updateGoal).toHaveBeenCalledWith(5, {
      name: 'BMW 1300 GSA',
      target_amount: '',
    })
    expect(wrapper.find('form').exists()).toBe(false)
  })

  it('validates edits', async () => {
    const { wrapper, savings } = await mountGoals()
    await button(wrapper.findAll('.goal')[1], 'Edit').trigger('click')
    expect(field(wrapper, 'Target').element.value).toBe('')

    await field(wrapper, 'Name').setValue(' ')
    await wrapper.get('form').trigger('submit')
    expect(alert(wrapper)).toBe('Give the goal a name')
    await field(wrapper, 'Name').setValue('E-drums')
    await field(wrapper, 'Target').setValue('far')
    await wrapper.get('form').trigger('submit')
    expect(alert(wrapper)).toBe('Enter a target, e.g. 6000, or leave it empty')
    expect(savings.updateGoal).not.toHaveBeenCalled()
  })

  it('adds free savings to a goal', async () => {
    const { wrapper, savings } = await mountGoals({ ...fundWithGoals, free: '500.00' })
    const bmw = () => wrapper.findAll('.goal')[0]
    await button(bmw(), 'Add money').trigger('click')

    expect(bmw().text()).toContain('From free savings: 500,00 € available')
    await field(bmw(), 'Add to BMW').setValue('300')
    await bmw().get('form').trigger('submit')
    await flushPromises()

    expect(savings.moveGoal).toHaveBeenCalledWith(5, 'add', '300.00')
    expect(bmw().find('form').exists()).toBe(false)
  })

  it('takes money out of a goal back to free savings', async () => {
    const { wrapper, savings } = await mountGoals({ ...fundWithGoals, free: null })
    const bmw = () => wrapper.findAll('.goal')[0]
    await button(bmw(), 'Add money').trigger('click')
    expect(bmw().text()).toContain('From free savings: 0,00 € available')
    await button(bmw(), 'Cancel').trigger('click')

    await button(bmw(), 'Take money out').trigger('click')
    expect(bmw().text()).toContain('Back to free savings: up to 200,00 €')
    await field(bmw(), 'Take out of BMW').setValue('124')
    await bmw().get('form').trigger('submit')
    await flushPromises()

    expect(savings.moveGoal).toHaveBeenCalledWith(5, 'remove', '124.00')
  })

  it('validates moves and shows server errors', async () => {
    const { wrapper, savings } = await mountGoals()
    const bmw = () => wrapper.findAll('.goal')[0]
    await button(bmw(), 'Take money out').trigger('click')

    await bmw().get('form').trigger('submit')
    expect(alert(wrapper)).toBe('Enter an amount, e.g. 300')
    await field(bmw(), 'Take out of BMW').setValue('0')
    await bmw().get('form').trigger('submit')
    expect(savings.moveGoal).not.toHaveBeenCalled()

    savings.moveGoal.mockRejectedValue(new Error('BMW has 200.00: you can take out up to that'))
    await field(bmw(), 'Take out of BMW').setValue('500')
    await bmw().get('form').trigger('submit')
    await flushPromises()
    expect(alert(wrapper)).toBe('BMW has 200.00: you can take out up to that')
    expect(bmw().find('form').exists()).toBe(true)
  })

  it('removes a goal after confirming', async () => {
    const { wrapper, savings } = await mountGoals()
    await wrapper.findAll('.goal')[1].get('.confirm-button button').trigger('click')
    expect(wrapper.text()).toContain('Its money goes back to free savings.')
    await wrapper.get('.confirm-prompt button').trigger('click')
    expect(savings.removeGoal).toHaveBeenCalledWith(6)
  })
})
