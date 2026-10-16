import { describe, expect, it } from 'vitest'
import { mount, RouterLinkStub } from '@vue/test-utils'
import BucketMeter from '@/components/BucketMeter.vue'
import { allocation, testingPinia } from './helpers'

const mountMeter = (props) =>
  mount(BucketMeter, {
    props,
    global: { plugins: [testingPinia()], stubs: { RouterLink: RouterLinkStub } },
  })

const widths = (wrapper) => [
  wrapper.get('.meter-spent').attributes('style'),
  wrapper.get('.meter-expected').attributes('style'),
]

describe('BucketMeter', () => {
  it('links to the bucket and shows what is left and still expected', () => {
    const wrapper = mountMeter({
      allocation: allocation({
        bucket_id: 42,
        bucket_name: 'Day to day',
        spent: '250.00',
        expected: '150.00',
      }),
    })

    expect(wrapper.findComponent(RouterLinkStub).props('to')).toBe('/buckets/42')
    expect(wrapper.get('.meter-text').text()).toBe('750,00 € left · 150,00 € still expected')
    expect(widths(wrapper)).toEqual(['width: 25%;', 'width: 15%;'])
    expect(wrapper.classes()).toEqual(expect.arrayContaining(['ok', 'bucket-teal']))
    expect(wrapper.get('[role="meter"]').attributes()).toMatchObject({
      'aria-valuenow': '250',
      'aria-valuemax': '1000',
    })
  })

  it('marks savings buckets and hides "expected" when there is none', () => {
    const wrapper = mountMeter({ allocation: allocation({ kind: 'savings' }) })
    expect(wrapper.get('.tag').text()).toBe('Savings')
    expect(wrapper.get('.meter-text').text()).toBe('1.000,00 € left')
  })

  it('warns when expected expenses would not fit', () => {
    const wrapper = mountMeter({ allocation: allocation({ spent: '700.00', expected: '500.00' }) })
    expect(wrapper.classes()).toContain('tight')
    expect(widths(wrapper)).toEqual(['width: 70%;', 'width: 30%;'])
  })

  it('shows overspending in full red', () => {
    const wrapper = mountMeter({ allocation: allocation({ spent: '1050.00', expected: '10.00' }) })
    expect(wrapper.classes()).toContain('over')
    expect(wrapper.get('.over-text').text()).toBe('50,00 € over')
    expect(widths(wrapper)).toEqual(['width: 100%;', 'width: 0%;'])
  })

  it('renders as a plain block when not a link', () => {
    const wrapper = mountMeter({ allocation: allocation(), link: false })
    expect(wrapper.findComponent(RouterLinkStub).exists()).toBe(false)
    expect(wrapper.element.tagName).toBe('DIV')
  })
})
