import { describe, expect, it } from 'vitest'
import { mount, RouterLinkStub } from '@vue/test-utils'
import ExpenseRow from '@/components/ExpenseRow.vue'
import { sampleExpense, testingPinia } from './helpers'

const mountRow = (overrides) =>
  mount(ExpenseRow, {
    props: { expense: sampleExpense(overrides) },
    global: { plugins: [testingPinia()], stubs: { RouterLink: RouterLinkStub } },
  })

describe('ExpenseRow', () => {
  it('shows a confirmed expense and links to its edit page', () => {
    const wrapper = mountRow({ tags: ['food', 'weekly'] })
    expect(wrapper.findComponent(RouterLinkStub).props('to')).toBe('/expenses/51')
    expect(wrapper.get('.expense-meta').text()).toBe('Groceries · 16 Oct')
    expect(wrapper.findAll('.chip').map((c) => c.text())).toEqual(['#food', '#weekly'])
    expect(wrapper.text()).toContain('40,50 €')
    expect(wrapper.find('button').exists()).toBe(false)
  })

  it('opens the pay form for an expected expense and closes it again', async () => {
    const wrapper = mountRow({ status: 'expected', spent_on: null, repeats_monthly: true })
    expect(wrapper.classes()).toContain('expected')
    expect(wrapper.get('.expense-meta').text()).toBe('Groceries · monthly')
    expect(wrapper.find('.chips').exists()).toBe(false)

    await wrapper.get('button').trigger('click')
    expect(wrapper.find('.pay-form').exists()).toBe(true)
    expect(wrapper.find('.expense-side button').exists()).toBe(false)

    await wrapper.get('.pay-form button.secondary').trigger('click')
    expect(wrapper.find('.pay-form').exists()).toBe(false)

    await wrapper.get('.expense-side button').trigger('click')
    wrapper.findComponent({ name: 'PayExpenseForm' }).vm.$emit('done')
    await wrapper.vm.$nextTick()
    expect(wrapper.find('.pay-form').exists()).toBe(false)
  })
})
