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
