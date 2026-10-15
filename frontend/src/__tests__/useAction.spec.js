import { describe, expect, it } from 'vitest'
import { useAction } from '@/composables/useAction'

describe('useAction', () => {
  it('tracks busy state and reports success', async () => {
    const { busy, error, run } = useAction()
    let resolve
    const pending = run(() => new Promise((r) => (resolve = r)))

    expect(busy.value).toBe(true)
    resolve()
    await expect(pending).resolves.toBe(true)
    expect(busy.value).toBe(false)
    expect(error.value).toBe('')
  })

  it('captures the error message and clears it on the next run', async () => {
    const { error, run } = useAction()

    await expect(run(() => Promise.reject(new Error('Boom')))).resolves.toBe(false)
    expect(error.value).toBe('Boom')

    await run(() => Promise.resolve())
    expect(error.value).toBe('')
  })
})
