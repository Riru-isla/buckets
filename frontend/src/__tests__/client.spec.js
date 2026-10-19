import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { api, ApiError, setSessionExpiredHandler } from '@/api/client'
import { tokens } from '@/api/tokens'
import { jsonResponse } from './helpers'

describe('api client', () => {
  let fetchMock

  beforeEach(() => {
    fetchMock = vi.fn()
    vi.stubGlobal('fetch', fetchMock)
  })

  afterEach(() => {
    vi.unstubAllGlobals()
    localStorage.clear()
    setSessionExpiredHandler(() => {})
  })

  it('sends JSON with the bearer token and returns the parsed body', async () => {
    tokens.save({ access_token: 'access-1', refresh_token: 'refresh-1' })
    fetchMock.mockResolvedValue(jsonResponse(200, { ok: true }))

    await expect(api.patch('/buckets/1', { name: 'X' })).resolves.toEqual({ ok: true })

    expect(fetchMock).toHaveBeenCalledWith('/api/v1/buckets/1', {
      method: 'PATCH',
      headers: {
        Accept: 'application/json',
        'Content-Type': 'application/json',
        Authorization: 'Bearer access-1',
      },
      body: '{"name":"X"}',
    })
  })

  it('sends GET without body or token when logged out', async () => {
    fetchMock.mockResolvedValue(jsonResponse(200, {}))

    await api.get('/health')

    expect(fetchMock).toHaveBeenCalledWith('/api/v1/health', {
      method: 'GET',
      headers: { Accept: 'application/json' },
    })
  })

  it('posts an empty object by default and supports delete with a body', async () => {
    fetchMock.mockResolvedValue(jsonResponse(204, null))

    await api.post('/months/1/close')
    await api.delete('/auth/logout', { refresh_token: 'r' })

    expect(fetchMock.mock.calls[0][1].body).toBe('{}')
    expect(fetchMock.mock.calls[1][1]).toMatchObject({
      method: 'DELETE',
      body: '{"refresh_token":"r"}',
    })
  })

  it('throws ApiError with the server error details', async () => {
    fetchMock.mockResolvedValue(
      jsonResponse(422, {
        error: { code: 'validation_failed', message: 'Name is taken', details: { name: ['x'] } },
      }),
    )

    const error = await api.post('/buckets', {}).catch((e) => e)

    expect(error).toBeInstanceOf(ApiError)
    expect(error).toMatchObject({
      status: 422,
      code: 'validation_failed',
      message: 'Name is taken',
    })
    expect(error.details).toEqual({ name: ['x'] })
  })

  it('handles non-JSON error bodies', async () => {
    fetchMock.mockResolvedValue({
      ok: false,
      status: 502,
      json: () => Promise.reject(new Error('html')),
    })

    const error = await api.get('/me').catch((e) => e)

    expect(error).toMatchObject({
      status: 502,
      code: null,
      message: 'Request failed (502)',
      details: {},
    })
  })

  it('uploads files as multipart, without a JSON content type', async () => {
    tokens.save({ access_token: 'access-1', refresh_token: 'refresh-1' })
    fetchMock.mockResolvedValue(jsonResponse(202, { receipt: { id: 1 } }))
    const form = new FormData()
    form.append('photo', new Blob(['x'], { type: 'image/jpeg' }), 'receipt.jpg')

    await expect(api.upload('/receipts', form)).resolves.toEqual({ receipt: { id: 1 } })

    const [, options] = fetchMock.mock.calls[0]
    expect(options.body).toBe(form)
    expect(options.headers).toEqual({
      Accept: 'application/json',
      Authorization: 'Bearer access-1',
    })
  })

  it('downloads files behind the login as blobs, with JSON errors', async () => {
    const image = new Blob(['png'], { type: 'image/png' })
    const json = vi.fn()
    fetchMock.mockResolvedValueOnce({
      ok: true,
      status: 200,
      json,
      blob: () => Promise.resolve(image),
    })

    await expect(api.blob('/receipts/1/photo')).resolves.toBe(image)
    expect(json).not.toHaveBeenCalled()

    fetchMock.mockResolvedValueOnce(
      jsonResponse(404, { error: { code: 'not_found', message: 'Gone' } }),
    )
    await expect(api.blob('/receipts/2/photo')).rejects.toMatchObject({
      status: 404,
      message: 'Gone',
    })
  })

  it('refreshes once on 401 and retries with the new token', async () => {
    tokens.save({ access_token: 'old', refresh_token: 'refresh-1' })
    fetchMock
      .mockResolvedValueOnce(jsonResponse(401, { error: { code: 'unauthorized' } }))
      .mockResolvedValueOnce(jsonResponse(200, { access_token: 'new', refresh_token: 'refresh-2' }))
      .mockResolvedValueOnce(jsonResponse(200, { user: { id: 1 } }))

    await expect(api.get('/me')).resolves.toEqual({ user: { id: 1 } })

    expect(fetchMock.mock.calls[1][0]).toBe('/api/v1/auth/refresh')
    expect(fetchMock.mock.calls[1][1].body).toBe('{"refresh_token":"refresh-1"}')
    expect(fetchMock.mock.calls[2][1].headers.Authorization).toBe('Bearer new')
    expect(tokens.refresh).toBe('refresh-2')
  })

  it('shares one refresh between concurrent requests', async () => {
    tokens.save({ access_token: 'old', refresh_token: 'refresh-1' })
    fetchMock.mockImplementation((url, options) => {
      if (url.endsWith('/auth/refresh'))
        return Promise.resolve(jsonResponse(200, { access_token: 'new', refresh_token: 'r2' }))
      const authorized = options.headers.Authorization === 'Bearer new'
      return Promise.resolve(authorized ? jsonResponse(200, { url }) : jsonResponse(401, {}))
    })

    await Promise.all([api.get('/me'), api.get('/household')])

    expect(fetchMock.mock.calls.filter(([url]) => url.endsWith('/auth/refresh'))).toHaveLength(1)
  })

  it('expires the session when the refresh token is rejected', async () => {
    const expired = vi.fn()
    setSessionExpiredHandler(expired)
    tokens.save({ access_token: 'old', refresh_token: 'revoked' })
    fetchMock
      .mockResolvedValueOnce(jsonResponse(401, {}))
      .mockResolvedValueOnce(jsonResponse(401, { error: { code: 'invalid_refresh_token' } }))

    await expect(api.get('/me')).rejects.toMatchObject({ status: 401 })

    expect(expired).toHaveBeenCalledOnce()
    expect(tokens.refresh).toBeNull()
  })

  it('does not try to refresh without a refresh token (e.g. wrong password)', async () => {
    fetchMock.mockResolvedValue(
      jsonResponse(401, { error: { code: 'invalid_credentials', message: 'Invalid' } }),
    )

    await expect(api.post('/auth/login', {})).rejects.toMatchObject({ code: 'invalid_credentials' })
    expect(fetchMock).toHaveBeenCalledOnce()
  })

  it('has a harmless default session-expired handler', async () => {
    vi.resetModules()
    const fresh = await import('@/api/client')
    tokens.save({ access_token: 'old', refresh_token: 'revoked' })
    fetchMock.mockResolvedValue(jsonResponse(401, {}))

    await expect(fresh.api.get('/me')).rejects.toBeInstanceOf(fresh.ApiError)
  })
})
