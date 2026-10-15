import { describe, expect, it } from 'vitest'
import { mount } from '@vue/test-utils'
import MonthSummary from '@/components/MonthSummary.vue'
import { sampleMonth, testingPinia } from './helpers'

const mountSummary = (overrides) =>
  mount(MonthSummary, {
    props: { month: sampleMonth(overrides) },
    global: { plugins: [testingPinia()] },
  })

describe('MonthSummary', () => {
  it('shows the totals and the share already in buckets', () => {
    const wrapper = mountSummary()
    expect(wrapper.text()).toContain('Expected income3.000,00 €')
    expect(wrapper.text()).toContain('Unallocated1.000,00 €')
    expect(wrapper.get('[role="progressbar"]').attributes('aria-valuenow')).toBe('67')
    expect(wrapper.get('.summary-status').text()).toBe('1.000,00 € is not in any bucket yet.')
  })

  it('celebrates when every bit of income has a bucket', () => {
    const wrapper = mountSummary({ total_allocated: '3000.00', unallocated: '0.00' })
    expect(wrapper.get('.summary-status').classes()).toContain('balanced')
  })

  it('warns when buckets exceed expected income', () => {
    const wrapper = mountSummary({ total_allocated: '3500.00', unallocated: '-500.00' })
    expect(wrapper.get('.summary-status').text()).toContain('more than you expect to earn')
    expect(wrapper.get('.bar-fill').classes()).toContain('over')
  })

  it('nudges to add income first', () => {
    const wrapper = mountSummary({
      expected_income: '0.00',
      total_allocated: '0.00',
      unallocated: '0.00',
    })
    expect(wrapper.get('.summary-status').text()).toBe(
      'Add your income to start splitting it into buckets.',
    )
  })
})
