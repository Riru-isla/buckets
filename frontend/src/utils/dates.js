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

// "November 2026 · since 28 Oct" when the month started (its paycheck arrived)
// on another day than the 1st; just the month otherwise.
export function periodLabel(month) {
  const label = monthLabel(month)
  return month.opened_on && month.opened_on !== month.starts_on
    ? `${label} · since ${shortDate(month.opened_on)}`
    : label
}

export function nextMonthName({ year, month }) {
  return monthNameFormatter.format(Date.UTC(year, month, 1))
}

const shortFormatter = new Intl.DateTimeFormat('en-GB', {
  day: 'numeric',
  month: 'short',
  timeZone: 'UTC',
})

// "2026-10-16" -> "16 Oct"
export function shortDate(iso) {
  const [year, month, day] = iso.split('-').map(Number)
  return shortFormatter.format(Date.UTC(year, month - 1, day))
}

// Today in the user's local time as "YYYY-MM-DD" (what <input type="date"> uses).
export function todayISO(now = new Date()) {
  const pad = (n) => String(n).padStart(2, '0')
  return `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`
}
