import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { flushPromises, mount } from '@vue/test-utils'
import { api } from '@/api/client'
import { useInsightsStore } from '@/stores/insights'
import { compareAmounts, formatCompact } from '@/utils/money'
import MiniBars from '@/components/MiniBars.vue'
import MonthlyChart from '@/components/MonthlyChart.vue'
import StatTile from '@/components/StatTile.vue'
import InsightsView from '@/views/InsightsView.vue'
import { sampleInsights, testingPinia } from './helpers'

vi.mock('@/api/client', () => ({ api: { get: vi.fn() } }))

// Visible text with any kind of space (incl. non-breaking) shown as one space.
const clean = (value) => value.replace(/\s+/g, ' ').trim()
const text = (node) => clean(node.text())
// Text of each matching element, so separate cells / flex items aren't glued together.
const parts = (node, selector) => node.findAll(selector).map(text)

const months = [
  { id: 9, starts_on: '2026-08-01' },
  { id: 11, starts_on: '2026-10-01' },
  { id: 10, starts_on: '2026-09-01' },
]

describe('money helpers for charts', () => {
  it('formats axis ticks compactly with the symbol after', () => {
    expect(clean(formatCompact(500))).toBe('500 €')
    expect(clean(formatCompact(2500, '$'))).toBe('2,5 mil $')
  })

  it('compares amounts', () => {
    expect(compareAmounts('10.00', '9.99')).toBe(1)
    expect(compareAmounts('10.00', '10.00')).toBe(0)
    expect(compareAmounts('-1.00', '0')).toBe(-1)
  })
})

describe('insights store', () => {
  beforeEach(() => setActivePinia(createPinia()))

  it('loads the open month by default, or a chosen one, with the list of months', async () => {
    api.get.mockImplementation((path) =>
      Promise.resolve(path === '/months' ? { months } : { insights: sampleInsights() }),
    )
    const insights = useInsightsStore()

    await insights.load()
    expect(api.get).toHaveBeenCalledWith('/insights')
    expect(insights.report.month.id).toBe(11)
    expect(insights.months).toHaveLength(3)

    await insights.load(9)
    expect(api.get).toHaveBeenCalledWith('/insights?month_id=9')
  })
})

describe('StatTile', () => {
  const tile = (props) => mount(StatTile, { props, global: { plugins: [testingPinia()] } })

  it('shows the amount, how it compares and the usual amount', () => {
    const wrapper = tile({ label: 'Spent', amount: '1682.95', versus: '1904.74', usual: '2041.32' })
    expect(text(wrapper.get('.stat-value'))).toBe('1.682,95 €')
    expect(wrapper.get('.stat-delta').classes()).toContain('good') // spending less is good
    expect(text(wrapper.get('.stat-delta'))).toBe('▼ 221,79 € less than last month')
    expect(text(wrapper.get('.stat-note'))).toBe('Usually around 2.041,32 €')
  })

  it('marks more spending as bad and more income as good', () => {
    expect(
      tile({ label: 'Spent', amount: '20', versus: '10' }).get('.stat-delta').classes(),
    ).toContain('bad')
    const income = tile({ label: 'Income', amount: '20', versus: '10', upIsGood: true })
    expect(income.get('.stat-delta').classes()).toContain('good')
    expect(text(income.get('.stat-delta'))).toBe('▲ 10,00 € more than last month')
  })

  it('says when nothing changed, and can show a note instead', () => {
    const wrapper = tile({
      label: 'Spent',
      amount: '10.00',
      versus: '10.00',
      versusLabel: 'usual',
      note: 'So far',
    })
    expect(text(wrapper.get('.stat-delta'))).toBe('Same as usual')
    expect(wrapper.get('.stat-delta').classes()).toContain('neutral')
    expect(text(wrapper.get('.stat-note'))).toBe('So far')
  })

  it('shows just the amount without a comparison', () => {
    const wrapper = tile({ label: 'Income', amount: '3000.00' })
    expect(wrapper.find('.stat-delta').exists()).toBe(false)
    expect(wrapper.find('.stat-note').exists()).toBe(false)
  })
})

describe('MiniBars', () => {
  it('draws one bar per month, the last one highlighted, tiny but visible for small values', () => {
    const wrapper = mount(MiniBars, { props: { values: ['0.00', '1.00', '100.00', '50.00'] } })
    const bars = wrapper.findAll('rect')
    expect(bars.map((b) => Number(b.attributes('height')))).toEqual([0, 2, 24, 12])
    expect(bars.map((b) => b.classes().includes('current'))).toEqual([false, false, false, true])
    expect(wrapper.attributes('width')).toBe('30')
  })

  it('draws nothing tall when everything is zero', () => {
    const wrapper = mount(MiniBars, { props: { values: ['0.00', '0.00'] } })
    expect(wrapper.findAll('rect').map((b) => b.attributes('height'))).toEqual(['0', '0'])
  })
})

describe('MonthlyChart', () => {
  const chart = (list = sampleInsights().trend) =>
    mount(MonthlyChart, { props: { months: list }, global: { plugins: [testingPinia()] } })
  const month = (overrides) => ({
    year: 2026,
    month: 10,
    planned: '3000.00',
    spent: '1000.00',
    income: '3000.00',
    expected_income: '3000.00',
    saved: null,
    so_far: false,
    ...overrides,
  })

  it('draws spent columns and the planned line on one euro axis with clean ticks', () => {
    const wrapper = chart()
    expect(wrapper.findAll('.bar-spent')).toHaveLength(2)
    expect(wrapper.findAll('.line-planned')).toHaveLength(2)
    expect(parts(wrapper, '.grid text')).toEqual(['0 €', '1 mil €', '2 mil €', '3 mil €'])
    expect(parts(wrapper, '.x-label')).toEqual(['Sep', 'Oct'])
    expect(wrapper.findAll('g.so-far')).toHaveLength(1)
  })

  it('marks only months with unusual income, and explains the marker in the legend', () => {
    const wrapper = chart()
    expect(wrapper.findAll('.marker-income')).toHaveLength(1) // September's +150 bonus
    expect(parts(wrapper, '.chart-legend > span')).toEqual([
      'Spent',
      'Planned in buckets',
      'Unusual income',
    ])

    const usual = chart([month(), month({ month: 11 })])
    expect(usual.findAll('.marker-income')).toHaveLength(0)
    expect(parts(usual, '.chart-legend > span')).toEqual(['Spent', 'Planned in buckets'])
  })

  it('marks less income only once the month is closed (the salary may not be in yet)', () => {
    const wrapper = chart([
      month({ income: '2500.00', so_far: false }),
      month({ month: 11, income: '0.00', so_far: true }),
      month({ month: 12, income: '3000.50', so_far: false }),
    ])
    expect(wrapper.findAll('.marker-income')).toHaveLength(1)
    expect(wrapper.findAll('g')[1].find('.marker-income').exists()).toBe(true)
  })

  it('shows a month on hover or focus and clears it after', async () => {
    const wrapper = chart()
    const hits = wrapper.findAll('.hit')
    expect(hits[1].attributes('aria-label')).toBe('October 2026 (so far)')
    expect(text(wrapper.get('.chart-readout'))).toBe('Hover or tap a month to see its numbers.')

    await hits[0].trigger('mouseenter')
    expect(text(wrapper.get('.chart-readout'))).toBe(
      'September 2026 · spent 1.904,74 € of 3.000,00 € planned · +150,00 € extra income · saved 1.095,26 €',
    )
    await hits[0].trigger('mouseleave')
    await hits[1].trigger('focus')
    expect(text(wrapper.get('.chart-readout'))).toBe(
      'October 2026 (so far) · spent 1.682,95 € of 3.000,00 € planned',
    )
    expect(wrapper.findAll('svg > g')[2].classes()).toContain('active')
    await hits[1].trigger('blur')
    expect(text(wrapper.get('.chart-readout'))).toContain('Hover or tap')
  })

  it('explains less income than expected in the readout', async () => {
    const wrapper = chart([month({ income: '2500.00' })])
    await wrapper.get('.hit').trigger('mouseenter')
    expect(text(wrapper.get('.chart-readout'))).toContain('500,00 € less income than expected')
  })

  it('has a table with every value', () => {
    const rows = chart().findAll('tbody tr')
    expect(rows.map((r) => parts(r, 'th, td'))).toEqual([
      ['September 2026', '3.000,00 €', '1.904,74 €', '3.150,00 €', '1.095,26 €'],
      ['October 2026 (so far)', '3.000,00 €', '1.682,95 €', '3.000,00 €', 'at close'],
    ])
  })

  it('handles empty months, no plan and big amounts', () => {
    const wrapper = chart([
      month({ month: 9, planned: '0.00', spent: '0.00' }),
      month({ planned: '0.00', spent: '150000.00' }),
    ])
    expect(wrapper.findAll('.bar-spent')).toHaveLength(1)
    expect(wrapper.findAll('.line-planned')).toHaveLength(0)
    expect(parts(wrapper, '.grid text').at(-1)).toBe('150 mil €')

    const huge = chart([month({ planned: '0.00', spent: '300000.00' })])
    expect(parts(huge, '.grid text').at(-1)).toBe('300 mil €')

    const empty = chart([month({ planned: '0.00', spent: '0.00' })])
    expect(parts(empty, '.grid text')).toEqual(['0 €', '50 €'])
  })
})

describe('InsightsView', () => {
  async function mountView(report = sampleInsights(), monthList = months) {
    const pinia = testingPinia({ insights: { report, months: monthList } })
    const insights = useInsightsStore(pinia)
    const wrapper = mount(InsightsView, { global: { plugins: [pinia] } })
    await flushPromises()
    return { wrapper, insights }
  }

  it('loads the open month and shows its totals', async () => {
    const { wrapper, insights } = await mountView()
    expect(insights.load).toHaveBeenCalledWith(null)
    expect(text(wrapper.get('.month-switch-label'))).toBe('October 2026 · so far')
    expect(wrapper.text()).toContain("October 2026 isn't over yet")
    expect(parts(wrapper, '.stat-label')).toEqual([
      'Spent',
      'Income',
      'Savings fund',
      'Purchase payments',
    ])
  })

  it('shows what a closed month sent to savings', async () => {
    const report = sampleInsights({
      month: { id: 10, year: 2026, month: 9, status: 'closed', so_far: false },
      totals: { ...sampleInsights().totals, saved: '1095.26' },
    })
    const { wrapper } = await mountView(report)
    expect(parts(wrapper, '.stat-label')).toContain('Sent to savings')
    expect(wrapper.text()).not.toContain("isn't over yet")
  })

  it('moves between months, oldest to newest', async () => {
    const { wrapper, insights } = await mountView()
    const [older, newer] = wrapper.findAll('.month-switch button')
    expect(newer.attributes('disabled')).toBeDefined()
    await older.trigger('click')
    expect(insights.load).toHaveBeenLastCalledWith(10)

    const first = await mountView(
      sampleInsights({ month: { id: 9, year: 2026, month: 8, status: 'closed' } }),
    )
    const [olderOfFirst, newerOfFirst] = first.wrapper.findAll('.month-switch button')
    expect(olderOfFirst.attributes('disabled')).toBeDefined()
    await newerOfFirst.trigger('click')
    expect(first.insights.load).toHaveBeenLastCalledWith(10)
  })

  it('compares buckets with last month and the usual amount', async () => {
    const { wrapper } = await mountView()
    expect(text(wrapper.get('#insight-buckets-title'))).toBe('Spending: this month vs last month')
    expect(text(wrapper.get('.legend-note'))).toBe(
      "The line on each bar marks what you'd spent by the end of last month.",
    )
    const rows = wrapper.get('[aria-labelledby="insight-buckets-title"]').findAll('.insight-row')
    expect(rows[1].classes()).toContain('bucket-violet')
    expect(parts(rows[0], '.row-head > span')).toEqual(['Savings', '500,00 € of 1.000,00 €'])
    expect(rows[0].get('.meter-spent').attributes('style')).toContain('width: 50%')
    expect(rows[1].get('.meter-tick').attributes('style')).toContain('left: 51.7')
    expect(text(rows[0].get('p'))).toContain('Last month 500,00 € · usually 366,67 €')
    expect(text(rows[0].get('.difference-badge'))).toBe('same as last month')
    expect(text(rows[1].get('p'))).toContain('Last month 517,72 €')
    expect(text(rows[1].get('.difference-badge'))).toBe('+68 €')
    expect(rows[1].get('.difference-badge').classes()).toContain('good')
  })

  it('explains what changed', async () => {
    const { wrapper } = await mountView()
    const changes = wrapper.findAll('.change')
    expect(text(wrapper.get('#changes-title'))).toBe('What changed since September 2026')
    expect(text(wrapper.get('[aria-labelledby="changes-title"] p'))).toBe(
      "Differences between months smaller than 10 € aren't shown. All categories are listed below.",
    )
    expect(text(changes[0].get('h3'))).toBe('Hobbies ▲ +76,25 €')
    expect(changes[0].get('.change-amount').classes()).toContain('up')
    expect(parts(changes[0], 'li > *')).toEqual(['Games Workshop · new', '+57,50 €'])
    expect(changes[0].get('li .change-amount').classes()).toContain('up')
    expect(text(changes[1].get('h3'))).toBe('Utilities ▼ -153,54 €')
    expect(changes[1].get('.change-amount').classes()).toContain('down')
    expect(text(changes[1].get('li'))).toContain('not paid yet')
    expect(changes[1].get('li .change-amount').classes()).toContain('down')
  })

  it('says when nothing changed enough to show', async () => {
    const { wrapper } = await mountView(sampleInsights({ changes: [] }))
    expect(wrapper.text()).toContain('Nothing changed by 10 € or more.')
    expect(wrapper.find('.changes').exists()).toBe(false)
  })

  it('lists categories against the biggest amount, and tags in a table', async () => {
    const { wrapper } = await mountView()
    const rows = wrapper.findAll('.category-row')
    expect(rows[0].get('.category-fill').attributes('style')).toContain('width: 74.3')
    expect(rows[0].findAll('.mini-bars rect')).toHaveLength(6)
    expect(text(rows[1].get('p'))).toBe('Last month 0,00 €')
    expect(parts(wrapper.get('.insight-table tbody tr'), 'th, td')).toEqual([
      '#warhammer',
      '76,25 €',
      '0,00 €',
      '−76 €',
      '366,50 €',
    ])
    expect(wrapper.get('.insight-table .difference-badge').classes()).toContain('bad')
    expect(parts(wrapper.get('.insight-table thead'), 'th')).toEqual([
      'Tag',
      'October 2026',
      'Last month',
      'vs last month',
      'Last 2 months',
    ])
    expect(wrapper.find('.monthly-chart').exists()).toBe(true)
  })

  it('works for the first month: nothing to compare with yet', async () => {
    const report = sampleInsights({
      previous: null,
      changes: [],
      categories: [],
      tags: [],
      totals: { ...sampleInsights().totals, previous_spent: null, average_spent: null },
    })
    const { wrapper } = await mountView(report, [{ id: 11, starts_on: '2026-10-01' }])
    expect(wrapper.find('.stat-delta').exists()).toBe(false)
    expect(wrapper.find('.meter-tick').exists()).toBe(false)
    expect(wrapper.find('#changes-title').exists()).toBe(false)
    expect(wrapper.find('#tags-insight-title').exists()).toBe(false)
    expect(wrapper.text()).toContain('Nothing spent yet.')
    expect(wrapper.find('.legend-note').exists()).toBe(false)
    expect(text(wrapper.get('#insight-buckets-title'))).toBe('Spending this month')
  })

  it('shows loading and errors', async () => {
    const pinia = testingPinia()
    useInsightsStore(pinia).load.mockRejectedValue(new Error('Network down'))
    const wrapper = mount(InsightsView, { global: { plugins: [pinia] } })
    expect(wrapper.text()).toContain('Loading…')
    await flushPromises()
    expect(text(wrapper.get('[role="alert"]'))).toBe("Couldn't load insights: Network down")
  })
})
