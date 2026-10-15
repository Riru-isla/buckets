import { describe, expect, it } from 'vitest'
import { monthLabel, nextMonthName } from '@/utils/dates'

describe('dates', () => {
  it('labels a month', () => {
    expect(monthLabel({ year: 2026, month: 10 })).toBe('October 2026')
  })

  it('names the next month, wrapping the year', () => {
    expect(nextMonthName({ year: 2026, month: 10 })).toBe('November')
    expect(nextMonthName({ year: 2026, month: 12 })).toBe('January')
  })
})
