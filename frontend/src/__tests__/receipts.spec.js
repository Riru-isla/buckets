import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils'
import { api } from '@/api/client'
import { useReceiptsStore } from '@/stores/receipts'
import ReceiptPhoto from '@/components/ReceiptPhoto.vue'
import ReceiptsView from '@/views/ReceiptsView.vue'
import { testingPinia } from './helpers'

vi.mock('@/api/client', () => ({
  api: { get: vi.fn(), post: vi.fn(), delete: vi.fn(), upload: vi.fn(), blob: vi.fn() },
}))

const receipt = (overrides = {}) => ({
  id: 1,
  status: 'to_review',
  proposal: { description: 'Supermercado Ejemplo', amount: '15.25', spent_on: '2026-10-14' },
  provider: 'local',
  model: 'buckets-qwen35-9b',
  error: null,
  expense_id: null,
  created_at: '2026-10-19T21:30:00+02:00',
  ...overrides,
})

describe('receipts store', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    vi.clearAllMocks()
  })

  it('loads the list and counts the ones to review or still being read', async () => {
    api.get.mockResolvedValue({ receipts: [receipt(), receipt({ id: 2, status: 'reading' })] })
    const receipts = useReceiptsStore()

    await receipts.load()

    expect(api.get).toHaveBeenCalledWith('/receipts')
    expect(receipts.toReview).toBe(1)
    expect(receipts.reading).toBe(true)

    receipts.list = [receipt({ status: 'reading', stuck: true })]
    expect(receipts.reading).toBe(false)
  })

  it('separates what needs attention from the history', () => {
    const receipts = useReceiptsStore()
    receipts.list = ['reading', 'to_review', 'failed', 'accepted', 'rejected'].map((status, id) =>
      receipt({ id, status }),
    )
    expect(receipts.open.map((r) => r.status)).toEqual(['reading', 'to_review', 'failed'])
    expect(receipts.history.map((r) => r.status)).toEqual(['accepted', 'rejected'])
  })

  it('undoes a rejection, or deletes a rejected receipt for good', async () => {
    const receipts = useReceiptsStore()
    receipts.list = [receipt({ status: 'rejected' }), receipt({ id: 2, status: 'rejected' })]

    api.post.mockResolvedValue({ receipt: receipt() })
    await receipts.restore(1)
    expect(api.post).toHaveBeenCalledWith('/receipts/1/restore')
    expect(receipts.list[0].status).toBe('to_review')

    api.delete.mockResolvedValue(null)
    await receipts.remove(2)
    expect(api.delete).toHaveBeenCalledWith('/receipts/2')
    expect(receipts.list.map((r) => r.id)).toEqual([1])
  })

  it('fetches one receipt', async () => {
    api.get.mockResolvedValue({ receipt: receipt({ id: 5 }) })
    expect(await useReceiptsStore().fetch(5)).toMatchObject({ id: 5 })
    expect(api.get).toHaveBeenCalledWith('/receipts/5')
  })

  it('uploads a photo as multipart and adds it on top', async () => {
    api.upload.mockResolvedValue({ receipt: receipt({ id: 3, status: 'reading' }) })
    const receipts = useReceiptsStore()
    receipts.list = [receipt()]
    const file = new File(['jpg'], 'receipt.jpg', { type: 'image/jpeg' })

    await receipts.upload(file)

    const [path, form] = api.upload.mock.calls[0]
    expect(path).toBe('/receipts')
    expect(form.get('photo')).toBeInstanceOf(File)
    expect(receipts.list.map((r) => r.id)).toEqual([3, 1])
  })

  it('rejects or reads again, optionally with another model, updating the list', async () => {
    const receipts = useReceiptsStore()
    receipts.list = [receipt()]

    api.post.mockResolvedValue({ receipt: receipt({ status: 'rejected' }) })
    await receipts.reject(1)
    expect(api.post).toHaveBeenCalledWith('/receipts/1/reject')
    expect(receipts.list[0].status).toBe('rejected')

    api.post.mockResolvedValue({ receipt: receipt({ status: 'reading' }) })
    await receipts.readAgain(1)
    expect(api.post).toHaveBeenLastCalledWith('/receipts/1/read', {})
    await receipts.readAgain(1, 'claude')
    expect(api.post).toHaveBeenLastCalledWith('/receipts/1/read', { provider: 'claude' })
    expect(receipts.list[0].status).toBe('reading')

    api.post.mockResolvedValue({ receipt: receipt({ id: 99 }) })
    await receipts.reject(99)
    expect(receipts.list).toHaveLength(1)
  })

  it('fetches each photo once, behind the login', async () => {
    const blob = new Blob(['png'])
    api.blob.mockResolvedValue(blob)
    URL.createObjectURL = vi.fn(() => 'blob:photo-1')
    const receipts = useReceiptsStore()

    expect(await receipts.photoUrl(1)).toBe('blob:photo-1')
    expect(await receipts.photoUrl(1)).toBe('blob:photo-1')
    expect(api.blob).toHaveBeenCalledTimes(1)
    expect(api.blob).toHaveBeenCalledWith('/receipts/1/photo')
    expect(URL.createObjectURL).toHaveBeenCalledWith(blob)
  })
})

describe('ReceiptPhoto', () => {
  it('shows the photo once loaded, or says it could not load it', async () => {
    const pinia = testingPinia()
    const receipts = useReceiptsStore(pinia)
    receipts.photoUrl.mockResolvedValue('blob:photo-1')
    const wrapper = mount(ReceiptPhoto, { props: { id: 1 }, global: { plugins: [pinia] } })
    expect(wrapper.text()).toBe('Loading photo…')
    await flushPromises()
    expect(wrapper.get('img').attributes()).toMatchObject({
      src: 'blob:photo-1',
      alt: 'Receipt photo',
    })

    receipts.photoUrl.mockRejectedValue(new Error('gone'))
    const failed = mount(ReceiptPhoto, { props: { id: 2 }, global: { plugins: [pinia] } })
    await flushPromises()
    expect(failed.text()).toBe("Couldn't load the photo")
  })
})

describe('ReceiptsView', () => {
  afterEach(() => vi.useRealTimers())

  async function mountView(list = [receipt()]) {
    const pinia = testingPinia({ receipts: { list } })
    const wrapper = mount(ReceiptsView, {
      global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub, ReceiptPhoto: true } },
    })
    await flushPromises()
    return { wrapper, receipts: useReceiptsStore(pinia) }
  }

  const button = (node, label) => node.findAll('button').find((b) => b.text() === label)

  it('lists receipts with what was read, and links to the review', async () => {
    const { wrapper, receipts } = await mountView([
      receipt(),
      receipt({ id: 2, status: 'reading', proposal: null, model: null }),
      receipt({ id: 3, status: 'accepted', proposal: { description: 'Bar', amount: '3.50' } }),
    ])
    expect(receipts.load).toHaveBeenCalled()
    const [toReview, reading] = wrapper.findAll(
      '.receipt-list:not(details .receipt-list) > .receipt',
    )
    const accepted = wrapper.get('details .receipt')

    expect(toReview.get('.receipt-status').text()).toBe('To review · 19 Oct')
    expect(toReview.get('.receipt-proposal').text().replace(/\s+/g, ' ')).toBe(
      'Supermercado Ejemplo · 15,25 € · 14 Oct',
    )
    expect(toReview.text()).toContain('Read by buckets-qwen35-9b')
    expect(toReview.getComponent(RouterLinkStub).props('to')).toBe('/expenses/new?receipt=1')
    expect(reading.get('.receipt-status').text()).toContain('Reading…')
    expect(reading.find('.receipt-actions').exists()).toBe(false)
    expect(accepted.get('.receipt-proposal').text()).not.toContain('Oct')
    expect(accepted.find('.receipt-actions').exists()).toBe(false)
  })

  it('keeps added and rejected receipts in a folded history, rejected ones undoable', async () => {
    const { wrapper, receipts } = await mountView([
      receipt({ id: 1, status: 'accepted' }),
      receipt({ id: 2, status: 'rejected', deleted_on: '2026-10-28' }),
    ])
    expect(wrapper.text()).toContain('Nothing to review.')
    const history = wrapper.get('details.receipt-history')
    expect(history.get('summary').text()).toBe('History (2)')
    const [accepted, rejected] = history.findAll('.receipt')

    expect(accepted.find('.receipt-actions').exists()).toBe(false)
    expect(rejected.text()).toContain('Deleted for good on 28 Oct.')

    await button(rejected, 'Undo').trigger('click')
    expect(receipts.restore).toHaveBeenCalledWith(2)

    await rejected.get('.confirm-button button').trigger('click')
    expect(rejected.text()).toContain('Delete this receipt and its photo for good?')
    await rejected.get('.confirm-prompt button').trigger('click')
    expect(receipts.remove).toHaveBeenCalledWith(2)
  })

  it('still shows a rejected receipt without a deletion date', async () => {
    const { wrapper } = await mountView([receipt({ status: 'rejected', deleted_on: null })])
    const rejected = wrapper.get('details .receipt')
    expect(rejected.text()).toContain('Rejected')
    expect(rejected.text()).not.toContain('Deleted for good')
    expect(button(rejected, 'Undo')).toBeDefined()
  })

  it('offers to read again or add by hand when reading failed', async () => {
    const { wrapper, receipts } = await mountView([
      receipt({ status: 'failed', proposal: null, error: "Couldn't read it: blurry" }),
    ])
    const card = wrapper.get('.receipt')
    expect(card.text()).toContain("Couldn't read it: blurry")
    expect(card.getComponent(RouterLinkStub).text()).toBe('Add by hand')

    await button(card, 'Try again').trigger('click')
    expect(receipts.readAgain).toHaveBeenCalledWith(1)
  })

  it('offers to read again or reject a receipt stuck reading', async () => {
    const { wrapper, receipts } = await mountView([
      receipt({ status: 'reading', stuck: true, proposal: null, model: null }),
    ])
    const card = wrapper.get('.receipt')
    expect(card.text()).toContain('This is taking longer than usual')
    expect(card.findComponent(RouterLinkStub).exists()).toBe(false)

    await button(card, 'Try again').trigger('click')
    expect(receipts.readAgain).toHaveBeenCalledWith(1)
    expect(card.find('.confirm-button').exists()).toBe(true)
  })

  it('rejects a receipt after confirming', async () => {
    const { wrapper, receipts } = await mountView()
    await wrapper.get('.confirm-button button').trigger('click')
    expect(wrapper.text()).toContain('No expense is added.')
    await wrapper.get('.confirm-prompt button').trigger('click')
    expect(receipts.reject).toHaveBeenCalledWith(1)
  })

  it('uploads a photo from the camera and clears the input', async () => {
    const { wrapper, receipts } = await mountView([])
    expect(wrapper.text()).toContain('No receipts yet.')
    const input = wrapper.get('input[type="file"]')
    expect(input.attributes()).toMatchObject({ accept: 'image/*', capture: 'environment' })
    const file = new File(['jpg'], 'receipt.jpg', { type: 'image/jpeg' })
    Object.defineProperty(input.element, 'files', { value: [file] })

    await input.trigger('change')
    await flushPromises()

    expect(receipts.upload).toHaveBeenCalledWith(file)
    expect(input.element.value).toBe('')
  })

  it('ignores an empty pick and shows upload and load errors', async () => {
    const { wrapper, receipts } = await mountView([])
    const input = wrapper.get('input[type="file"]')
    Object.defineProperty(input.element, 'files', { value: [], configurable: true })
    await input.trigger('change')
    expect(receipts.upload).not.toHaveBeenCalled()

    receipts.upload.mockRejectedValue(new Error('Photo is too big'))
    Object.defineProperty(input.element, 'files', { value: [new File(['x'], 'a.jpg')] })
    await input.trigger('change')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe('Photo is too big')

    const pinia = testingPinia()
    useReceiptsStore(pinia).load.mockRejectedValue(new Error('Network down'))
    const failed = mount(ReceiptsView, {
      global: { plugins: [pinia], stubs: { RouterLink: RouterLinkStub } },
    })
    await flushPromises()
    expect(failed.get('[role="alert"]').text()).toBe("Couldn't load your receipts: Network down")
  })

  it('checks again every few seconds while receipts are being read, until it leaves', async () => {
    vi.useFakeTimers()
    const { wrapper, receipts } = await mountView([receipt({ status: 'reading' })])
    expect(receipts.load).toHaveBeenCalledTimes(1)

    await vi.advanceTimersByTimeAsync(5000)
    expect(receipts.load).toHaveBeenCalledTimes(2)

    receipts.load.mockRejectedValueOnce(new Error('offline'))
    await vi.advanceTimersByTimeAsync(5000)
    expect(receipts.load).toHaveBeenCalledTimes(3)

    receipts.list = [receipt()]
    await vi.advanceTimersByTimeAsync(5000)
    expect(receipts.load).toHaveBeenCalledTimes(3)

    wrapper.unmount()
    receipts.list = [receipt({ status: 'reading' })]
    await vi.advanceTimersByTimeAsync(10000)
    expect(receipts.load).toHaveBeenCalledTimes(3)
  })
})
