import { afterEach, describe, expect, it, vi } from 'vitest'
import { lastBucket, rememberBucket } from '@/utils/preferences'

describe('preferences', () => {
  afterEach(() => localStorage.clear())

  it('remembers the last used bucket', () => {
    expect(lastBucket()).toBeNull()
    rememberBucket(42)
    expect(lastBucket()).toBe(42)
  })

  it('works without storage', () => {
    vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
      throw new Error('blocked')
    })
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('blocked')
    })
    expect(() => rememberBucket(1)).not.toThrow()
    expect(lastBucket()).toBeNull()
  })
})
