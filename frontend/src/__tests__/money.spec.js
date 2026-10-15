import { describe, expect, it } from 'vitest'
import { formatAmount, isNegative, isZero, parseAmount, percentage } from '@/utils/money'

describe('formatAmount', () => {
  it('formats Spanish-style with the symbol after the amount', () => {
    expect(formatAmount('1250.5', '€')).toBe('1.250,50 €')
    expect(formatAmount('1000.00', '$')).toBe('1.000,00 $')
    expect(formatAmount('-149.50')).toBe('-149,50 €')
  })
})

describe('parseAmount', () => {
  it.each([
    ['1250', '1250.00'],
    ['1250,5', '1250.50'],
    ['1250.5', '1250.50'],
    ['1.250,50', '1250.50'],
    ['1,250.50', '1250.50'],
    ['1.000', '1000.00'],
    ['1,000', '1000.00'],
    ['1.000.000', '1000000.00'],
    ['12.345', '12345.00'],
    ['€ 40', '40.00'],
    [' 40,00 € ', '40.00'],
    ['0', '0.00'],
    ['007', '7.00'],
    [0.1, '0.10'],
  ])('parses %s as %s', (input, expected) => {
    expect(parseAmount(input)).toBe(expected)
  })

  it.each([
    [''],
    ['   '],
    [null],
    [undefined],
    ['abc'],
    ['-5'],
    ['1.234'.repeat(2)],
    ['12.3456'],
    ['1,5,5'],
  ])('rejects %s', (input) => {
    expect(parseAmount(input)).toBeNull()
  })
})

describe('percentage', () => {
  it('returns the share clamped to 0-100', () => {
    expect(percentage('750', '3000')).toBe(25)
    expect(percentage('4000', '3000')).toBe(100)
    expect(percentage('-5', '3000')).toBe(0)
  })

  it('is 0 when the total is 0', () => {
    expect(percentage('100', '0.00')).toBe(0)
  })
})

describe('sign helpers', () => {
  it('detects negative and zero amounts', () => {
    expect(isNegative('-0.01')).toBe(true)
    expect(isNegative('0.00')).toBe(false)
    expect(isZero('0.00')).toBe(true)
    expect(isZero('0.01')).toBe(false)
  })
})
