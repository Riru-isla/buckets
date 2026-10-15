// Access/refresh tokens persisted per browser. Storage can be unavailable
// (private mode, blocked site data), so every access is guarded.
const KEY = 'buckets.tokens'

function read() {
  try {
    return JSON.parse(localStorage.getItem(KEY)) ?? {}
  } catch {
    return {}
  }
}

export const tokens = {
  get access() {
    return read().access_token ?? null
  },
  get refresh() {
    return read().refresh_token ?? null
  },
  save({ access_token, refresh_token }) {
    try {
      localStorage.setItem(KEY, JSON.stringify({ access_token, refresh_token }))
    } catch {
      // Storage unavailable: the session just won't survive a reload.
    }
  },
  clear() {
    try {
      localStorage.removeItem(KEY)
    } catch {
      // Nothing stored, nothing to clear.
    }
  },
}
