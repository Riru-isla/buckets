import { afterEach, describe, expect, it, vi } from 'vitest'
import {
  assistantProvider,
  lastBucket,
  rememberAssistantProvider,
  rememberBucket,
} from '@/utils/preferences'

describe('preferences', () => {
  afterEach(() => localStorage.clear())

  it('remembers the last used bucket', () => {
    expect(lastBucket()).toBeNull()
    rememberBucket(42)
    expect(lastBucket()).toBe(42)
  })

  it('remembers the assistant model, automatic by default', () => {
    expect(assistantProvider()).toBe('')
    rememberAssistantProvider('gemini')
    expect(assistantProvider()).toBe('gemini')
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
    expect(() => rememberAssistantProvider('claude')).not.toThrow()
    expect(assistantProvider()).toBe('')
  })
})
