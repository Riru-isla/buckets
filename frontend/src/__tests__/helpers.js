import { createTestingPinia } from '@pinia/testing'
import { vi } from 'vitest'

// Bucket allocation as returned by the API; remaining/free derived from the inputs
// with plain decimal strings to keep fixtures readable.
export const allocation = ({
  spent = '0.00',
  expected = '0.00',
  amount = '1000.00',
  ...rest
} = {}) => {
  const cents = (value) => Math.round(Number(value) * 100)
  const asAmount = (c) => (c / 100).toFixed(2)
  const remaining = cents(amount) - cents(spent)
  return {
    id: 31,
    month_id: 7,
    bucket_id: 41,
    bucket_name: 'Savings',
    bucket_color: 'teal',
    kind: 'spending',
    amount,
    carried_over: '0.00',
    spent,
    expected,
    remaining: asAmount(remaining),
    free: asAmount(remaining - cents(expected)),
    ...rest,
  }
}

export const sampleExpense = (overrides = {}) => ({
  id: 51,
  month_id: 7,
  bucket_id: 42,
  bucket_name: 'Day to day',
  bucket_color: 'violet',
  category_id: 61,
  category_name: 'Groceries',
  description: 'Mercadona',
  amount: '40.50',
  status: 'confirmed',
  spent_on: '2026-10-16',
  note: null,
  tags: [],
  recurring_expense_id: null,
  repeats_monthly: false,
  created_by: 'Alex',
  ...overrides,
})

export const sampleCategories = () => [
  { id: 61, name: 'Groceries', position: 1, archived: false },
  { id: 62, name: 'Hobbies', position: 2, archived: false },
  { id: 63, name: 'Other', position: 3, archived: false },
]

export const sampleMonth = (overrides = {}) => ({
  id: 7,
  year: 2026,
  month: 10,
  starts_on: '2026-10-01',
  ends_on: '2026-10-31',
  status: 'open',
  needs_closing: false,
  expected_income: '3000.00',
  real_income: '0.00',
  total_allocated: '2000.00',
  unallocated: '1000.00',
  total_spent: '250.00',
  total_expected_expenses: '10.00',
  left_to_spend: '1750.00',
  income_entries: [
    {
      id: 11,
      month_id: 7,
      income_source_id: 21,
      income_source_name: 'Main job',
      expected_amount: '3000.00',
      real_amount: null,
      difference: null,
    },
  ],
  allocations: [
    allocation({ id: 31, bucket_id: 41, bucket_name: 'Savings', kind: 'savings' }),
    allocation({
      id: 32,
      bucket_id: 42,
      bucket_name: 'Day to day',
      bucket_color: 'violet',
      spent: '250.00',
      expected: '10.00',
    }),
  ],
  ...overrides,
})

export const sampleUser = (overrides = {}) => ({
  id: 1,
  email: 'alex@example.test',
  display_name: 'Alex',
  currency_symbol: '€',
  role: 'owner',
  household_id: 1,
  ...overrides,
})

// Pinia with real getters and stubbed (spy) actions.
export function testingPinia(initialState = {}) {
  return createTestingPinia({ createSpy: vi.fn, initialState })
}

export function jsonResponse(status, body) {
  return { ok: status >= 200 && status < 300, status, json: () => Promise.resolve(body) }
}

export const samplePurchase = (overrides = {}) => ({
  id: 1,
  name: 'iPhone',
  category_id: 64,
  category_name: 'Shopping',
  total_amount: '1300.00',
  paid_amount: '300.00',
  remaining: '1000.00',
  monthly_amount: '200.00',
  bucket_id: 41,
  bucket_name: 'Savings',
  bucket_color: 'teal',
  started_on: '2026-10-17',
  paid_off: false,
  payments_left: 5,
  last_payment_month: '2027-03-01',
  note: null,
  payments: [
    {
      kind: 'bucket',
      status: 'expected',
      amount: '200.00',
      date: '2026-10-01',
      description: 'iPhone payment',
      bucket_name: 'Savings',
      bucket_color: 'teal',
    },
    {
      kind: 'savings',
      status: 'paid',
      amount: '300.00',
      date: '2026-10-17',
      description: 'Upfront payment',
    },
  ],
  ...overrides,
})
