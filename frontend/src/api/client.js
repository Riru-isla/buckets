import { tokens } from './tokens'

const BASE = '/api/v1'

export class ApiError extends Error {
  constructor(status, body) {
    super(body?.error?.message ?? `Request failed (${status})`)
    this.name = 'ApiError'
    this.status = status
    this.code = body?.error?.code ?? null
    this.details = body?.error?.details ?? {}
  }
}

let onSessionExpired = () => {}
let refreshing = null

// Called when the refresh token is no longer valid (e.g. logged out elsewhere).
export function setSessionExpiredHandler(handler) {
  onSessionExpired = handler
}

async function send(method, path, body) {
  const headers = { Accept: 'application/json' }
  if (body !== undefined) headers['Content-Type'] = 'application/json'
  if (tokens.access) headers.Authorization = `Bearer ${tokens.access}`

  const options = { method, headers }
  if (body !== undefined) options.body = JSON.stringify(body)

  const response = await fetch(`${BASE}${path}`, options)
  const data = await response.json().catch(() => null)
  return { response, data }
}

async function refreshTokens() {
  const { response, data } = await send('POST', '/auth/refresh', { refresh_token: tokens.refresh })
  if (!response.ok) {
    tokens.clear()
    return false
  }
  tokens.save(data)
  return true
}

// Sends a request; on 401 refreshes the access token once (shared between
// concurrent requests) and retries.
export async function request(method, path, body) {
  let { response, data } = await send(method, path, body)

  if (response.status === 401 && tokens.refresh) {
    refreshing ??= refreshTokens().finally(() => {
      refreshing = null
    })
    if (await refreshing) {
      ;({ response, data } = await send(method, path, body))
    } else {
      onSessionExpired()
    }
  }

  if (!response.ok) throw new ApiError(response.status, data)
  return data
}

export const api = {
  get: (path) => request('GET', path),
  post: (path, body = {}) => request('POST', path, body),
  patch: (path, body) => request('PATCH', path, body),
  delete: (path, body) => request('DELETE', path, body),
}
