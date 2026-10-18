import { describe, expect, it } from 'vitest'
import { mount } from '@vue/test-utils'
import DifferenceBadge from '@/components/DifferenceBadge.vue'
import { formatWhole, subtractAmounts } from '@/utils/money'
import { sampleUser, testingPinia } from './helpers'

const badge = (props, user = sampleUser()) =>
  mount(DifferenceBadge, { props, global: { plugins: [testingPinia({ auth: { user } })] } })

const clean = (value) => value.replace(/\s+/g, ' ')

describe('money helpers for differences', () => {
  it('formats whole amounts', () => {
    expect(clean(formatWhole('1234.56'))).toBe('1.235 €')
    expect(clean(formatWhole(-139.4, '$'))).toBe('-139 $')
  })

  it('subtracts exactly to the cent', () => {
    expect(subtractAmounts('517.72', '449.47')).toBe('68.25')
    expect(subtractAmounts('0.10', '0.30')).toBe('-0.20')
  })
})

describe('DifferenceBadge', () => {
  it('shows spending less as money kept, in green', () => {
    const wrapper = badge({ spent: '449.47', previous: '649.90' })
    expect(clean(wrapper.text())).toBe('+200 €')
    expect(wrapper.classes()).toContain('good')
    expect(clean(wrapper.attributes('aria-label'))).toBe('200 € less spent than last month')
  })

  it('shows spending more as a minus, in red', () => {
    const wrapper = badge(
      { spent: '1139.20', previous: '1000.00' },
      sampleUser({ currency_symbol: '£' }),
    )
    expect(clean(wrapper.text())).toBe('−139 £')
    expect(wrapper.classes()).toContain('bad')
    expect(clean(wrapper.attributes('title'))).toBe('139 £ more spent than last month')
  })

  it('calls less than a unit of difference the same', () => {
    const wrapper = badge({ spent: '500.40', previous: '500.00', label: 'usual' })
    expect(wrapper.text()).toBe('same as usual')
    expect(wrapper.classes()).toContain('neutral')
    expect(wrapper.attributes('aria-label')).toBe('About the same as usual')
  })
})
