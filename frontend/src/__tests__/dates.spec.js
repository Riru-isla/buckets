import { describe, expect, it } from 'vitest'
import { monthLabel, nextMonthName, periodLabel } from '@/utils/dates'

// Any kind of space (incl. non-breaking) as one space.
const clean = (value) => value.replace(/\s+/g, ' ')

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

  it('names a month with the day it started when that is not the 1st', () => {
    expect(
      clean(
        periodLabel({ year: 2026, month: 11, starts_on: '2026-11-01', opened_on: '2026-10-28' }),
      ),
    ).toBe('November 2026 · since 28 Oct')
    expect(
      periodLabel({ year: 2026, month: 11, starts_on: '2026-11-01', opened_on: '2026-11-01' }),
    ).toBe(monthLabel({ year: 2026, month: 11 }))
    expect(periodLabel({ year: 2026, month: 11 })).toBe(monthLabel({ year: 2026, month: 11 }))
  })
})
