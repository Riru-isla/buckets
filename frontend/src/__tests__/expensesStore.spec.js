import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { api } from '@/api/client'
import { useBudgetStore } from '@/stores/budget'
import { useExpensesStore } from '@/stores/expenses'
import { sampleExpense, sampleMonth } from './helpers'

vi.mock('@/api/client', () => ({
  api: { get: vi.fn(), post: vi.fn(), patch: vi.fn(), delete: vi.fn() },
}))

describe('expenses store', () => {
  let expenses

  beforeEach(() => {
    setActivePinia(createPinia())
    expenses = useExpensesStore()
    api.get.mockImplementation((path) =>
      Promise.resolve(
        path === '/months/current' ? { month: sampleMonth() } : { expenses: [sampleExpense()] },
      ),
    )
  })

  it('loads expenses with optional filters', async () => {
    await expenses.load()
    expect(api.get).toHaveBeenLastCalledWith('/expenses')

    await expenses.load({ bucket_id: 42, tag: 'warhammer' })
    expect(api.get).toHaveBeenLastCalledWith('/expenses?bucket_id=42&tag=warhammer')
    expect(expenses.list).toHaveLength(1)
  })

  it('fetches one expense', async () => {
    api.get.mockResolvedValueOnce({ expense: sampleExpense({ id: 9 }) })
    expect((await expenses.fetch(9)).id).toBe(9)
    expect(api.get).toHaveBeenCalledWith('/expenses/9')
  })

  it('creates an expense and reloads the month', async () => {
    api.post.mockResolvedValue({ expense: sampleExpense() })
    const created = await expenses.create({ amount: '40.50' })

    expect(api.post).toHaveBeenCalledWith('/expenses', { amount: '40.50' })
    expect(created.id).toBe(51)
    expect(useBudgetStore().month.id).toBe(7)
  })

  it('updates and confirms expenses in place', async () => {
    expenses.list = [sampleExpense(), sampleExpense({ id: 52, status: 'expected' })]

    api.patch.mockResolvedValue({ expense: sampleExpense({ amount: '45.00' }) })
    await expenses.update(51, { amount: '45.00' })
    expect(api.patch).toHaveBeenCalledWith('/expenses/51', { amount: '45.00' })

    api.post.mockResolvedValue({ expense: sampleExpense({ id: 52, status: 'confirmed' }) })
    await expenses.confirm(52)
    expect(api.post).toHaveBeenCalledWith('/expenses/52/confirm', {})

    expect(expenses.list.map((e) => [e.id, e.amount, e.status])).toEqual([
      [51, '45.00', 'confirmed'],
      [52, '40.50', 'confirmed'],
    ])
    expect(api.get).toHaveBeenCalledWith('/months/current')
  })

  it('loads, updates and stops repeating expenses', async () => {
    api.get.mockResolvedValueOnce({
      recurring_expenses: [
        { id: 9, amount: '45.00' },
        { id: 10, amount: '12.99' },
      ],
    })
    await expenses.loadRecurring()
    expect(api.get).toHaveBeenCalledWith('/recurring_expenses')

    api.patch.mockResolvedValue({ recurring_expense: { id: 9, amount: '47.90' } })
    expect(await expenses.updateRecurring(9, { amount: '47.90' })).toEqual({
      id: 9,
      amount: '47.90',
    })
    expect(api.patch).toHaveBeenCalledWith('/recurring_expenses/9', { amount: '47.90' })
    expect(expenses.recurring).toEqual([
      { id: 9, amount: '47.90' },
      { id: 10, amount: '12.99' },
    ])

    await expenses.stopRecurring(10)
    expect(api.delete).toHaveBeenCalledWith('/recurring_expenses/10')
    expect(expenses.recurring.map((r) => r.id)).toEqual([9])
  })

  it('removes an expense', async () => {
    expenses.list = [sampleExpense(), sampleExpense({ id: 52 })]
    await expenses.remove(51)
    expect(api.delete).toHaveBeenCalledWith('/expenses/51')
    expect(expenses.list.map((e) => e.id)).toEqual([52])
  })

  it('asks for a suggestion, encoding the description', async () => {
    api.get.mockResolvedValueOnce({ suggestion: { bucket_id: 42 } })
    expect(await expenses.suggestion('Café & co')).toEqual({ bucket_id: 42 })
    expect(api.get).toHaveBeenCalledWith('/expenses/suggestion?description=Caf%C3%A9%20%26%20co')
  })
})
