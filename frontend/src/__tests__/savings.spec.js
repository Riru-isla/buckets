import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { flushPromises, mount } from '@vue/test-utils'
import { api } from '@/api/client'
import { useSavingsStore } from '@/stores/savings'
import SavingsView from '@/views/SavingsView.vue'
import { testingPinia } from './helpers'

vi.mock('@/api/client', () => ({ api: { get: vi.fn(), post: vi.fn() } }))

const fund = {
  balance: '250.00',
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

describe('savings store', () => {
  beforeEach(() => setActivePinia(createPinia()))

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
})

describe('SavingsView', () => {
  async function mountView(state = fund) {
    const pinia = testingPinia({ savings: state })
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

    expect(savings.deposit).toHaveBeenCalledWith('200.00', 'Birthday money')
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

    expect(savings.withdraw).toHaveBeenCalledWith('50.50', '')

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
