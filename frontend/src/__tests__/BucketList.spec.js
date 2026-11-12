import { describe, expect, it } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import BucketList from '@/components/BucketList.vue'
import { useBudgetStore } from '@/stores/budget'
import { sampleMonth, testingPinia } from './helpers'

function mountList(monthOverrides) {
  const wrapper = mount(BucketList, {
    props: { month: sampleMonth(monthOverrides) },
    global: { plugins: [testingPinia()] },
  })
  return { wrapper, budget: useBudgetStore() }
}

describe('BucketList', () => {
  it('shows an empty state', () => {
    expect(mountList({ allocations: [] }).wrapper.text()).toContain(
      'Split your income into buckets',
    )
  })

  it('lists buckets with their share of expected income', () => {
    const { wrapper } = mountList()
    const rows = wrapper.findAll('.row')
    expect(rows[0].text()).toContain('Savings')
    expect(rows[0].find('.tag').text()).toBe('Savings')
    expect(rows[0].text()).toContain('33% of income')
    expect(rows[1].find('.tag').exists()).toBe(false)
    expect(rows[1].get('.bar-fill').attributes('style')).toContain('width: 33.3')
    expect(rows.map((r) => r.classes().find((c) => c.startsWith('bucket-')))).toEqual([
      'bucket-teal',
      'bucket-violet',
    ])
  })

  it("changes a bucket's color from its dot", async () => {
    const { wrapper, budget } = mountList()
    const dot = wrapper.get('[aria-label="Change color of Day to day"]')
    expect(wrapper.find('.color-picker').exists()).toBe(false)

    await dot.trigger('click')
    expect(dot.attributes('aria-expanded')).toBe('true')
    expect(wrapper.get('.color-picker').attributes('aria-label')).toBe('Color of Day to day')
    expect(wrapper.get('[aria-label="violet"]').classes()).toContain('selected')

    await wrapper.get('[aria-label="amber"]').trigger('click')
    expect(budget.updateBucket).toHaveBeenCalledWith(42, { color: 'amber' })
    expect(wrapper.find('.color-picker').exists()).toBe(false)
  })

  it('opens one color picker at a time and closes it on a second tap', async () => {
    const { wrapper } = mountList()
    await wrapper.get('[aria-label="Change color of Savings"]').trigger('click')
    await wrapper.get('[aria-label="Change color of Day to day"]').trigger('click')
    expect(wrapper.findAll('.color-picker')).toHaveLength(1)
    expect(wrapper.get('.color-picker').attributes('aria-label')).toBe('Color of Day to day')

    await wrapper.get('[aria-label="Change color of Day to day"]').trigger('click')
    expect(wrapper.find('.color-picker').exists()).toBe(false)
  })

  it("updates a bucket's monthly amount", async () => {
    const { wrapper, budget } = mountList()
    await wrapper.get('[aria-label="Edit Day to day monthly amount"]').trigger('click')
    await wrapper.get('input[aria-label="Day to day monthly amount"]').setValue('1200')
    await wrapper.get('input[aria-label="Day to day monthly amount"]').trigger('keydown.enter')
    expect(budget.updateBucket).toHaveBeenCalledWith(42, { monthly_amount: '1200.00' })
  })

  it('removes a bucket after confirmation', async () => {
    const { wrapper, budget } = mountList()
    await wrapper.get('.confirm-button button').trigger('click')
    await wrapper.get('.confirm-prompt button').trigger('click')
    expect(budget.archiveBucket).toHaveBeenCalledWith(41)
  })

  it('adds a bucket and resets the form', async () => {
    const { wrapper, budget } = mountList()
    await wrapper.get('[aria-label="New bucket name"]').setValue('Emergency')
    await wrapper.get('[aria-label="New bucket monthly amount"]').setValue('250,5')
    await wrapper.get('[aria-label="New bucket type"]').setValue('savings')
    await wrapper.get('form').trigger('submit')
    await flushPromises()

    expect(budget.createBucket).toHaveBeenCalledWith({
      name: 'Emergency',
      monthly_amount: '250.50',
      kind: 'savings',
    })
    expect(wrapper.get('[aria-label="New bucket type"]').element.value).toBe('spending')
  })

  it('validates the new bucket form', async () => {
    const { wrapper, budget } = mountList()
    await wrapper.get('[aria-label="New bucket monthly amount"]').setValue('100')
    await wrapper.get('form').trigger('submit')
    expect(budget.createBucket).not.toHaveBeenCalled()
    expect(wrapper.get('[role="alert"]').text()).toBe(
      'Give the bucket a name and a monthly amount.',
    )
  })

  it('keeps the form on server errors', async () => {
    const { wrapper, budget } = mountList()
    budget.createBucket.mockRejectedValue(new Error('Name has already been taken'))
    await wrapper.get('[aria-label="New bucket name"]').setValue('Savings')
    await wrapper.get('[aria-label="New bucket monthly amount"]').setValue('1')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.get('[aria-label="New bucket name"]').element.value).toBe('Savings')
  })
  it('shows money carried over from last month', () => {
    const month = sampleMonth()
    month.allocations[1] = { ...month.allocations[1], carried_over: '-50.00' }
    const { wrapper } = mountList(month)
    const shares = wrapper.findAll('.share').map((s) => s.text().replace(/\s+/g, ' '))
    expect(shares).toEqual(['33% of income', '33% of income · incl. -50,00 € carried over'])
  })

  it('chooses the bucket new receipts go to, among spending buckets', async () => {
    const { wrapper, budget } = mountList()
    const select = wrapper.get('#receipts-bucket')
    expect(select.findAll('option').map((o) => o.text())).toEqual([
      'No bucket (choose it when reviewing)',
      'Day to day',
    ])
    expect(select.element.value).toBe('')

    await select.setValue('42')
    expect(budget.updateBucket).toHaveBeenCalledWith(42, { for_receipts: true })
  })

  it('can stop sending receipts to a bucket', async () => {
    const month = sampleMonth()
    month.allocations[1] = { ...month.allocations[1], for_receipts: true }
    const { wrapper, budget } = mountList(month)
    const select = wrapper.get('#receipts-bucket')
    expect(select.element.value).toBe('42')

    await select.setValue('')
    expect(budget.updateBucket).toHaveBeenCalledWith(42, { for_receipts: false })
  })

  it('has no receipts choice without spending buckets', () => {
    const month = sampleMonth()
    const { wrapper } = mountList({ allocations: [month.allocations[0]] })
    expect(wrapper.find('#receipts-bucket').exists()).toBe(false)
  })
})
