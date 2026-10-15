const monthFormatter = new Intl.DateTimeFormat('en-GB', {
  month: 'long',
  year: 'numeric',
  timeZone: 'UTC',
})
const monthNameFormatter = new Intl.DateTimeFormat('en-GB', { month: 'long', timeZone: 'UTC' })

// month: { year, month } as returned by the API (month is 1-12)
export function monthLabel({ year, month }) {
  return monthFormatter.format(Date.UTC(year, month - 1, 1))
}

export function nextMonthName({ year, month }) {
  return monthNameFormatter.format(Date.UTC(year, month, 1))
}
