import { describe, expect, it } from 'vitest'
import { mount } from '@vue/test-utils'
import MoneyText from '@/components/MoneyText.vue'
import { sampleUser, testingPinia } from './helpers'

const mountWith = (props, user = sampleUser()) =>
  mount(MoneyText, { props, global: { plugins: [testingPinia({ auth: { user } })] } })

describe('MoneyText', () => {
  it("formats with the user's currency symbol", () => {
    expect(mountWith({ amount: '1250.50' }, sampleUser({ currency_symbol: '£' })).text()).toBe(
      '1.250,50 £',
    )
  })

  it('marks negative amounts', () => {
    const wrapper = mountWith({ amount: '-10.00' })
    expect(wrapper.classes()).toContain('negative')
    expect(wrapper.text()).toBe('-10,00 €')
  })

  it('adds a plus sign to positive signed amounts only', () => {
    expect(mountWith({ amount: '10.00', signed: true }).text()).toBe('+10,00 €')
    expect(mountWith({ amount: '0.00', signed: true }).text()).toBe('0,00 €')
    expect(mountWith({ amount: '-10.00', signed: true }).text()).toBe('-10,00 €')
  })
})
