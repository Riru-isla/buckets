import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { flushPromises, mount } from '@vue/test-utils'
import { useAssistantStore } from '@/stores/assistant'
import { useBudgetStore } from '@/stores/budget'
import BucketList from '@/components/BucketList.vue'
import IncomeList from '@/components/IncomeList.vue'
import PrefillNote from '@/components/PrefillNote.vue'
import { sampleMonth, testingPinia } from './helpers'

const steps = [
  {
    form: 'income_source',
    path: '/plan',
    title: 'Income: Salary',
    values: { name: 'Salary', expected_amount: '3000.00' },
  },
  {
    form: 'bucket',
    path: '/plan',
    title: 'Bucket: Savings',
    values: { name: 'Savings', monthly_amount: '700.00', kind: 'savings' },
  },
  {
    form: 'expense',
    path: '/expenses/new',
    title: 'Repeating expense: Rent',
    values: {
      description: 'Rent',
      amount: '650.00',
      bucket_name: 'Savings',
      repeats_monthly: true,
    },
  },
]
const setupAction = { type: 'setup', steps, skipped: [] }

describe('guided setup in the assistant store', () => {
  beforeEach(() => setActivePinia(createPinia()))

  it('opens each step in turn as its form is saved or skipped', () => {
    const assistant = useAssistantStore()
    expect(assistant.setupStep).toBeNull()
    expect(assistant.setupFinished).toBe(false)

    assistant.startSetup(setupAction)
    expect(assistant.setupStep.title).toBe('Income: Salary')
    expect(assistant.prefill).toEqual({
      type: 'prefill',
      form: 'income_source',
      path: '/plan',
      values: steps[0].values,
    })

    assistant.stepSaved('bucket') // not the current step's form
    expect(assistant.setup.index).toBe(0)

    assistant.stepSaved('income_source')
    expect(assistant.setupStep.title).toBe('Bucket: Savings')
    expect(assistant.prefill.form).toBe('bucket')

    assistant.skipStep()
    assistant.stepSaved('expense')
    expect(assistant.setup.statuses).toEqual(['done', 'skipped', 'done'])
    expect(assistant.setupFinished).toBe(true)
    expect(assistant.setupStep).toBeNull()

    assistant.prefill = null
    assistant.skipStep()
    assistant.openStep()
    expect(assistant.prefill).toBeNull()
  })

  it('stops, forgetting the open form', () => {
    const assistant = useAssistantStore()
    assistant.startSetup(setupAction)
    assistant.stopSetup()
    expect(assistant.setup).toBeNull()
    expect(assistant.prefill).toBeNull()
  })
})

describe('PrefillNote', () => {
  it('says what to click, and shows the setup progress with Skip and Stop', async () => {
    const pinia = testingPinia()
    const wrapper = mount(PrefillNote, {
      props: { save: 'Add bucket' },
      global: { plugins: [pinia] },
    })
    expect(wrapper.text()).toBe(
      '📝 Filled in by the assistant. Check everything, then click “Add bucket”.',
    )

    const assistant = useAssistantStore(pinia)
    assistant.setup = { steps, index: 1, statuses: ['done', 'pending', 'pending'] }
    await flushPromises()
    expect(wrapper.get('.setup-progress').text()).toContain('Setup · step 2 of 3')

    const [skip, stop] = wrapper.findAll('.setup-progress button')
    await skip.trigger('click')
    await stop.trigger('click')
    expect(assistant.skipStep).toHaveBeenCalled()
    expect(assistant.stopSetup).toHaveBeenCalled()
  })
})

describe('Plan forms filled in by the assistant', () => {
  function mountWith(component, prefill) {
    const pinia = testingPinia()
    const assistant = useAssistantStore(pinia)
    assistant.takePrefill.mockImplementation((form) => (prefill?.form === form ? prefill : null))
    const wrapper = mount(component, {
      props: { month: sampleMonth() },
      global: { plugins: [pinia] },
    })
    return { wrapper, assistant, budget: useBudgetStore(pinia) }
  }

  it('fills in "Add income" and tells the setup when it is added', async () => {
    const { wrapper, assistant, budget } = mountWith(IncomeList, {
      form: 'income_source',
      values: steps[0].values,
    })
    await flushPromises()

    expect(wrapper.get('[aria-label="New income name"]').element.value).toBe('Salary')
    expect(wrapper.get('[aria-label="New income expected amount"]').element.value).toBe('3000,00')
    expect(wrapper.text()).toContain('click “Add income”')

    await wrapper.get('form.add-form').trigger('submit')
    await flushPromises()
    expect(budget.createIncomeSource).toHaveBeenCalledWith({
      name: 'Salary',
      expected_amount: '3000.00',
    })
    expect(assistant.stepSaved).toHaveBeenCalledWith('income_source')
    expect(wrapper.find('.prefill-note').exists()).toBe(false)
  })

  it('fills in "Add bucket" when a prefill arrives while the page is open', async () => {
    const { wrapper, assistant, budget } = mountWith(BucketList, null)
    expect(wrapper.find('.prefill-note').exists()).toBe(false)

    assistant.takePrefill.mockReturnValueOnce({ form: 'bucket', values: steps[1].values })
    assistant.prefill = { form: 'bucket' }
    await flushPromises()

    expect(wrapper.get('[aria-label="New bucket name"]').element.value).toBe('Savings')
    expect(wrapper.get('[aria-label="New bucket monthly amount"]').element.value).toBe('700,00')
    expect(wrapper.get('[aria-label="New bucket type"]').element.value).toBe('savings')

    await wrapper.get('form.add-form').trigger('submit')
    await flushPromises()
    expect(budget.createBucket).toHaveBeenCalledWith({
      name: 'Savings',
      monthly_amount: '700.00',
      kind: 'savings',
    })
    expect(assistant.stepSaved).toHaveBeenCalledWith('bucket')
  })

  it('leaves missing values empty, and spending as the default type', async () => {
    const bucket = mountWith(BucketList, { form: 'bucket', values: { kind: 'fun' } })
    await flushPromises()
    expect(bucket.wrapper.get('[aria-label="New bucket name"]').element.value).toBe('')
    expect(bucket.wrapper.get('[aria-label="New bucket monthly amount"]').element.value).toBe('')
    expect(bucket.wrapper.get('[aria-label="New bucket type"]').element.value).toBe('spending')

    const income = mountWith(IncomeList, { form: 'income_source', values: {} })
    await flushPromises()
    expect(income.wrapper.get('[aria-label="New income name"]').element.value).toBe('')
    expect(income.wrapper.get('[aria-label="New income expected amount"]').element.value).toBe('')
  })
})

vi.mock('vue-router', async (importOriginal) => ({
  ...(await importOriginal()),
  useRouter: () => ({ push: vi.fn() }),
}))
