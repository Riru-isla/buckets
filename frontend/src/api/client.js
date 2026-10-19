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

// body: a value sent as JSON, or FormData (files) sent as is.
// raw: return the successful response unread (e.g. an image), not its JSON.
async function send(method, path, body, raw = false) {
  const headers = { Accept: 'application/json' }
  const isForm = body instanceof FormData
  if (body !== undefined && !isForm) headers['Content-Type'] = 'application/json'
  if (tokens.access) headers.Authorization = `Bearer ${tokens.access}`

  const options = { method, headers }
  if (body !== undefined) options.body = isForm ? body : JSON.stringify(body)

  const response = await fetch(`${BASE}${path}`, options)
  const data = raw && response.ok ? null : await response.json().catch(() => null)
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
export async function request(method, path, body, raw = false) {
  let { response, data } = await send(method, path, body, raw)

  if (response.status === 401 && tokens.refresh) {
    refreshing ??= refreshTokens().finally(() => {
      refreshing = null
    })
    if (await refreshing) {
      ;({ response, data } = await send(method, path, body, raw))
    } else {
      onSessionExpired()
    }
  }

  if (!response.ok) throw new ApiError(response.status, data)
  return raw ? response.blob() : data
}

export const api = {
  get: (path) => request('GET', path),
  post: (path, body = {}) => request('POST', path, body),
  patch: (path, body) => request('PATCH', path, body),
  delete: (path, body) => request('DELETE', path, body),
  // formData: e.g. a photo, sent as multipart.
  upload: (path, formData) => request('POST', path, formData),
  // A file behind the login (e.g. a receipt photo), as a Blob.
  blob: (path) => request('GET', path, undefined, true),
}
