// Small per-browser conveniences. Storage may be unavailable, so it's optional.
const LAST_BUCKET = 'buckets.lastBucket'

export function lastBucket() {
  try {
    return Number(localStorage.getItem(LAST_BUCKET)) || null
  } catch {
    return null
  }
}

export function rememberBucket(id) {
  try {
    localStorage.setItem(LAST_BUCKET, String(id))
  } catch {
    // Not remembered; the form falls back to the first bucket.
  }
}

const ASSISTANT_PROVIDER = 'buckets.assistantProvider'

// The AI model picked in the assistant ('' = automatic).
export function assistantProvider() {
  try {
    return localStorage.getItem(ASSISTANT_PROVIDER) ?? ''
  } catch {
    return ''
  }
}

export function rememberAssistantProvider(name) {
  try {
    localStorage.setItem(ASSISTANT_PROVIDER, name)
  } catch {
    // Not remembered; the assistant goes back to automatic next time.
  }
}
