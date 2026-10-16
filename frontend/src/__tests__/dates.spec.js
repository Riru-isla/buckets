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

describe('shortDate and todayISO', async () => {
  const { shortDate, todayISO } = await import('@/utils/dates')

  it('formats ISO dates as day and short month', () => {
    expect(shortDate('2026-10-03')).toBe('3 Oct')
  })

  it("returns today's local date for date inputs", () => {
    expect(todayISO(new Date(2026, 0, 5, 23, 30))).toBe('2026-01-05')
    expect(todayISO()).toMatch(/^\d{4}-\d{2}-\d{2}$/)
  })
})
