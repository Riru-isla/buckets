import { afterEach, describe, expect, it, vi } from 'vitest'
import { tokens } from '@/api/tokens'

describe('tokens', () => {
  afterEach(() => localStorage.clear())

  it('saves, reads and clears tokens', () => {
    tokens.save({ access_token: 'a', refresh_token: 'r', user: { id: 1 } })
    expect(tokens.access).toBe('a')
    expect(tokens.refresh).toBe('r')
    expect(JSON.parse(localStorage.getItem('buckets.tokens'))).toEqual({
      access_token: 'a',
      refresh_token: 'r',
    })

    tokens.clear()
    expect(tokens.access).toBeNull()
    expect(tokens.refresh).toBeNull()
  })

  it('treats corrupted storage as empty', () => {
    localStorage.setItem('buckets.tokens', '{not json')
    expect(tokens.access).toBeNull()
  })

  it('survives storage being unavailable', () => {
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('blocked')
    })
    vi.spyOn(Storage.prototype, 'removeItem').mockImplementation(() => {
      throw new Error('blocked')
    })

    expect(() => tokens.save({ access_token: 'a', refresh_token: 'r' })).not.toThrow()
    expect(() => tokens.clear()).not.toThrow()
  })
})
