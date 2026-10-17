import { describe, expect, it } from 'vitest'
import { mount } from '@vue/test-utils'
import NextMonthPlan from '@/components/NextMonthPlan.vue'
import { allocation, sampleMonth, testingPinia } from './helpers'

const preview = () =>
  sampleMonth({
    id: 999,
    month: 11,
    income_entries: [
      { id: 1, income_source_id: 21, income_source_name: 'Main job', expected_amount: '3000.00' },
      { id: 2, income_source_id: 555, income_source_name: 'Freelance', expected_amount: '400.00' },
    ],
    allocations: [
      allocation({
        bucket_id: 41,
        bucket_name: 'Savings',
        amount: '1300.00',
        carried_over: '300.00',
      }),
      allocation({
        bucket_id: 42,
        bucket_name: 'Fixed',
        bucket_color: 'blue',
        amount: '950.00',
        carried_over: '-50.00',
      }),
      allocation({ bucket_id: 43, bucket_name: 'Day to day', bucket_color: 'violet' }),
    ],
  })

function mountPlan(newIncomes = [{ name: 'Freelance', amount: '400.00' }]) {
  return mount(NextMonthPlan, {
    props: {
      preview: preview(),
      existingSourceIds: [21],
      newIncomes,
      previousName: 'October 2026',
      savingsAfter: '1250.00',
    },
    global: { plugins: [testingPinia()] },
  })
}

async function editAmount(wrapper, label, value) {
  await wrapper.get(`[aria-label="Edit ${label}"]`).trigger('click')
  await wrapper.get(`input[aria-label="${label}"]`).setValue(value)
  await wrapper.get(`input[aria-label="${label}"]`).trigger('keydown.enter')
}

describe('NextMonthPlan', () => {
  it('shows the next month with its summary', () => {
    const wrapper = mountPlan()
    expect(wrapper.get('.eyebrow').text()).toBe('Step 2 of 2')
    expect(wrapper.get('h1').text()).toBe('Plan November 2026')
    expect(wrapper.find('[aria-label="Month summary"]').exists()).toBe(true)
    expect(wrapper.get('.savings-after').text()).toBe('Savings fund after closing: 1.250,00 €')
  })

  it('lists existing income, and new income from the plan only once', () => {
    const wrapper = mountPlan()
    const names = wrapper.get('[aria-labelledby="plan-income-title"]').findAll('.row-name')
    expect(names.map((n) => n.text())).toEqual(['Main job', 'Freelance New'])
  })

  it('reports edits to existing and new income', async () => {
    const wrapper = mountPlan()
    await editAmount(wrapper, 'Main job expected in November 2026', '3200')
    await editAmount(wrapper, 'Freelance expected in November 2026', '450')
    await wrapper.get('[aria-label="Remove Freelance"]').trigger('click')

    expect(wrapper.emitted('set-income')).toEqual([[21, '3200.00']])
    expect(wrapper.emitted('set-new-income')).toEqual([[0, '450.00']])
    expect(wrapper.emitted('remove-income')).toEqual([[0]])
  })

  it('adds income after validating it', async () => {
    const wrapper = mountPlan([])
    const form = wrapper.get('[aria-labelledby="plan-income-title"] form')
    await form.trigger('submit')
    expect(wrapper.get('[role="alert"]').text()).toBe(
      'Give the income a name and an expected amount.',
    )

    await wrapper.get('[aria-label="New income name"]').setValue(' Rental ')
    await wrapper.get('[aria-label="New income expected amount"]').setValue('250')
    await form.trigger('submit')

    expect(wrapper.emitted('add-income')).toEqual([[{ name: 'Rental', amount: '250.00' }]])
    expect(wrapper.find('[role="alert"]').exists()).toBe(false)
    expect(wrapper.get('[aria-label="New income name"]').element.value).toBe('')
  })

  it('shows buckets in their color with money carried from last month, editable', async () => {
    const wrapper = mountPlan()
    const rows = wrapper.get('[aria-labelledby="plan-buckets-title"]').findAll('.row')
    expect(rows[1].classes()).toContain('bucket-blue')
    expect(rows.map((r) => r.find('.carried').exists() && r.get('.carried').text())).toEqual([
      'Includes +300,00 € from October 2026',
      'Includes -50,00 € from October 2026',
      false,
    ])

    await editAmount(wrapper, 'Day to day in November 2026', '1100')
    expect(wrapper.emitted('set-bucket')).toEqual([[43, '1100.00']])
  })
})
