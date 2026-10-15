// Only follow same-app paths after login ("/settings"), never external URLs.
export function safeRedirect(target) {
  return typeof target === 'string' && target.startsWith('/') && !target.startsWith('//')
    ? target
    : '/'
}
