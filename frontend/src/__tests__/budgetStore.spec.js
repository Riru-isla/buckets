import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { api } from '@/api/client'
import { useBudgetStore } from '@/stores/budget'
import { sampleMonth } from './helpers'

vi.mock('@/api/client', () => ({
  api: { get: vi.fn(), post: vi.fn(), patch: vi.fn(), delete: vi.fn() },
}))

describe('budget store', () => {
  let budget

  beforeEach(() => {
    setActivePinia(createPinia())
    budget = useBudgetStore()
    api.get.mockResolvedValue({ month: sampleMonth() })
  })

  it('loads the current month', async () => {
    await budget.loadCurrentMonth()
    expect(api.get).toHaveBeenCalledWith('/months/current')
    expect(budget.month.id).toBe(7)
  })

  it.each([
    ['createBucket', [{ name: 'X' }], 'post', ['/buckets', { name: 'X' }]],
    [
      'updateBucket',
      [41, { monthly_amount: '1.00' }],
      'patch',
      ['/buckets/41', { monthly_amount: '1.00' }],
    ],
    ['archiveBucket', [41], 'delete', ['/buckets/41']],
    ['createIncomeSource', [{ name: 'Job' }], 'post', ['/income_sources', { name: 'Job' }]],
    [
      'updateIncomeSource',
      [21, { expected_amount: '1.00' }],
      'patch',
      ['/income_sources/21', { expected_amount: '1.00' }],
    ],
    ['archiveIncomeSource', [21], 'delete', ['/income_sources/21']],
  ])('%s calls the API and reloads the month', async (action, args, method, expected) => {
    await budget[action](...args)

    expect(api[method]).toHaveBeenCalledWith(...expected)
    expect(api.get).toHaveBeenCalledWith('/months/current')
    expect(budget.month).not.toBeNull()
  })

  it('records real income and takes the month totals from the response', async () => {
    budget.month = sampleMonth()
    api.patch.mockResolvedValue({
      income_entry: {},
      month: sampleMonth({ real_income: '2900.00' }),
    })

    await budget.setRealIncome(11, '2900.00')

    expect(api.patch).toHaveBeenCalledWith('/months/7/income_entries/11', {
      real_amount: '2900.00',
    })
    expect(budget.month.real_income).toBe('2900.00')
  })

  it('previews closing without changing the current month', async () => {
    budget.month = sampleMonth()
    api.post.mockResolvedValue({
      month: sampleMonth({ id: 999, month: 11 }),
      savings_balance: '300.00',
    })

    const preview = await budget.previewClose({ plan: { buckets: [] } })

    expect(api.post).toHaveBeenCalledWith('/months/7/close_preview', { plan: { buckets: [] } })
    expect(preview.month.id).toBe(999)
    expect(preview.savings_balance).toBe('300.00')
    expect(budget.month.id).toBe(7)
  })

  it('closes the month and switches to the new one', async () => {
    budget.month = sampleMonth()
    api.post.mockResolvedValue({ month: sampleMonth({ id: 8, month: 11 }) })

    await budget.closeMonth()
    expect(api.post).toHaveBeenCalledWith('/months/7/close', {})

    budget.month = sampleMonth()
    await budget.closeMonth({ move_expected_expense_ids: [3] })
    expect(api.post).toHaveBeenLastCalledWith('/months/7/close', { move_expected_expense_ids: [3] })
    expect(budget.month.id).toBe(8)
  })
})
