// Must match Bucket::COLORS in the backend. Each name maps to a light and dark
// shade in main.css (.bucket-<name> sets --bucket and --bucket-soft).
export const BUCKET_COLORS = ['teal', 'blue', 'violet', 'amber', 'green', 'pink', 'orange', 'slate']

export function bucketClass(color) {
  return `bucket-${BUCKET_COLORS.includes(color) ? color : 'teal'}`
}
