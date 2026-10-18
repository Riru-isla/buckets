import MarkdownIt from 'markdown-it'

// Assistant replies are untrusted: the model writes them after reading data
// (e.g. expense descriptions) that anyone could have typed. So no raw HTML, and
// no links or images either — an image URL could carry data out of the page.
const md = new MarkdownIt({ html: false, linkify: false, typographer: false, breaks: true })
md.disable(['link', 'image', 'autolink'])

// Markdown (bold, lists, tables...) as safe HTML.
export function renderMarkdown(text) {
  return md.render(text)
}
