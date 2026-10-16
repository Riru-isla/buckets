import { describe, expect, it } from 'vitest'
import { mount, RouterLinkStub } from '@vue/test-utils'
import CloseMonth from '@/components/CloseMonth.vue'
import { sampleMonth } from './helpers'

const mountClose = (overrides) =>
  mount(CloseMonth, {
    props: { month: sampleMonth(overrides) },
    global: { stubs: { RouterLink: RouterLinkStub } },
  })

describe('CloseMonth', () => {
  it('links to the month-end review', () => {
    const wrapper = mountClose()
    expect(wrapper.get('h2').text()).toBe('Close October 2026')
    expect(wrapper.text()).toContain('start November')
    expect(wrapper.getComponent(RouterLinkStub).props('to')).toBe('/months/7/close')
    expect(wrapper.getComponent(RouterLinkStub).text()).toBe('Review and close October 2026')
    expect(wrapper.classes()).not.toContain('highlight')
  })

  it('is highlighted when the month needs closing', () => {
    expect(mountClose({ needs_closing: true }).classes()).toContain('highlight')
  })
})
