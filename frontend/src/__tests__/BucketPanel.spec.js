import { describe, expect, it } from 'vitest'
import { mount, RouterLinkStub } from '@vue/test-utils'
import BucketPanel from '@/components/BucketPanel.vue'
import { allocation, sampleExpense, testingPinia } from './helpers'

const mountPanel = (props) =>
  mount(BucketPanel, {
    props,
    global: { plugins: [testingPinia()], stubs: { RouterLink: RouterLinkStub } },
  })

const links = (wrapper) =>
  wrapper.findAllComponents(RouterLinkStub).map((l) => [l.props('to'), l.text()])

const dayToDay = allocation({
  bucket_id: 42,
  bucket_name: 'Day to day',
  spent: '250.00',
  expected: '10.00',
})

describe('BucketPanel', () => {
  it('shows the meter, the figures and an add button for this bucket', () => {
    const wrapper = mountPanel({ allocation: dayToDay })

    expect(wrapper.attributes('aria-label')).toBe('Day to day')
    expect(wrapper.classes()).toContain('bucket-teal')
    expect(wrapper.find('.meter-card').exists()).toBe(true)
    expect(wrapper.get('.panel-stats').text()).toBe(
      'Spent250,00 €Expected10,00 €Free after expected740,00 €',
    )
    expect(wrapper.text()).toContain('Nothing here yet this month.')
    expect(links(wrapper)).toEqual([
      ['/expenses/new?bucket=42', '+ Add expense'],
      ['/buckets/42', 'Open bucket'],
    ])
  })

  it('lists the latest 5 expenses and links to the rest', () => {
    const expenses = Array.from({ length: 7 }, (_, i) =>
      sampleExpense({ id: i + 1, description: `Shop ${i + 1}` }),
    )
    const wrapper = mountPanel({ allocation: dayToDay, expenses })

    expect(wrapper.findAll('.expense-description').map((d) => d.text())).toEqual([
      'Shop 1',
      'Shop 2',
      'Shop 3',
      'Shop 4',
      'Shop 5',
    ])
    expect(links(wrapper).at(-1)).toEqual(['/buckets/42', 'See all 7 expenses'])
  })

  it('says "Open bucket" when everything fits', () => {
    const wrapper = mountPanel({ allocation: dayToDay, expenses: [sampleExpense()] })
    expect(wrapper.findAll('.expense-row')).toHaveLength(1)
    expect(links(wrapper).at(-1)[1]).toBe('Open bucket')
  })
  it('mentions money carried over from last month', () => {
    const wrapper = mountPanel({ allocation: { ...dayToDay, carried_over: '300.00' } })
    expect(wrapper.get('.carried').text()).toBe('Includes +300,00 € carried over from last month')
    expect(mountPanel({ allocation: dayToDay }).find('.carried').exists()).toBe(false)
  })
})
