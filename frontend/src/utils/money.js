// Amounts travel as strings with two decimals ("1250.50"). The frontend never
// does money math; numbers are only used for display (formatting, bar widths).

const formatter = new Intl.NumberFormat('es-ES', {
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
  useGrouping: 'always',
})

const wholeFormatter = new Intl.NumberFormat('es-ES', {
  maximumFractionDigits: 0,
  useGrouping: 'always',
})

export function formatAmount(amount, symbol = '€') {
  return `${formatter.format(Number(amount))} ${symbol}`
}

// Rounded to whole units for quick reading: "1.235 €".
export function formatWhole(amount, symbol = '€') {
  return `${wholeFormatter.format(Math.round(Number(amount)))} ${symbol}`
}

// a - b as an amount string, exact to the cent (display only).
export function subtractAmounts(a, b) {
  const cents = Math.round(Number(a) * 100) - Math.round(Number(b) * 100)
  return (cents / 100).toFixed(2)
}

// Accepts what people type on a phone: "1250", "1250,5", "1.250,50", "1,250.50", "€ 40".
// Returns a normalized "1250.50" string, or null when it isn't a valid non-negative amount.
export function parseAmount(input) {
  let value = String(input ?? '').replace(/[\s€£$¥]/g, '')
  if (value === '') return null

  const lastComma = value.lastIndexOf(',')
  const lastDot = value.lastIndexOf('.')
  if (lastComma !== -1 && lastDot !== -1) {
    // Both present: the last one is the decimal separator.
    const thousands = lastComma > lastDot ? '.' : ','
    value = value.split(thousands).join('').replace(',', '.')
  } else if (lastComma !== -1) {
    value = /^\d{1,3}(,\d{3})+$/.test(value) ? value.split(',').join('') : value.replace(',', '.')
  } else if (/^\d{1,3}(\.\d{3})+$/.test(value)) {
    value = value.split('.').join('') // "1.000" = one thousand
  }

  const match = /^(\d+)(?:\.(\d{1,2}))?$/.exec(value)
  if (!match) return null
  const whole = match[1].replace(/^0+(?=\d)/, '')
  return `${whole}.${(match[2] ?? '').padEnd(2, '0')}`
}

// Share of `part` in `total` as a 0-100 number for progress bars.
export function percentage(part, total) {
  const totalNumber = Number(total)
  if (totalNumber <= 0) return 0
  return Math.min(100, Math.max(0, (Number(part) / totalNumber) * 100))
}

export function isNegative(amount) {
  return Number(amount) < 0
}

export function isZero(amount) {
  return Number(amount) === 0
}

const compactFormatter = new Intl.NumberFormat('es-ES', {
  notation: 'compact',
  maximumFractionDigits: 1,
})

// Axis ticks: "0", "500", "1,5 mil" -> kept short with the symbol after.
export function formatCompact(amount, symbol = '€') {
  return `${compactFormatter.format(Number(amount))} ${symbol}`
}

// "1250.50" - "1000.00" -> -1 | 0 | 1 (display decisions only, never stored)
export function compareAmounts(a, b) {
  return Math.sign(Number(a) - Number(b))
}
