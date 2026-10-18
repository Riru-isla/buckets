import { describe, expect, it } from 'vitest'
import { renderMarkdown } from '@/utils/markdown'

describe('renderMarkdown', () => {
  it('renders bold, lists, tables and line breaks', () => {
    const html = renderMarkdown(
      'You spent **more**:\n\n* **August:** 553,26 €\n* September\n\nend\nnext\n\n| a | b |\n|---|---|\n| 1 | 2 |',
    )
    expect(html).toContain('<strong>more</strong>')
    expect(html).toContain('<li><strong>August:</strong> 553,26 €</li>')
    expect(html).toContain('<td>1</td>')
    expect(html).toContain('end<br>')
  })

  it('never outputs HTML, links or images from the reply', () => {
    const html = renderMarkdown(
      '<img src=x onerror=alert(1)> [click](https://evil.test) ![x](https://evil.test/?d=secret) <https://evil.test> https://evil.test',
    )
    expect(html).not.toMatch(/<img|<a |<script/)
    expect(html).toContain('&lt;img src=x onerror=alert(1)&gt;')
  })
})
