import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { api } from '@/api/client'
import { usePurchasesStore } from '@/stores/purchases'
import { samplePurchase } from './helpers'

vi.mock('@/api/client', () => ({
  api: { get: vi.fn(), post: vi.fn(), patch: vi.fn(), delete: vi.fn() },
}))

describe('purchases store', () => {
  let purchases

  beforeEach(() => {
    setActivePinia(createPinia())
    purchases = usePurchasesStore()
  })

  it('loads the list and knows which can still take payments', async () => {
    api.get.mockResolvedValue({
      purchases: [samplePurchase(), samplePurchase({ id: 2, paid_off: true })],
    })
    await purchases.load()
    expect(api.get).toHaveBeenCalledWith('/purchases')
    expect(purchases.active.map((p) => p.id)).toEqual([1])
  })

  it('fetches, creates, updates and pays, keeping the current purchase', async () => {
    api.get.mockResolvedValue({ purchase: samplePurchase() })
    expect((await purchases.fetch(1)).id).toBe(1)
    expect(api.get).toHaveBeenCalledWith('/purchases/1')

    api.post.mockResolvedValueOnce({ purchase: samplePurchase({ id: 5 }) })
    await purchases.create({ name: 'Bike' })
    expect(api.post).toHaveBeenCalledWith('/purchases', { name: 'Bike' })
    expect(purchases.current.id).toBe(5)

    api.patch.mockResolvedValue({ purchase: samplePurchase({ monthly_amount: '250.00' }) })
    await purchases.update(1, { monthly_amount: '250.00' })
    expect(api.patch).toHaveBeenCalledWith('/purchases/1', { monthly_amount: '250.00' })
    expect(purchases.current.monthly_amount).toBe('250.00')

    api.post.mockResolvedValueOnce({ purchase: samplePurchase({ paid_amount: '600.00' }) })
    await purchases.pay(1, { amount: '300.00', source: 'savings' })
    expect(api.post).toHaveBeenLastCalledWith('/purchases/1/payments', {
      amount: '300.00',
      source: 'savings',
    })
    expect(purchases.current.paid_amount).toBe('600.00')
  })

  it('removes a purchase', async () => {
    purchases.list = [samplePurchase(), samplePurchase({ id: 2 })]
    purchases.current = samplePurchase()
    await purchases.remove(1)
    expect(api.delete).toHaveBeenCalledWith('/purchases/1')
    expect(purchases.list.map((p) => p.id)).toEqual([2])
    expect(purchases.current).toBeNull()
  })

  it('simulates an extra payment', async () => {
    api.get.mockResolvedValue({ months_saved: 1 })
    expect(await purchases.simulate(1, '300.00')).toEqual({ months_saved: 1 })
    expect(api.get).toHaveBeenCalledWith('/purchases/1/simulation?extra=300.00')
  })
})
