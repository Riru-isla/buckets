import { createTestingPinia } from '@pinia/testing'
import { vi } from 'vitest'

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
    {
      id: 31,
      month_id: 7,
      bucket_id: 41,
      bucket_name: 'Savings',
      kind: 'savings',
      amount: '1000.00',
    },
    {
      id: 32,
      month_id: 7,
      bucket_id: 42,
      bucket_name: 'Day to day',
      kind: 'spending',
      amount: '1000.00',
    },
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
